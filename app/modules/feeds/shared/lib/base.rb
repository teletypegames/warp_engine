module WarpEngine
  module Feeds
    # The capability names a feed descriptor lists, in their order: Static,
    # Dynamic, Pushing, Receiving, Publishing.
    CAPABILITIES = %w[static dynamic pushing receiving publishing].freeze

    # A format the catalog leaves the engine in. Every feed type subclasses
    # Base and names itself with +type_name+; what it can do comes from the
    # capability modules it includes: WarpEngine::Feeds::Static (it
    # writes files when the catalog changes) and WarpEngine::Feeds::Dynamic
    # (it answers requests on routes it draws). What it offers comes from a
    # WarpEngine::Catalog::Selection, except for the catalog API, which decides
    # per caller.
    #
    # Each type keeps the same shape: the feed class reads and checks its
    # options, describes itself and draws its routes or syncs; the work is
    # done by objects in its own folder that take the feed
    # (WarpEngine::Feeds::Directory::Builder, WarpEngine::Feeds::Assembly64::Catalog).
    #
    #   class AcmeFeed < WarpEngine::Feeds::Base
    #     include WarpEngine::Feeds::Dynamic
    #     def self.type_name = "acme"
    #     def self.draw_routes(mapper) = mapper.get("acme", to: "acme#index")
    #   end
    class Base
      class << self
        # Returns the type name of the feed class (+directory+, +assembly64+);
        # every subclass defines it.
        def type_name
          raise NotImplementedError, "#{name} must define type_name"
        end

        # Returns +true+ when the feed writes files (see Static).
        def static? = false

        # Returns +true+ when the feed answers requests (see Dynamic).
        def dynamic? = false

        # Returns +true+ when the feed delivers catalog events to recipients
        # (see Pushing).
        def pushing? = false

        # Returns +true+ when the feed takes requests from outside (see
        # Receiving).
        def receiving? = false

        # Returns +true+ when the feed puts titles up at a partner store and
        # keeps track of them (see Publishing).
        def publishing? = false

        # Returns the WarpEngine::Feeds::MetadataSchema the feed type brings
        # for the softwares' own metadata on it, or +nil+ (the default).
        def builtin_metadata_schema = nil

        # Returns the capability names of the feed class, a subset of
        # WarpEngine::Feeds::CAPABILITIES in that order.
        def capabilities = CAPABILITIES.select { |name| public_send(:"#{name}?") }

        # Returns who the feed is for: +:public+ (anyone; it is listed in
        # <tt>GET /api/service</tt> and the public rule of
        # WarpEngine::Catalog::PublicRule holds on it) or +:trusted+ (partners
        # the host set up; listed only in the Admin API). The default is
        # +:public+.
        def audience = :public

        # Checks what the feeds of this type must agree on together (two
        # directories in one folder, say), +feeds+ being every configured
        # feed of the type. Raises ConfigurationError when they do not;
        # returns +feeds+ otherwise. The default checks nothing.
        def validate_all!(feeds) = feeds
      end

      # The key the feed is configured under, a String unique among the
      # feeds, and its options as a Hash with Symbol keys.
      attr_reader :key, :options

      # [key]     the feed key
      # [options] the definition, without +key+ and +type+
      def initialize(key, options = {})
        @key = key.to_s
        @options = options.to_h.symbolize_keys
      end

      # Returns the type name of the feed (Base.type_name).
      def type = self.class.type_name

      # Returns the audience of the feed (Base.audience).
      def audience = self.class.audience

      # Returns +true+ when the feed is for anyone (Base.audience +:public+).
      def public? = audience == :public

      # Returns +true+ when the feed is on. The default is +true+; a type that
      # can be switched off (ActivityPub, sync) answers from its settings.
      def enabled? = true

      # Returns the version of the feed's own contract, the +version+ of its
      # descriptor: an Integer, 1 unless the type says otherwise.
      def contract_version = 1

      # Returns the platform names whose titles the feed carries; empty for
      # all of them.
      def platforms = []

      # Returns the feed's own WarpEngine::Catalog::TagRule, from its
      # +allowed_tags+ and +denied_tags+ options (lists of <tt>tag:value</tt>),
      # or +nil+ when it names neither: then the +public+ audience's rule
      # holds (WarpEngine::Catalog::Audiences).
      def tag_rule
        return nil if options[:allowed_tags].blank? && options[:denied_tags].blank?

        @tag_rule ||= Catalog::TagRule.build(allow: options[:allowed_tags] || [], deny: options[:denied_tags] || [])
      end

      # Returns the feed's WarpEngine::Feeds::MetadataSchema: its type's own
      # (Base.builtin_metadata_schema), or +nil+ when the softwares have no
      # metadata of their own on it.
      def metadata_schema = self.class.builtin_metadata_schema

      # Returns the release of +software+ the feed's metadata is composed for
      # (WarpEngine::Feeds::MetadataComposer): its newest kept stable
      # WarpEngine::Catalog::Release, or +nil+.
      def metadata_release(software)
        Catalog::ReleaseRepository.newest(channels: [ Catalog::ReleaseChannel::STABLE ], name: software.name, limit: 1).first
      end

      # Returns the WarpEngine::Catalog::Selection the feed serves, or +nil+ for
      # a feed that decides per caller (the catalog API, WarpEngine::Feeds::Wecp).
      def selection = nil

      # Checks the definition. Raises ConfigurationError when it is invalid;
      # returns +self+ otherwise.
      def validate! = self

      # Returns the descriptor <tt>GET /api/service</tt> lists for the feed
      # under +feeds+: +key+, +type+, +audience+, +capabilities+, +version+
      # (#contract_version) and +platforms+, plus what the type adds.
      def descriptor
        { key: key, type: type, audience: audience.to_s, capabilities: self.class.capabilities,
          version: contract_version, platforms: platforms }
      end

      # Returns a one-line description, e.g. <tt>assembly64 (assembly64: c64)</tt>.
      def describe = "#{key} (#{type}#{": #{platforms.join(', ')}" if platforms.any?})"

      # Returns the lines <tt>rake warp_engine:feeds:check</tt> prints for the
      # feed: every item of its selection and every software it leaves out.
      def report
        current = selection
        return [] if current.nil?

        items, skips = current.plan
        items.map { |item| "  ok      #{item.software.name} #{item.release.version} (#{item.kind})" } +
          skips.map { |skip| "  skipped #{skip}" }
      end

      private

      def option_list(name)
        value = options[name] #: Object
        Array(value).map(&:to_s)
      end

      def check_keys!(allowed)
        unknown = options.keys - allowed
        raise ConfigurationError, "#{key}: unknown option #{unknown.first}" if unknown.any?
      end

      def check_tag_rule!
        rule = tag_rule
        return if rule.nil?

        unknown = rule.unknown
        raise ConfigurationError, "#{key}: unknown tag or value in allowed_tags/denied_tags: #{unknown.join(', ')}" if unknown.any?
      rescue ArgumentError => e
        raise ConfigurationError, "#{key}: #{e.message}"
      end

      def check_platforms!(names)
        unknown = names.reject { |name| Platform.exists?(name) }
        raise ConfigurationError, "#{key}: unknown platform #{unknown.first.inspect}" if unknown.any?
      end

      def check_kinds!(names)
        raise ConfigurationError, "#{key}: needs a kind" if names.empty?

        unknown = names - Catalog::ReleaseAsset::KINDS
        raise ConfigurationError, "#{key}: unknown kind #{unknown.first.inspect}" if unknown.any?
      end
    end

    # The capability of a feed that writes files: it is brought in line
    # with the catalog by WarpEngine::Feeds.refresh after every change that
    # decides its content, and by <tt>rake warp_engine:feeds:sync</tt>.
    module Static
      # Marks the including class as static.
      def self.included(base)
        base.define_singleton_method(:static?) { true }
      end

      # Brings the feed's files in line with the catalog; with +dry_run+ only
      # computes what would change. Returns a result answering +changed?+ and
      # +lines+ (what was written and removed, for the rake task).
      def sync!(dry_run: false)
        raise NotImplementedError, "#{self.class.name} must define sync!"
      end
    end

    # The capability of a feed that delivers catalog events
    # (WarpEngine::Catalog::Event) to recipients: other engines, followers, a
    # parent engine. WarpEngine::Feeds.dispatch hands every event to every
    # enabled pushing feed whose #origins take it and that does not refuse it
    # (#refusal); the feed then queues the work (#dispatch). The decision runs
    # inside the publishing request, the delivery in a job.
    #
    # The +origins+ option lists the origins of a published release the feed
    # reacts to (+ci+, +sync+, +remote+); the type gives the default
    # (+default_origins+). Removals and image changes always reach the feed,
    # which decides on them itself.
    module Pushing
      # Marks the including class as pushing and gives it a
      # +default_origins+ of <tt>%w[ci]</tt> it may override.
      def self.included(base)
        base.define_singleton_method(:pushing?) { true }
        base.define_singleton_method(:default_origins) { %w[ci] } unless base.respond_to?(:default_origins)
      end

      # Returns the origins of a published release the feed reacts to: its
      # +origins+ option, else the type's +default_origins+, as Strings.
      def origins
        klass = self.class #: singleton(Base) & Pushing::_Class
        value = options[:origins] || klass.default_origins #: Object
        Array(value).map(&:to_s)
      end

      # Returns +true+ when the feed reacts to +event+: any event that is not
      # a publish, and a publish whose origin is in #origins.
      def reacts_to?(event) = event.kind != :publish || origins.include?(event.origin.to_s)

      # Returns why the feed does not take +event+, as a sentence, or +nil+
      # when it does. Every pushing type defines it.
      def refusal(_event)
        raise NotImplementedError, "#{self.class.name} must define refusal"
      end

      # Returns why +event+ does not go out on this feed: for a public feed
      # (Base#public?) the public rule first (WarpEngine::Catalog::PublicRule,
      # on a published release), then the type's #refusal. +nil+ when it goes.
      def rejection(event)
        public_rejection(event) || refusal(event)
      end

      # Returns +true+ when #rejection has nothing against +event+.
      def admits?(event) = rejection(event).nil?

      # Queues the delivery of +event+ (jobs, log lines); returns what the
      # type's service returns. Every pushing type defines it.
      def dispatch(_event)
        raise NotImplementedError, "#{self.class.name} must define dispatch"
      end

      # Returns the feed's delivery log (WarpEngine::Feeds::DeliveryLog): by
      # default the general log, WarpEngine::Feeds::FeedDelivery, under the key.
      def delivery_log = DeliveryLog.new(self)

      # Sends the line +record+ of the general delivery log again. Raises
      # WarpEngine::ConfigurationError unless the type can; a type that
      # writes the general log defines it.
      def redeliver(_record)
        raise ConfigurationError, "#{key}: its deliveries cannot be sent again"
      end

      private

      def public_rejection(event)
        return nil unless public? && event.kind == :publish

        release = event.release #: Catalog::Release
        Catalog::PublicRule.new(rule: tag_rule).reason(release)
      end

      def check_origins!(allowed = Catalog::Event::ORIGINS)
        unknown = origins - allowed
        raise ConfigurationError, "#{key}: origin #{unknown.first.inspect} is not allowed here" if unknown.any?
      end
    end

    # The capability of a feed that takes requests from outside: pushes from
    # a sync peer, fediverse activities, fork announcements. Every request
    # passes the type's own authentication and then the shared gate,
    # WarpEngine::Feeds::Inbound::Guard (blocked domains, rate limit,
    # moderation), before the type's service handles it.
    module Receiving
      # Marks the including class as receiving.
      def self.included(base)
        base.define_singleton_method(:receiving?) { true }
      end

      # Returns +true+ when the feed takes requests now. The default is
      # Base#enabled?.
      def accepting? = enabled?
    end

    # The capability of a feed that answers requests. The class draws its
    # routes once, into the engine's route set (<tt>self.draw_routes(mapper)</tt>,
    # called by WarpEngine::Feeds.draw_routes); a type that can be configured
    # more than once guards them with a constraint that finds the configured
    # feed for the request (WarpEngine::Feeds.serving). A feed with
    # +hosts+ answers only requests for those host names.
    module Dynamic
      # Marks the including class as dynamic. The class defines
      # <tt>self.draw_routes(mapper)</tt>; WarpEngine::Feeds.validate!
      # refuses a dynamic type without one.
      def self.included(base)
        base.define_singleton_method(:dynamic?) { true }
      end

      # Returns the host names the feed answers (its +hosts+ option, lower
      # case); empty for any host.
      def hosts
        value = options[:hosts] || options[:host] #: Object
        Array(value).map { |host| host.to_s.downcase }
      end

      # Returns +true+ when the feed answers +request+: it has no #hosts or
      # the request's host is one of them.
      def serves?(request) = hosts.empty? || hosts.include?(request.host.to_s.downcase)
    end
  end
end
