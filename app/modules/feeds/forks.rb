require "ipaddr"
require "resolv"
require "uri"

module WarpEngine
  module Feeds
    # The forks feed: softwares linked across engines (WarpEngine::Feeds::Forks).
    # Pushing (after a publish, a fork tells its parent engine through
    # WarpEngine::Feeds::Forks::ForkService), receiving (<tt>POST /api/forks</tt>, read back
    # through the catalog API and moderated) and dynamic (the routes below,
    # drawn always: while announcements are off the list is empty and an
    # announcement is refused).
    #
    # Endpoints (drawn by Forks.draw_routes):
    #
    # [<tt>GET /api/softwares/:name/forks</tt>] a software's forks
    # [<tt>POST /api/forks</tt>]                another engine announces a fork of one of ours
    #
    # One per host. Its settings are the +forks+ settings
    # (WarpEngine::Feeds::Forks::Configuration).
    #
    # Forks link softwares across engines. A fork is a software whose metadata
    # names its parent (+fork_of_engine+, +fork_of_name+); the engine that
    # publishes it and has a public address tells the parent engine
    # (<tt>POST /api/forks</tt>), which reads the fork back through the
    # catalog API before it lists it (WarpEngine::Feeds::Forks::ForkService).
    #
    #   WarpEngine.configure do
    #     forks do
    #       engine_url "https://games.example"
    #       announce true
    #       accept_announcements true
    #       moderation :pending
    #     end
    #   end
    class Forks < Base
      include Dynamic
      include Pushing
      include Receiving

      # The private, loopback and link-local address ranges: an engine there is
      # not public, and its URL is never fetched.
      PRIVATE_RANGES = %w[
        0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16 172.16.0.0/12 192.168.0.0/16
        ::1/128 fc00::/7 fe80::/10
      ].map { |range| IPAddr.new(range) }.freeze

      class << self
        # Returns +forks+.
        def type_name = "forks"

        # Returns <tt>%w[ci sync]</tt>: a fork that came by sync is announced too.
        def default_origins = %w[ci sync]

        # Draws the fork endpoints into the engine's routes (+mapper+),
        # without a constraint.
        def draw_routes(mapper)
          mapper.scope "api", as: "api" do
            mapper.get "softwares/:name/forks", to: "feeds/forks/forks#index", constraints: { name: %r{[^/]+} }
            mapper.post "forks", to: "feeds/forks/forks#create"
          end
        end

        # Returns the WarpEngine::Feeds::Forks::Configuration of the host.
        def config = WarpEngine.config.forks

        # Returns this engine's public base URL: Configuration#engine_url, else
        # the host's site URL, normalized (see #normalize_url); +nil+ for none.
        def engine_url = normalize_url(config.engine_url.presence || WarpEngine.config.site_url)

        # Returns +url+ as an engine base URL: stripped, without a trailing slash,
        # with a lowercase scheme and host; +nil+ for a blank value. Anything
        # that does not parse as an http(s) URL comes back stripped.
        def normalize_url(url)
          text = url.to_s.strip.delete_suffix("/")
          return nil if text.empty?

          uri = URI.parse(text)
          host = uri.host
          return text unless uri.is_a?(URI::HTTP) && host.present?

          uri.scheme = uri.scheme.to_s.downcase
          uri.host = host.to_s.downcase
          uri.to_s.delete_suffix("/")
        rescue URI::InvalidURIError
          text
        end

        # Whether +url+ names this engine.
        def own?(url) = url.present? && normalize_url(url) == engine_url

        # Whether +url+ is an http(s) URL whose host resolves only to public
        # addresses (any address under Configuration#allow_private_engines). A
        # host that does not resolve is not public.
        def public_url?(url)
          uri = URI.parse(url.to_s)
          return false unless uri.is_a?(URI::HTTP) && uri.host.present?
          return true if config.allow_private_engines

          addresses = Resolv.getaddresses(uri.host)
          addresses.any? && addresses.none? { |address| private_address?(address) }
        rescue URI::InvalidURIError, IPAddr::InvalidAddressError
          false
        end

        # Whether the address string +address+ is in one of PRIVATE_RANGES.
        def private_address?(address)
          ip = IPAddr.new(address)
          PRIVATE_RANGES.any? { |range| range.include?(ip) }
        end

        # Whether this engine announces its forks: Configuration#announce, not a
        # local engine, and a public #engine_url.
        def announce?
          config.announce && !WarpEngine.config.local? && engine_url.present? && public_url?(engine_url)
        end

        # Whether this engine takes announcements: Configuration#accept_announcements
        # and an #engine_url to compare them with.
        def accept_announcements? = config.accept_announcements && engine_url.present?

        # Whether the host of the engine URL +url+ is in Configuration#denied_engines.
        def denied?(url)
          host = URI.parse(url.to_s).host.to_s.downcase
          Array(config.denied_engines).map { |name| name.to_s.downcase }.include?(host)
        rescue URI::InvalidURIError
          true
        end
      end

      # Creates the feed under +key+ (by default +forks+) with +options+
      # (+origins+).
      def initialize(key = self.class.type_name, options = {})
        super
      end

      # Returns +true+ when this engine takes fork announcements
      # (WarpEngine::Feeds::Forks.accept_announcements?).
      def accepting? = WarpEngine::Feeds::Forks.accept_announcements?

      # Checks the options. Raises ConfigurationError on an unknown option or
      # origin. Returns +self+.
      def validate!
        check_keys!(%i[origins])
        check_origins!
        self
      end

      # Returns why +event+ is not announced: only a publish of a software is.
      # Whether the software is a fork and the parent is public is decided by
      # WarpEngine::Feeds::Forks::ForkService#announce_later.
      def refusal(event)
        return "only a publish is announced" unless event.kind == :publish

        "the release has no software" unless event.software.is_a?(Catalog::Software)
      end

      # Queues the announcement of the published software
      # (WarpEngine::Feeds::Forks::ForkService#announce_later). Returns whether a job was queued.
      def dispatch(event) = WarpEngine::Feeds::Forks::ForkService.new.announce_later(event.software, release: event.release, feed_key: key)

      # Announces the software of the delivery-log line +record+ again: the
      # line goes back to +queued+ and WarpEngine::Feeds::Forks::AnnounceJob runs for it.
      # Returns the line.
      def redeliver(record)
        record.update!(status: "queued", http_status: nil, message: nil)
        WarpEngine::Feeds::Forks::AnnounceJob.perform_later(record.software_id, record.id)
        record
      end

      # Returns the Base#descriptor with +announce+ (this engine announces
      # its forks), +accepts+ (#accepting?) and +engineUrl+.
      def descriptor
        super.merge(announce: WarpEngine::Feeds::Forks.announce?, accepts: accepting?, engineUrl: WarpEngine::Feeds::Forks.engine_url)
      end
    end
  end
end
