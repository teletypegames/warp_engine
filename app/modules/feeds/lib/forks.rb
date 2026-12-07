module WarpEngine
  module Feeds
    # The forks feed: softwares linked across engines (WarpEngine::Forks).
    # Pushing (after a publish, a fork tells its parent engine through
    # WarpEngine::Forks::ForkService), receiving (<tt>POST /api/forks</tt>, read back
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
    # (WarpEngine::Forks::Configuration).
    class Forks < Base
      include Dynamic
      include Pushing
      include Receiving

      class << self
        # Returns +forks+.
        def type_name = "forks"

        # Returns <tt>%w[ci sync]</tt>: a fork that came by sync is announced too.
        def default_origins = %w[ci sync]

        # Draws the fork endpoints into the engine's routes (+mapper+),
        # without a constraint.
        def draw_routes(mapper)
          mapper.scope "api", as: "api" do
            mapper.get "softwares/:name/forks", to: "forks/forks#index", constraints: { name: %r{[^/]+} }
            mapper.post "forks", to: "forks/forks#create"
          end
        end
      end

      # Creates the feed under +key+ (by default +forks+) with +options+
      # (+origins+).
      def initialize(key = self.class.type_name, options = {})
        super
      end

      # Returns +true+ when this engine takes fork announcements
      # (WarpEngine::Forks.accept_announcements?).
      def accepting? = WarpEngine::Forks.accept_announcements?

      # Checks the options. Raises ConfigurationError on an unknown option or
      # origin. Returns +self+.
      def validate!
        check_keys!(%i[origins])
        check_origins!
        self
      end

      # Returns why +event+ is not announced: only a publish of a software is.
      # Whether the software is a fork and the parent is public is decided by
      # WarpEngine::Forks::ForkService#announce_later.
      def refusal(event)
        return "only a publish is announced" unless event.kind == :publish

        "the release has no software" unless event.software.is_a?(WarpEngine::Catalog::Software)
      end

      # Queues the announcement of the published software
      # (WarpEngine::Forks::ForkService#announce_later). Returns whether a job was queued.
      def dispatch(event) = WarpEngine::Forks::ForkService.new.announce_later(event.software, release: event.release, feed_key: key)

      # Announces the software of the delivery-log line +record+ again: the
      # line goes back to +queued+ and WarpEngine::Forks::AnnounceJob runs for it.
      # Returns the line.
      def redeliver(record)
        record.update!(status: "queued", http_status: nil, message: nil)
        WarpEngine::Forks::AnnounceJob.perform_later(record.software_id, record.id)
        record
      end

      # Returns the Base#descriptor with +announce+ (this engine announces
      # its forks), +accepts+ (#accepting?) and +engineUrl+.
      def descriptor
        super.merge(announce: WarpEngine::Forks.announce?, accepts: accepting?, engineUrl: WarpEngine::Forks.engine_url)
      end
    end
  end
end
