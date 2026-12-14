module WarpEngine
  module Feeds
    # A partner store that takes titles through the WarpEngine partner API: a
    # store elsewhere implements three endpoints under its +base_url+ and this
    # feed sends a release to it in three calls grouped by one
    # +transaction_id+ (WarpEngine::Feeds::PartnerStore::Client):
    #
    # [<tt>POST /warp-engine/metadata</tt>] the game and its release, a JSON object:
    #                                       +external_id+ (the software name),
    #                                       +transaction_id+, the schema's fields
    #                                       (WarpEngine::Feeds::MetadataSchema),
    #                                       +catalog_url+ and +release+
    # [<tt>POST /warp-engine/image</tt>]    the cover and the screenshots, one per call
    # [<tt>POST /warp-engine/artifact</tt>] the web build as a ZIP with an +index.html+
    #
    # Every call overwrites; a new version is a new release at the partner.
    # After a send the feed keeps what is up (WarpEngine::Feeds::FeedPublication)
    # and puts the store link of its +storefront+ on the software
    # (WarpEngine::Catalog::SoftwareLink). A removal takes the link and the
    # publication away; the partner API has no removal of its own.
    #
    # A partner store is pushing and publishing (WarpEngine::Feeds::Publishing):
    # +publish: :manual+ makes every send wait for the admin. It is for a
    # partner the host set up, so its audience is +trusted+.
    #
    #   feed :indie2go, type: :partner_store,
    #     base_url:        "https://indie2go.com",
    #     api_key:         ENV["INDIE2GO_API_KEY"],
    #     storefront:      :indie2go,
    #     schema:          :indie2go,
    #     allowed_tags:    %w[publish_indie2go:true],
    #     ready_platforms: { tic80: :runtime_bundle, phaser: :html },
    #     picture_min_size: [ 320, 180 ],
    #     publish:         :manual
    class PartnerStore < Base
      include Pushing
      include Publishing

      # The forms a ready platform's web build is sent in: +html+ (its
      # <tt>.html.zip</tt> as it is) or +runtime_bundle+ (the web runtime, the
      # payload and a filled-in page, WarpEngine::Feeds::PartnerStore::Artifact).
      BUNDLES = %w[html runtime_bundle].freeze

      # The options a partner store takes.
      OPTIONS = %i[base_url api_key storefront schema ready_platforms allowed_tags denied_tags publish origins catalog_url picture_min_size].freeze

      class << self
        # Returns +partner_store+.
        def type_name = "partner_store"

        # Returns +:trusted+: a partner the host set up.
        def audience = :trusted
      end

      # Returns the partner's base URL without a trailing slash.
      def base_url = options[:base_url].to_s.chomp("/")

      # Returns the partner API key.
      def api_key = options[:api_key].to_s

      # Returns the storefront key of the store links it writes, or +nil+.
      def storefront = options[:storefront]&.to_s

      # Returns the smallest picture the store takes as <tt>[width, height]</tt>,
      # or +nil+ (+picture_min_size+): a smaller PNG or GIF is scaled up by a
      # whole number, pixel for pixel (WarpEngine::Feeds::PartnerStore::Picture).
      def picture_min_size = options[:picture_min_size]&.map(&:to_i)

      # Returns the ready platforms as a Hash of platform name to bundle form (BUNDLES).
      def ready_platforms = options[:ready_platforms].to_h.to_h { |platform, bundle| [ platform.to_s, bundle.to_s ] }

      # Returns the names of the ready platforms.
      def platforms = ready_platforms.keys

      # Returns +true+ when a base URL and an API key are set.
      def enabled? = base_url.present? && api_key.present?

      # Checks the options. Raises ConfigurationError on an unknown option,
      # platform, bundle, storefront, schema, publish mode, tag or origin.
      # Returns +self+.
      def validate!
        check_keys!(OPTIONS)
        check_platforms!(platforms)
        bad = ready_platforms.values - BUNDLES
        raise ConfigurationError, "#{key}: a ready platform is sent as #{BUNDLES.join(' or ')}, not #{bad.first}" if bad.any?
        raise ConfigurationError, "#{key}: unknown storefront #{storefront}" if storefront && !Catalog::Storefronts.exists?(storefront)
        size = options[:picture_min_size]
        unless size.nil? || (size.is_a?(Array) && size.size == 2 && size.all? { |side| side.is_a?(Integer) && side.positive? })
          raise ConfigurationError, "#{key}: picture_min_size is [width, height] in pixels"
        end

        check_publishing!
        check_tag_rule!
        check_origins!
        self
      end

      # Returns why +event+ does not go out: a publish of a title the feed's
      # tag rule keeps out, of a platform that is
      # not ready, of a release that is not stable or without the web build,
      # or with incomplete metadata; a removal or an image change of a title
      # that is not up. +nil+ when it goes.
      def refusal(event)
        return publish_refusal(event) if event.kind == :publish
        return "#{event.software&.name} is not up on #{key}" unless published?(event.software)

        nil
      end

      # Queues the delivery of +event+: a +queued+ line of the general
      # delivery log and a WarpEngine::Feeds::PartnerStore::DeliveryJob.
      # Returns the line.
      def dispatch(event)
        line = FeedDeliveryRepository.create!(feed_key: key, direction: "outbound", recipient: base_url, status: "queued",
                                              event: event.kind.to_s, software_id: event.software&.id,
                                              release_id: event.release&.id, subject: [ event.software&.name, event.release&.version ].compact.join(" "))
        DeliveryJob.perform_later(key, line.id)
        line
      end

      # Sends the line +record+ again: back to +queued+ and a new
      # WarpEngine::Feeds::PartnerStore::DeliveryJob. Returns the line.
      def redeliver(record)
        record.update!(status: "queued", http_status: nil, message: nil)
        DeliveryJob.perform_later(key, record.id)
        record
      end

      # Returns the Base#descriptor with +baseUrl+, +storefront+, +schema+ and the +publish+ mode.
      def descriptor
        super.merge(baseUrl: base_url, storefront: storefront, schema: options[:schema]&.to_s, publish: publish_mode)
      end

      # Returns the bundle form of +software+'s platform (BUNDLES), or +nil+ when it is not ready.
      def bundle_of(software) = ready_platforms[software.platform.to_s]

      private

      def publish_refusal(event)
        software = event.software
        release = event.release
        selection = tag_rule&.reason(software)
        return "#{software.name} is not selected by #{key}: #{selection}" if selection
        return "#{software.platform} is not a ready platform of #{key}" if bundle_of(software).nil?
        return "only a stable release goes to #{key}" unless Catalog::ReleaseChannel.of(release.version) == Catalog::ReleaseChannel::STABLE
        return "#{software.name} #{release.version} has no web build" unless Artifact.new(self, release).available?

        metadata_refusal(software, release)
      end

      def published?(software) = software && FeedPublicationRepository.find_for(key, software.id).present?
    end
  end
end
