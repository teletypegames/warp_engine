module WarpEngine
  module Feeds
    # Atom 1.0 feeds of the catalog for feed readers and aggregators: the
    # releases in time order, the new software, the releases of one
    # software and of one platform. Every entry carries the catalog fields in
    # the <tt>we:</tt> namespace (NAMESPACE), so a reader that knows it gets
    # the software, version, channel and platform without parsing text.
    #
    #   feed :news, type: :rss, title: "Acme Games", software_url: "https://acme.example/games/%{name}"
    #
    # Options:
    #
    # [title]        the feed titles' prefix (default <tt>"WarpEngine"</tt>)
    # [software_url] the public page of a software, with <tt>%{name}</tt> for
    #                its name (default: Configuration#site_url)
    # [platforms]    the platforms in the feeds; empty for all
    # [channels]     the release channels in the feeds (default +stable+ and
    #                +beta+; +dev+ never goes out)
    # [allowed_tags] <tt>tag:value</tt> entries a software must match (WarpEngine::Catalog::TagRule);
    #                with +denied_tags+ it replaces the +public+ audience's rule
    # [denied_tags]  <tt>tag:value</tt> entries that keep a software out
    # [limit]        the most entries a feed holds (default 50)
    # [hosts]        the host names it answers; empty for any (+host+ takes one)
    #
    # Endpoints (all GET, under the engine's mount, KEY the feed key):
    #
    # [<tt>/api/feeds/KEY/releases.atom</tt>]           the releases; <tt>?channel=</tt> narrows to one channel
    # [<tt>/api/feeds/KEY/software.atom</tt>]           the new software
    # [<tt>/api/feeds/KEY/software/NAME.atom</tt>]      the releases of one software
    # [<tt>/api/feeds/KEY/platform/PLATFORM.atom</tt>]  the releases of one platform
    #
    # Only what the public rule lets out is in a feed
    # (WarpEngine::Catalog::PublicRule). The feed reads its options and draws
    # the routes; Rss::Builder writes the documents.
    class Rss < Base
      include Dynamic

      # The XML namespace of the catalog fields of an entry.
      NAMESPACE = "https://teletypegames.org/ns/warp-engine".freeze

      # The path the endpoints live under, before the feed key.
      PATH = "api/feeds".freeze

      # The release channels a feed may carry.
      CHANNELS = %w[stable beta].freeze

      # The options an rss feed takes.
      OPTIONS = %i[title software_url platforms channels allowed_tags denied_tags limit hosts host].freeze

      class << self
        # Returns +rss+.
        def type_name = "rss"

        # Draws the endpoints into the engine's routes (+mapper+), behind a
        # constraint that lets a request through only when the feed its
        # path names (Rss.key_in) is an rss feed that answers the request
        # (Rss.serving).
        def draw_routes(mapper)
          constraint = ->(request) { serving(key_in(request.path), request).present? }
          mapper.constraints(constraint) do
            mapper.scope "#{PATH}/:feed", module: "feeds/rss", as: "rss_feed", format: false,
                                          constraints: { feed: /[a-z0-9_]{1,32}/ } do
              mapper.get "releases.atom", to: "atom#releases", as: :releases
              mapper.get "software.atom", to: "atom#software", as: :software
              mapper.get "software/:name.atom", to: "atom#software_releases", as: :software_releases,
                                                constraints: { name: %r{[^/]+?} }
              mapper.get "platform/:platform.atom", to: "atom#platform", as: :platform,
                                                    constraints: { platform: %r{[^/]+?} }
            end
          end
        end

        # Returns the feed key in the request path +path+
        # (<tt>/api/feeds/KEY/...</tt>), or +nil+.
        def key_in(path) = path.to_s[%r{\A/#{PATH}/([^/]+)/}, 1]

        # Returns the rss feed configured under +key+ that answers +request+,
        # or +nil+.
        def serving(key, request)
          feed = Feeds[key]
          return nil unless feed.is_a?(self)

          rss = feed #: Rss
          rss if rss.serves?(request)
        rescue ConfigurationError
          nil
        end
      end

      # Returns the platforms in the feeds; empty for all.
      def platforms = option_list(:platforms)

      # Returns the release channels in the feeds.
      def channels = option_list(:channels).presence || CHANNELS

      # Returns the prefix of the feed titles.
      def title = (options[:title].presence || "WarpEngine").to_s

      # Returns the most entries a feed holds.
      def limit = Integer(options.fetch(:limit, 50))

      # Returns the public page of the software +name+: the +software_url+
      # option with the name in it, else Configuration#site_url, else +nil+.
      def software_page(name)
        template = options[:software_url].presence
        return WarpEngine.config.site_url.presence if template.nil?

        format(template.to_s, name: ERB::Util.url_encode(name.to_s))
      end

      # Checks the option keys, platforms, channels and limit. Raises
      # ConfigurationError when one is invalid; returns +self+.
      def validate!
        check_keys!(OPTIONS)
        check_tag_rule!
        check_platforms!(platforms)
        unknown = channels - CHANNELS
        raise ConfigurationError, "#{key}: channel #{unknown.first.inspect} cannot go out" if unknown.any?
        raise ConfigurationError, "#{key}: limit must be between 1 and 500" unless limit.between?(1, 500)

        self
      rescue ArgumentError, TypeError, KeyError => e
        raise ConfigurationError, "#{key}: #{e.message}"
      end

      # Returns the Base#descriptor with the +hosts+ and the +feeds+: the
      # paths of the releases and the software feed.
      def descriptor
        super.merge(hosts: hosts, feeds: { releases: "/#{PATH}/#{key}/releases.atom",
                                           software: "/#{PATH}/#{key}/software.atom" })
      end

      # Returns the Rss::Builder of the feed: what its endpoints answer.
      def builder = Builder.new(self)
    end
  end
end
