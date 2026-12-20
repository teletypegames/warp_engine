module WarpEngine
  # Feeds: the ways the catalog leaves the engine or comes into it. What a
  # feed can do comes from its capabilities (WarpEngine::Feeds::CAPABILITIES):
  # Static (writes files), Dynamic (answers requests), Pushing (delivers
  # catalog events, WarpEngine::Catalog::Event), Receiving (takes requests
  # from outside) and Publishing (puts titles up at a store). Who it is for
  # is its audience: +public+ or +trusted+.
  #
  # [+wecp+]         dynamic; public, per caller
  # [+directory+]    static; public
  # [+assembly64+]   dynamic; public
  # [+rss+]          dynamic; public
  # [+sync+]         pushing, receiving; trusted (WarpEngine::Feeds::Sync)
  # [+forks+]        dynamic, pushing, receiving; public (WarpEngine::Feeds::Forks)
  # [+activity_pub+] dynamic, pushing, receiving; public (WarpEngine::Feeds::ActivityPub)
  # [+indie2go+]     pushing, publishing; trusted (WarpEngine::Feeds::Indie2go)
  #
  # The format feeds take three layers on the way out:
  #
  # 1. the models and the seams (storage, access policy, images);
  # 2. the selection, WarpEngine::Catalog::Selection: which titles, which release,
  #    which file;
  # 3. the feeds, each presenting a selection in one format.
  #
  # The builtin types:
  #
  # [+wecp+]       WarpEngine::Feeds::Wecp, the JSON catalog API; always on,
  #                not configured, and not on a selection (dynamic)
  # [+directory+]  WarpEngine::Feeds::Directory, a folder with an INDEX.TXT (static)
  # [+assembly64+] WarpEngine::Feeds::Assembly64, the Assembly64 search API the
  #                C64 Ultimate browses (dynamic)
  # [+rss+]        WarpEngine::Feeds::Rss, Atom feeds of the releases and the
  #                new software (dynamic)
  #
  # Every type is a module of its own: app/modules/feeds/TYPE.rb holds the
  # feed class (options, checks, descriptor, routes or sync, and the type's
  # settings as class methods), app/modules/feeds/TYPE/ its layers (the
  # objects that do the work in +lib+, its models, services, jobs and
  # controllers). What every feed shares is in app/modules/feeds/shared/,
  # loaded into WarpEngine::Feeds itself.
  #
  # A host configures feeds in WarpEngine.configure (a directory is a feed of
  # the type +directory+, +directory+ the short form) and may register types of its own:
  #
  #   directory :c64, kind: "package", path: "directories/C64", extension: ".PRG"
  #   feed :assembly64, type: :assembly64, platforms: %w[c64], hosts: %w[a64.example.org]
  #   feed :fediverse, type: :activity_pub do
  #     enabled true
  #   end
  #   register_feed_type :acme, "Acme::CustomFeed"
  #
  # The +sync+, +forks+, +activity_pub+ and +indie2go+ feeds exist once per host whether
  # configured or not (SINGLETONS); a +feed+ line only names their key, sets
  # their +origins+ and evaluates their settings block.
  module Feeds
    # The builtin feed types a definition may name, by type name (the
    # catalog API, Wecp, is always on and cannot be configured).
    TYPES = {
      "directory"     => "WarpEngine::Feeds::Directory",
      "assembly64"    => "WarpEngine::Feeds::Assembly64",
      "rss"           => "WarpEngine::Feeds::Rss",
      "llms_txt"      => "WarpEngine::Feeds::LlmsTxt"
    }.freeze

    # The feed types that exist once per host, by type name: their settings
    # are the host's +sync+, +forks+, +activity_pub+ and +indie2go+ settings.
    SINGLETONS = {
      "sync"         => "WarpEngine::Feeds::Sync",
      "forks"        => "WarpEngine::Feeds::Forks",
      "activity_pub" => "WarpEngine::Feeds::ActivityPub",
      "indie2go"     => "WarpEngine::Feeds::Indie2go"
    }.freeze

    # The form a feed key must have.
    KEY_PATTERN = /\A[a-z0-9_]{1,32}\z/

    class << self
      # Returns the feed types as a Hash of type name to class name: TYPES
      # and the types the host registered.
      def types = TYPES.merge(SINGLETONS).merge(WarpEngine.config.feed_types)

      # Returns the class of the type +name+. Raises ConfigurationError for an
      # unknown type.
      def type_class(name)
        class_name = types[name.to_s]
        raise ConfigurationError, "unknown feed type: #{name.inspect}" if class_name.nil?

        class_name.constantize
      end

      # Returns every feed: the WarpEngine::Feeds::Wecp feed, the
      # SINGLETONS under the key and options the host gave them, then the
      # definitions in WarpEngine.config.feeds in their order. Raises
      # ConfigurationError on an unknown type or a malformed key.
      def all
        [ Wecp.new ] + singletons + Array(WarpEngine.config.feeds).map { |definition| build(definition) }
      end

      # Returns the SINGLETONS feeds, each under the key and with the options
      # of its +feed+ line (WarpEngine::Configuration#singleton_feeds), else
      # under its type name.
      def singletons
        SINGLETONS.map do |type_name, class_name|
          definition = WarpEngine.config.singleton_feeds[type_name] || {}
          key = (definition[:key] || type_name).to_s
          raise ConfigurationError, "feed key must match #{KEY_PATTERN.inspect}: #{key.inspect}" unless key.match?(KEY_PATTERN)

          class_name.constantize.new(key, definition[:options] || {})
        end
      end

      # Removes the lines older than each log's retention from the delivery
      # log of every pushing feed (Pushing#delivery_log, DeliveryLog#prune).
      # Returns a Hash of feed key to how many lines it removed.
      def prune_deliveries
        feeds = all.select { |feed| feed.class.pushing? } #: Array[pushing_feed]
        feeds.to_h do |feed|
          [ feed.key, feed.delivery_log.prune ] #: [String, Integer]
        end
      end

      # Returns the feeds that put titles up at a partner store (Publishing),
      # enabled or not; empty when the configuration is invalid.
      def publishing
        all.select { |feed| feed.class.publishing? } #: Array[publishing_feed]
      rescue ConfigurationError
        []
      end

      # Returns the publishing feed under +key+, or +nil+.
      def publishing_feed(key) = publishing.find { |feed| feed.key == key.to_s }

      # Returns the feeds whose softwares have metadata of their own
      # (Base#metadata_schema), enabled or not; empty when the configuration
      # is invalid.
      def with_metadata
        all.select(&:metadata_schema)
      rescue ConfigurationError
        []
      end

      # Returns the feed with a metadata schema under +key+, or +nil+.
      def metadata_feed(key) = with_metadata.find { |feed| feed.key == key.to_s }

      # Returns the enabled feeds that deliver catalog events (Pushing).
      def pushing = all.select { |feed| feed.class.pushing? && feed.enabled? } #: Array[pushing_feed]

      # Hands +event+ (a WarpEngine::Catalog::Event) to the feeds: after a
      # publish the static feeds of the platform are refreshed
      # (WarpEngine::Feeds::RefreshJob), and every pushing feed that reacts to
      # the event (Pushing#reacts_to?) and does not refuse it
      # (Pushing#refusal) queues its delivery (Pushing#dispatch), or, on a
      # manual publishing feed (Publishing#manual?), waits as a pending line
      # of its delivery log (PublishingService#hold). A feed
      # that fails is logged and the others go on. Returns the keys of the
      # feeds that dispatched.
      def dispatch(event)
        RefreshJob.perform_later(event.platform) if event.kind == :publish && any?

        pushing.filter_map do |feed|
          next unless feed.reacts_to?(event) && feed.admits?(event)

          if held?(feed, event)
            PublishingService.new.hold(feed: feed, event: event)
          else
            feed.dispatch(event)
          end
          feed.key
        rescue StandardError => e
          Rails.logger.error("[WarpEngine::Feeds] #{feed.key} #{event.kind}: #{e.class}: #{e.message}")
          nil
        end
      rescue ConfigurationError => e
        Rails.logger.error("[WarpEngine::Feeds] #{event.kind}: #{e.message}")
        []
      end

      # Returns +true+ when +event+ waits for the admin on +feed+: a manual
      # publishing feed (Publishing#manual?) holds everything but an image change.
      def held?(feed, event)
        return false unless feed.class.publishing? && event.kind != :images

        publishing = feed #: publishing_feed
        publishing.manual?
      end

      # Returns the feed configured under +key+, or +nil+.
      def [](key) = all.find { |feed| feed.key == key.to_s }

      # Returns the feeds of the static types (they write files).
      def static = all.select { |feed| feed.class.static? } #: Array[Base & Static]

      # Returns +true+ when any feed but the catalog API is configured.
      def any? = Array(WarpEngine.config.feeds).any?

      # Builds and checks every feed (Base#validate!), then what the feeds
      # of each type must agree on (Base.validate_all!). Raises
      # ConfigurationError on an invalid definition, two feeds with one key
      # or a dynamic type without +draw_routes+. Returns the feeds.
      def validate!
        feeds = all.each(&:validate!)
        duplicate = feeds.map(&:key).tally.find { |_, count| count > 1 }&.first
        raise ConfigurationError, "two feeds share the key #{duplicate}" if duplicate

        feeds.group_by(&:class).each do |klass, group|
          raise ConfigurationError, "#{klass.name} is dynamic but draws no routes" if klass.dynamic? && !klass.respond_to?(:draw_routes)

          klass.validate_all!(group)
        end
        feeds
      end

      # Brings the static feeds carrying +platform+ (all of them when
      # +nil+) in line with the catalog, each through its +sync!+. A feed
      # that fails is logged and left out. Returns the sync results; an empty
      # Array when nothing is configured or the configuration is invalid.
      def refresh(platform: nil)
        return [] unless any?

        targets(platform).filter_map do |feed|
          feed.sync!
        rescue StandardError => e
          Rails.logger.error("[WarpEngine::Feeds] refresh #{feed.key}: #{e.class}: #{e.message}")
          nil
        end
      rescue ConfigurationError => e
        Rails.logger.error("[WarpEngine::Feeds] refresh #{platform || 'all'}: #{e.message}")
        []
      end

      # Returns the descriptor of every public, enabled feed
      # (Base#descriptor), as <tt>GET /api/service</tt> lists them under
      # +feeds+; only the catalog API's when the configuration is invalid.
      # A trusted feed (sync) is listed only in the Admin API.
      def descriptors
        all.select { |feed| feed.public? && feed.enabled? }.map(&:descriptor)
      rescue ConfigurationError
        [ Wecp.new.descriptor ]
      end

      # Returns the first configured feed of the type +type_name+ that
      # answers +request+ (WarpEngine::Feeds::Dynamic#serves?), or +nil+.
      def serving(type_name, request)
        dynamic = all.select { |feed| feed.type == type_name.to_s && feed.class.dynamic? } #: Array[Base & Dynamic]
        dynamic.find { |feed| feed.serves?(request) }
      rescue ConfigurationError
        nil
      end

      # Draws the routes of every dynamic feed type into the engine's route
      # set (+mapper+), each type once, through its +draw_routes+: the catalog
      # API (Wecp) first, then the builtin and registered types.
      def draw_routes(mapper)
        classes = [ Wecp ] + types.values.filter_map(&:safe_constantize)
        classes.uniq.each do |klass|
          klass.draw_routes(mapper) if klass.dynamic? && klass.respond_to?(:draw_routes)
        end
      end

      private

      def targets(platform)
        feeds = static
        return feeds if platform.nil?

        feeds.select { |feed| feed.platforms.empty? || feed.platforms.include?(platform.to_s) }
      end

      def build(definition)
        attributes = definition.to_h.symbolize_keys
        key = attributes.delete(:key).to_s
        raise ConfigurationError, "feed key must match #{KEY_PATTERN.inspect}: #{key.inspect}" unless key.match?(KEY_PATTERN)
        raise ConfigurationError, "#{key}: the #{attributes[:type]} feed exists once; name it with feed, not in feeds" if SINGLETONS.key?(attributes[:type].to_s)

        type_class(attributes.delete(:type)).new(key, attributes)
      end
    end
  end
end
