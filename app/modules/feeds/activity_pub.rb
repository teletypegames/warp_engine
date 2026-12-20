require "uri"

module WarpEngine
  module Feeds
    # The ActivityPub feed: the catalog on the fediverse
    # (WarpEngine::Feeds::ActivityPub). Pushing (a published release becomes a post
    # to the followers of its software's actor, a removal a +Delete+, an
    # image change an actor +Update+; all through
    # WarpEngine::Feeds::ActivityPub::DispatchJob), receiving (the inboxes, signed
    # requests) and dynamic (WebFinger, NodeInfo, actors, outboxes, notes;
    # drawn always, answering 404 while ActivityPub is off).
    #
    # One per host, listed in <tt>GET /api/service</tt> only while it is on.
    # Its settings are the +activity_pub+ settings
    # (WarpEngine::Feeds::ActivityPub::Configuration).
    #
    # ActivityPub: the catalog on the fediverse. Every visible software has an
    # actor (<tt>@name@domain</tt>, type +Service+) that posts a +Note+ when a
    # new stable or beta version is published; the catalog's own actor (type
    # +Application+) boosts every post and can follow other engines, whose
    # posts land in WarpEngine::Feeds::ActivityPub::RemoteRelease. The documents are built by
    # Documents, signed with Signature (draft-cavage HTTP Signatures), and sent
    # by HailingFrequencies::DeliveryJob.
    #
    # Everything is kept in the tables of HailingFrequencies (the +hf_+
    # tables, a dependency of the engine): the actors, their followers and
    # posts, the reactions, the deliveries, the blocked domains, the engines
    # followed and their releases. The actors and posts keep addresses of
    # their own under <tt>/ap/</tt>, served by this feed.
    #
    #   WarpEngine.configure do
    #     activity_pub do
    #       enabled true
    #       software_url "https://games.example/catalog/%{name}"
    #     end
    #   end
    #
    # Endpoints (drawn by ActivityPub.draw_routes, answering 404 while off):
    #
    # [<tt>GET /.well-known/webfinger?resource=acct:name@domain</tt>] the actor of a handle
    # [<tt>GET /ap/actors/:id</tt>]          an actor
    # [<tt>GET /ap/actors/:id/outbox</tt>]   its posts, newest first, paged
    # [<tt>GET /ap/actors/:id/followers</tt>] how many follow it
    # [<tt>GET /ap/actors/:id/featured</tt>] its newest post, pinned
    # [<tt>POST /ap/actors/:id/inbox</tt>, <tt>POST /ap/inbox</tt>] activities sent to us
    # [<tt>GET /ap/notes/:id</tt>]           a post
    # [<tt>GET /ap/notes/:id/activity</tt>]  the +Create+ of a post
    # [<tt>GET /.well-known/nodeinfo</tt>, <tt>GET /ap/nodeinfo/2.1</tt>] what this server is (NodeInfo 2.1)
    # [<tt>GET /ap/context.jsonld</tt>]      the JSON-LD context of the <tt>we:</tt> terms
    class ActivityPub < Base
      include Dynamic
      include Pushing
      include Receiving

      # The media type of ActivityPub documents.
      CONTENT_TYPE = "application/activity+json".freeze

      # The media types a request for an ActivityPub document may accept.
      ACCEPT_TYPES = [ CONTENT_TYPE, "application/ld+json" ].freeze

      # The ActivityStreams public collection.
      PUBLIC = "https://www.w3.org/ns/activitystreams#Public".freeze

      # The namespace of the engine's own terms (<tt>we:version</tt>, ...).
      NAMESPACE = "https://teletypegames.org/ns/warp-engine#".freeze

      # How many items one outbox page holds.
      PAGE_SIZE = 20

      class << self
        # Returns +activity_pub+.
        def type_name = "activity_pub"

        # Returns the schema of a software's own metadata on the feed:
        # +hashtags+ (words split by spaces, posted besides the platform's,
        # the category's and the configured ones) and +summary+ (the
        # <tt>%{summary}</tt> of its posts instead of the release notes or the
        # description).
        def builtin_metadata_schema
          @builtin_metadata_schema ||= MetadataSchema.build(type_name) do
            # @type self: MetadataSchema::Builder
            field :hashtags, label: "Extra hashtags (space separated)"
            field :summary, type: :text, limit: Content::SUMMARY_LENGTH, label: "Summary"
            map(:summary) { |context| Content.summary(context.notes.presence || context.software.desc) }
          end
        end

        # Returns the own metadata of +software+ on the configured ActivityPub
        # feed (a Hash with String keys), empty when it has none or no such
        # feed is configured.
        def own_metadata(software)
          feed = Feeds.all.find { |candidate| candidate.is_a?(self) }
          feed ? SoftwareMetadataRepository.find_for(feed.key, software.id)&.values || {} : {}
        rescue ConfigurationError
          {}
        end

        # Returns <tt>%w[ci sync]</tt>: a release that came by sync is posted too.
        def default_origins = %w[ci sync]

        # Returns the WarpEngine::Feeds::ActivityPub::Configuration of the host.
        def config = WarpEngine.config.activity_pub

        # Whether ActivityPub is on and has a base URL.
        def enabled? = config.enabled? && base_url.present?

        # Returns the public base URL of the actors: Configuration#base_url, else
        # the host's site URL, without a trailing slash; +nil+ for none.
        def base_url = Forks.normalize_url(config.base_url.presence || WarpEngine.config.site_url)

        # Returns the domain of the handles: Configuration#domain, else the host
        # of #base_url, downcased; +nil+ for none.
        def domain
          value = config.domain.presence
          if value.nil?
            url = base_url
            value = url ? URI.parse(url).host : nil
          end
          value&.downcase
        rescue URI::InvalidURIError
          nil
        end

        # Returns the absolute URL of +path+ on #base_url; +path+ itself when it
        # is absolute already, +nil+ for a blank one.
        def absolute(path)
          text = path.to_s
          return nil if text.empty?
          return text if text.match?(%r{\Ahttps?://}i)

          "#{base_url}#{text.start_with?('/') ? '' : '/'}#{text}"
        end

        # Returns the address of the actor with the id +id+.
        def actor_url(id) = "#{base_url}/ap/actors/#{id}"

        # Returns the address of the post with the id +id+.
        def note_url(id) = "#{base_url}/ap/notes/#{id}"

        # Returns the shared inbox of this server.
        def shared_inbox_url = "#{base_url}/ap/inbox"

        # Returns the address of the JSON-LD context of the <tt>we:</tt> terms.
        def context_url = "#{base_url}/ap/context.jsonld"

        # Returns the public page of the software +name+: Configuration#software_url
        # with the name in it, or +nil+ when it is not set.
        def software_page(name)
          template = config.software_url.presence
          template && format(template, name: ERB::Util.url_encode(name.to_s))
        end

        # Returns the address of +value+, an ActivityPub reference: the String
        # itself, or the +id+ of an embedded object; +nil+ otherwise.
        def id_of(value)
          case value
          when String then value
          when Hash then value["id"].is_a?(String) ? value["id"] : nil
          end
        end

        # Returns the host of the URL +url+, downcased, or +nil+.
        def host_of(url)
          URI.parse(url.to_s).host&.downcase
        rescue URI::InvalidURIError
          nil
        end

        # Whether the domain +domain+ (or a parent domain of it) is blocked: on
        # the shared list of the public receiving feeds
        # (WarpEngine::Feeds::Inbound.blocked?: the host's +blocked_domains+,
        # Configuration#blocked_domains and the domain blocks of HailingFrequencies).
        def blocked?(domain) = Feeds::Inbound.blocked?(domain)

        # Adds the actors' #domain with its #base_url to the domains of
        # HailingFrequencies (HailingFrequencies::Configuration#domains) when
        # ActivityPub is on and the host did not list it, so the actors kept
        # there validate. Returns the domains.
        def register_domain
          host = domain
          return HailingFrequencies.config.domains unless enabled? && host

          url = base_url #: String
          HailingFrequencies.config.domains = HailingFrequencies.config.domains.merge(host => url) { |_key, own, _ours| own }
        end

        # Writes the delivery log line (WarpEngine::Feeds::FeedLog) of a try of
        # +delivery+ (a HailingFrequencies::Delivery) when one of the engine's
        # actors sent it. Returns +nil+.
        def log_delivery(delivery)
          return nil if delivery.nil? || !delivery.actor&.owner_ref.to_s.start_with?(Actor::OWNER)

          FeedLog.write(type_name, "delivery", feed: FeedLog.singleton_key(type_name), delivery_id: delivery.id, delivery_event: delivery.activity_type,
                                               recipient: delivery.inbox, status: DeliveryStatus.of(delivery.status), http_status: delivery.http_status,
                                               message: delivery.last_error, attempts: delivery.attempts)
        end

        # Draws the ActivityPub routes into the engine's routes (+mapper+). They
        # are always drawn; the controllers answer 404 while ActivityPub is off.
        def draw_routes(mapper)
          mapper.get ".well-known/webfinger", to: "feeds/activity_pub/webfingers#show", format: false
          mapper.get ".well-known/nodeinfo", to: "feeds/activity_pub/nodeinfos#index", format: false
          mapper.scope "ap", module: "feeds/activity_pub", as: "activity_pub", format: false do
            mapper.get  "context.jsonld",          to: "contexts#show"
            mapper.get  "nodeinfo/2.1",            to: "nodeinfos#show"
            mapper.post "inbox",                   to: "inboxes#create"
            mapper.get  "actors/:id",              to: "actors#show", constraints: { id: /\d+/ }
            mapper.get  "actors/:id/outbox",       to: "outboxes#show", constraints: { id: /\d+/ }
            mapper.get  "actors/:id/followers",    to: "followers#show", constraints: { id: /\d+/ }
            mapper.get  "actors/:id/featured",     to: "featured#show", constraints: { id: /\d+/ }
            mapper.post "actors/:id/inbox",        to: "inboxes#create", constraints: { id: /\d+/ }
            mapper.get  "notes/:id",               to: "notes#show", constraints: { id: /\d+/ }
            mapper.get  "notes/:id/activity",      to: "activities#show", constraints: { id: /\d+/ }
          end
        end
      end

      # Creates the feed under +key+ (by default +activity_pub+) with
      # +options+ (+origins+).
      def initialize(key = self.class.type_name, options = {})
        super
      end

      # Returns +true+ while ActivityPub is on (WarpEngine::Feeds::ActivityPub.enabled?).
      def enabled? = WarpEngine::Feeds::ActivityPub.enabled?

      # Checks the options. Raises ConfigurationError on an unknown option or
      # origin. Returns +self+.
      def validate!
        check_keys!(%i[origins])
        check_origins!
        self
      end

      # Returns why +event+ does not go out: ActivityPub is off, or a
      # published release is on a channel the settings leave out.
      def refusal(event)
        return "ActivityPub is off" unless enabled?
        return nil unless event.kind == :publish

        release = event.release #: Catalog::Release
        channel = release.channel
        "the #{channel} channel is not in channels" unless Array(WarpEngine::Feeds::ActivityPub.config.channels).map(&:to_s).include?(channel)
      end

      # Queues WarpEngine::Feeds::ActivityPub::DispatchJob for +event+. Returns the job.
      def dispatch(event)
        case event.kind
        when :publish, :remove_release
          release = event.release #: Catalog::Release
          WarpEngine::Feeds::ActivityPub::DispatchJob.perform_later(event.kind.to_s, release.id)
        when :remove_software then WarpEngine::Feeds::ActivityPub::DispatchJob.perform_later("remove_software", event.software.id)
        when :images then WarpEngine::Feeds::ActivityPub::DispatchJob.perform_later("images", event.software.id)
        end
      end

      # Returns the fediverse deliveries as the feed's delivery log
      # (WarpEngine::Feeds::ActivityPub::DeliveryLog).
      def delivery_log = DeliveryLog.new(self)

      # Returns the Base#descriptor with the handle +domain+ and the
      # +instance+ actor's handle (<tt>@catalog@example.org</tt>).
      def descriptor
        domain = WarpEngine::Feeds::ActivityPub.domain
        super.merge(domain: domain, instance: "@#{WarpEngine::Feeds::ActivityPub.config.instance_handle}@#{domain}")
      end
    end
  end
end
