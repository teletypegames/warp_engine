module WarpEngine
  module Feeds
    # The Indie 2 Go store (https://indie2go.com), which takes titles through
    # its partner API: three endpoints under +base_url+ (default
    # DEFAULT_BASE_URL), and this feed sends a release to it in three calls grouped by one
    # +transaction_id+ (WarpEngine::Feeds::Indie2go::Client):
    #
    # [<tt>POST /warp-engine/metadata</tt>] the game and its release, a JSON object:
    #                                       +external_id+ (the software name),
    #                                       +transaction_id+, the fields Indie 2 Go
    #                                       asks for (Indie2go.builtin_metadata_schema),
    #                                       +catalog_url+ and +release+ with the size and
    #                                       SHA-256 of every target's ZIP; the answer
    #                                       gives each target its upload addresses
    # [<tt>POST /warp-engine/image</tt>]    the cover and the screenshots, one per call
    # [upload addresses]                    every target's ZIP (TARGETS): the web build with
    #                                       an +index.html+, and the release's Windows and
    #                                       Linux ZIPs; one above CHUNKED_FROM goes in chunks
    #
    # Every call overwrites; a new version is a new release at the partner,
    # which shows it once every target's ZIP is in and passed its virus check.
    # After a send the feed keeps what is up (WarpEngine::Feeds::FeedPublication)
    # and puts the store link of its +storefront+ on the software
    # (WarpEngine::Catalog::SoftwareLink). A removal takes the link and the
    # publication away; the partner API has no removal of its own.
    #
    # The feed is pushing and publishing (WarpEngine::Feeds::Publishing):
    # +publish: :manual+ makes every send wait for the admin. It is for a
    # partner the host set up, so its audience is +trusted+.
    #
    # One per host. Its settings are the +indie2go+ settings
    # (WarpEngine::Feeds::Indie2go::Configuration), set in the block of its
    # +feed+ line; the line also declares the +indie2go+ storefront unless
    # the host did (STOREFRONT).
    #
    #   feed :indie2go, type: :indie2go do
    #     api_key ENV["INDIE2GO_API_KEY"]
    #     allowed_tags %w[publish_indie2go:true]
    #     ready_platforms tic80: :runtime_bundle, phaser: :html
    #     targets :web, :win64, :linux64
    #     picture_min_size 320, 180
    #     publish :manual
    #   end
    class Indie2go < Base
      include Pushing
      include Publishing

      # The forms a ready platform's web build is sent in: +html+ (its
      # <tt>.html.zip</tt> as it is) or +runtime_bundle+ (the web runtime, the
      # payload and a filled-in page, WarpEngine::Feeds::Indie2go::Artifact).
      BUNDLES = %w[html runtime_bundle].freeze

      # The targets the store takes: +web+, the web build every send carries,
      # and the desktop ones with the release's asset kind each is made of.
      TARGETS = { "web" => nil, "win64" => "win_x64", "linux64" => "linux_x64" }.freeze

      # The largest ZIP the store takes per target, in bytes: 300 MB for the
      # web build, 2 GB for a desktop one.
      MAX_BYTES = { "web" => 300 * 1024 * 1024, "win64" => 2 * 1024 * 1024 * 1024, "linux64" => 2 * 1024 * 1024 * 1024 }.freeze

      # The address of the store when the +base_url+ setting is not given.
      DEFAULT_BASE_URL = "https://indie2go.com".freeze

      # The storefront of the store links it writes.
      STOREFRONT = "indie2go".freeze

      # The label of STOREFRONT when the feed declares it.
      STOREFRONT_LABEL = "Indie 2 Go".freeze

      # The genres of the +genre+ field.
      GENRES = %w[akcio horror kaland strategia puzzle platform roguelike scifi nyugodt verseny rpg tuleles szimulator ritmus].freeze

      # The content ratings of the +content+ field: rating to its
      # values, the first one the default.
      CONTENT_RATINGS = {
        violence: %w[none mild fantasy realistic brutal], blood: %w[none cartoon realistic gore],
        sex: %w[none nudity suggestive erotic explicit sexual_violence], language: %w[none mild strong],
        fear: %w[none scary horror intense], drugs: %w[none shown glorified reward], gambling: %w[none theme casino real_money],
        hate: %w[none incite], extremism: %w[none historic glorify], purchases: %w[none yes], limited: %w[no yes],
        lootbox: %w[none paid tradable social_casino], crypto: %w[no yes], daily: %w[none reward lost],
        chat: %w[none preset moderated open], location: %w[no yes], data: %w[no yes], links: %w[no yes],
        ai_runtime: %w[no yes]
      }.freeze

      # The options its +feed+ line takes; the rest is in its settings block.
      OPTIONS = %i[origins].freeze

      class << self
        # Returns +indie2go+.
        def type_name = "indie2go"

        # Returns +:trusted+: a partner the host set up.
        def audience = :trusted

        # Returns the host's WarpEngine::Feeds::Indie2go::Configuration.
        def config = WarpEngine.config.indie2go

        # Declares STOREFRONT in the WarpEngine::Configuration +config+ unless
        # the host declared it. Returns the storefront.
        def declare_storefront(config)
          config.storefronts[STOREFRONT] || config.storefront(STOREFRONT, label: STOREFRONT_LABEL, url: DEFAULT_BASE_URL)
        end

        # Returns the schema of the metadata Indie 2 Go takes: the
        # title and the short descriptions, the +genre+ (GENRES), whether
        # generative AI was used (+genai+, mapped from the +content+ tag when
        # the host has one) and its note, the release mode, +demo+ (mapped
        # from the +status+ tag), the platforms, mobile, orientation and
        # controls, and the +content+ ratings (CONTENT_RATINGS).
        def builtin_metadata_schema
          @builtin_metadata_schema ||= MetadataSchema.build(type_name) do
            field :title,        required: true, limit: 60
            field :short_hu,     type: :text, required: true, limit: 300
            field :short_en,     type: :text, limit: 300
            field :genre,        enum: GENRES, required: true
            field :genai,        type: :boolean, required: true
            field :genai_note,   type: :text, limit: 500, required_if: :genai
            field :cloud_save,   type: :boolean, default: false
            field :release_mode, enum: %w[free supportable], default: "free", required: true
            field :demo,         type: :boolean, default: false
            field :platforms,    array: TARGETS.keys, default: %w[web], required: true
            field :mobile,       enum: %w[yes no], default: "no"
            field :orientation,  enum: %w[landscape portrait any]
            field :controls,     array: %w[keyboard mouse touch gamepad], required: true
            field :content, required: true do
              CONTENT_RATINGS.each { |name, values| field name, enum: values, default: values.first, required: true }
            end
            map :title, from: :title
            map(:short_en, from: :desc) { |desc| desc.to_s.truncate(300) }
            map(:genai, from: "tag:content") { |content| %w[ai_generated ai_assisted].include?(content) }
            map(:demo, from: "tag:status") { |status| status == "demo" }
          end
        end
      end

      # [key]     the feed key, +indie2go+ unless the +feed+ line names another
      # [options] the options of the +feed+ line (OPTIONS); the settings
      #           (Indie2go.config) come with them
      def initialize(key = self.class.type_name, options = {})
        @line_options = options.to_h.symbolize_keys
        super(key, self.class.config.to_options.merge(@line_options))
      end

      # Returns the store's base URL without a trailing slash: the +base_url+
      # setting, else DEFAULT_BASE_URL.
      def base_url = (options[:base_url].presence || DEFAULT_BASE_URL).to_s.chomp("/")

      # Returns the Indie 2 Go API key.
      def api_key = options[:api_key].to_s

      # Returns the storefront key of the store links it writes (STOREFRONT).
      def storefront = STOREFRONT

      # Returns the smallest picture the store takes as <tt>[width, height]</tt>,
      # or +nil+ (+picture_min_size+): a smaller PNG or GIF is scaled up by a
      # whole number, pixel for pixel (WarpEngine::Feeds::Indie2go::Picture).
      def picture_min_size = options[:picture_min_size]&.map(&:to_i)

      # Returns the ready platforms as a Hash of platform name to bundle form (BUNDLES).
      def ready_platforms = options[:ready_platforms].to_h.to_h { |platform, bundle| [ platform.to_s, bundle.to_s ] }

      # Returns the targets it sends (TARGETS): the +targets+ setting, else
      # all of them; +web+ is always among them.
      def targets
        listed = Array(options[:targets]) #: Array[untyped]
        named = listed.map(&:to_s)
        named.empty? ? TARGETS.keys : ([ "web" ] | named)
      end

      # Returns the names of the ready platforms.
      def platforms = ready_platforms.keys

      # Returns +true+ when an API key is set.
      def enabled? = api_key.present?

      # Checks the options and the settings. Raises ConfigurationError on an
      # unknown option, platform, bundle, storefront, publish mode, tag or
      # origin. Returns +self+.
      def validate!
        unknown = @line_options.keys - OPTIONS
        raise ConfigurationError, "#{key}: unknown option #{unknown.first}; the settings go in the feed's block" if unknown.any?
        check_platforms!(platforms)
        bad = ready_platforms.values - BUNDLES
        raise ConfigurationError, "#{key}: a ready platform is sent as #{BUNDLES.join(' or ')}, not #{bad.first}" if bad.any?
        listed = Array(options[:targets]) #: Array[untyped]
        unknown_target = listed.map(&:to_s) - TARGETS.keys
        raise ConfigurationError, "#{key}: unknown target #{unknown_target.first}; the targets are #{TARGETS.keys.join(', ')}" if unknown_target.any?
        raise ConfigurationError, "#{key}: unknown storefront #{storefront}" if enabled? && !Catalog::Storefronts.exists?(storefront)
        size = options[:picture_min_size]
        unless size.nil? || (size.is_a?(Array) && size.size == 2 && size.all? { |side| side.is_a?(Integer) && side.positive? })
          raise ConfigurationError, "#{key}: picture_min_size is [width, height] in pixels"
        end

        check_publishing!
        check_tag_rule!
        check_origins!
        self
      end

      # Returns the ZIP files of +release+ for the desktop targets the feed
      # sends, a Hash of target to path; a target without a ZIP is left out.
      def desktop_files(release)
        assets = release.release_assets.reject(&:deleted_at)
        targets.filter_map do |target|
          kind = TARGETS[target] or next
          path = assets.find { |asset| asset.kind == kind }&.path.to_s
          [ target, path ] if path.end_with?(".zip") && File.file?(path)
        end.to_h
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
      # delivery log and a WarpEngine::Feeds::Indie2go::DeliveryJob.
      # Returns the line.
      def dispatch(event)
        line = FeedDeliveryRepository.create!(feed_key: key, direction: "outbound", recipient: base_url, status: "queued",
                                              event: event.kind.to_s, software_id: event.software&.id,
                                              release_id: event.release&.id, subject: [ event.software&.name, event.release&.version ].compact.join(" "))
        DeliveryJob.perform_later(key, line.id)
        line
      end

      # Sends the line +record+ again: back to +queued+ and a new
      # WarpEngine::Feeds::Indie2go::DeliveryJob. Returns the line.
      def redeliver(record)
        record.update!(status: "queued", http_status: nil, message: nil)
        DeliveryJob.perform_later(key, record.id)
        record
      end

      # Returns the Base#descriptor with +baseUrl+, +storefront+, the +publish+ mode and the +targets+.
      def descriptor
        super.merge(baseUrl: base_url, storefront: storefront, publish: publish_mode, targets: targets)
      end

      # Returns the bundle form of +software+'s platform (BUNDLES), or +nil+ when it is not ready.
      def bundle_of(software) = ready_platforms[software.platform.to_s]

      private

      def publish_refusal(event)
        software = event.software
        release = event.release #: Catalog::Release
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
