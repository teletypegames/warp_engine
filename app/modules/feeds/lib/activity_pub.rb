module WarpEngine
  module Feeds
    # The ActivityPub feed: the catalog on the fediverse
    # (WarpEngine::ActivityPub). Pushing (a published release becomes a post
    # to the followers of its software's actor, a removal a +Delete+, an
    # image change an actor +Update+; all through
    # WarpEngine::ActivityPub::DispatchJob), receiving (the inboxes, signed
    # requests) and dynamic (WebFinger, NodeInfo, actors, outboxes, notes;
    # drawn always, answering 404 while ActivityPub is off).
    #
    # One per host, listed in <tt>GET /api/service</tt> only while it is on.
    # Its settings are the +activity_pub+ settings
    # (WarpEngine::ActivityPub::Configuration).
    class ActivityPub < Base
      include Dynamic
      include Pushing
      include Receiving

      class << self
        # Returns +activity_pub+.
        def type_name = "activity_pub"

        # Returns <tt>%w[ci sync]</tt>: a release that came by sync is posted too.
        def default_origins = %w[ci sync]

        # Draws the ActivityPub routes (WarpEngine::ActivityPub.draw_routes).
        def draw_routes(mapper) = WarpEngine::ActivityPub.draw_routes(mapper)
      end

      # Creates the feed under +key+ (by default +activity_pub+) with
      # +options+ (+origins+).
      def initialize(key = self.class.type_name, options = {})
        super
      end

      # Returns +true+ while ActivityPub is on (WarpEngine::ActivityPub.enabled?).
      def enabled? = WarpEngine::ActivityPub.enabled?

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

        channel = event.release.channel
        "the #{channel} channel is not in channels" unless Array(WarpEngine::ActivityPub.config.channels).map(&:to_s).include?(channel)
      end

      # Queues WarpEngine::ActivityPub::DispatchJob for +event+. Returns the job.
      def dispatch(event)
        case event.kind
        when :publish, :remove_release then WarpEngine::ActivityPub::DispatchJob.perform_later(event.kind.to_s, event.release.id)
        when :remove_software then WarpEngine::ActivityPub::DispatchJob.perform_later("remove_software", event.software.id)
        when :images then WarpEngine::ActivityPub::DispatchJob.perform_later("images", event.software.id)
        end
      end

      # Returns the fediverse deliveries as the feed's delivery log
      # (WarpEngine::Feeds::ActivityPub::DeliveryLog).
      def delivery_log = DeliveryLog.new(self)

      # Returns the Base#descriptor with the handle +domain+ and the
      # +instance+ actor's handle (<tt>@catalog@example.org</tt>).
      def descriptor
        domain = WarpEngine::ActivityPub.domain
        super.merge(domain: domain, instance: "@#{WarpEngine::ActivityPub.config.instance_handle}@#{domain}")
      end
    end
  end
end
