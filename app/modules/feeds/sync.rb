module WarpEngine
  module Feeds
    # The sync feed: releases copied between this engine and its partners
    # (WarpEngine::Feeds::Sync). Pushing (after a publish, an image change or a
    # removal, through WarpEngine::Feeds::Sync::SyncService to every outbound
    # WarpEngine::Feeds::Sync::Peer) and receiving (the <tt>/build</tt> endpoints with
    # a peer's sync token). It is +trusted+: the public rule does not hold on
    # it, only its own filters (WarpEngine::Feeds::Sync::Filter), so a mirror or a
    # backup can carry gated and hidden titles, and it is listed only in the
    # Admin API.
    #
    # One per host. Its settings are the +sync+ settings
    # (WarpEngine::Feeds::Sync::Configuration); its +origins+ may not take +sync+,
    # because sync never passes on what came by sync.
    #
    #   feed :sync, type: :sync do
    #     outbound { enabled true }
    #   end
    #
    # Copies releases between WarpEngines and to other places. Each partner is a
    # WarpEngine::Feeds::Sync::Peer, and sync runs in two directions, each with its own
    # settings in the <tt>sync</tt> block (WarpEngine::Feeds::Sync::Configuration):
    #
    # [outbound] after every publish that did not itself come by sync,
    #            WarpEngine::Feeds::Sync::SyncService hands the release to every peer that
    #            takes outbound pushes, through the peer's
    #            WarpEngine::Feeds::Sync::Transport (+http+: the other engine's
    #            <tt>/build</tt> endpoints)
    # [inbound]  another engine pushes here with the +sync+ token this engine
    #            issued to its peer record; the <tt>/build</tt> endpoints check
    #            the inbound settings and mark the release's +origin+
    #
    #   WarpEngine.configure do
    #     sync do
    #       outbound do
    #         enabled true
    #         allowed_platforms %w[c64]
    #       end
    #       inbound do
    #         enabled true
    #       end
    #     end
    #   end
    class Sync < Base
      include Pushing
      include Receiving

      # Where a published release came from: the CI (or a person) or another
      # engine by sync. Only a +ci+ release is pushed on.
      SOURCES = %i[ci sync].freeze

      class << self
        # Returns +sync+.
        def type_name = "sync"

        # Returns +:trusted+.
        def audience = :trusted

        # Returns <tt>%w[ci]</tt>.
        def default_origins = %w[ci]

        # Returns the WarpEngine::Feeds::Sync::Configuration (WarpEngine::Configuration#sync).
        def config = WarpEngine.config.sync

        # Returns +true+ when this engine pushes to its peers.
        def outbound? = config.outbound.enabled?

        # Returns +true+ when this engine accepts pushes from its peers.
        def inbound? = config.inbound.enabled?
      end

      # Creates the feed under +key+ (by default +sync+) with +options+
      # (+origins+).
      def initialize(key = self.class.type_name, options = {})
        super
      end

      # Returns the WarpEngine::Feeds::Sync::Configuration.
      def settings = WarpEngine.config.sync

      # Returns +true+ when either direction is on.
      def enabled? = settings.outbound.enabled? || settings.inbound.enabled?

      # Returns +true+ when peers may push here (inbound on).
      def accepting? = settings.inbound.enabled?

      # Checks the options. Raises ConfigurationError on an unknown option or
      # an origin other than +ci+ and +remote+. Returns +self+.
      def validate!
        check_keys!(%i[origins])
        check_origins!(%w[ci remote])
        self
      end

      # Returns why +event+ does not go out: outbound sync is off. The peers'
      # filters decide per peer in WarpEngine::Feeds::Sync::SyncService.
      def refusal(_event)
        "outbound sync is off" unless settings.outbound.enabled?
      end

      # Queues the pushes of +event+ through WarpEngine::Feeds::Sync::SyncService: a
      # release (#dispatch), a gallery (#dispatch_images) or a removal
      # (#dispatch_removal). Returns the queued WarpEngine::Feeds::Sync::Event values.
      def dispatch(event)
        service = WarpEngine::Feeds::Sync::SyncService.new
        case event.kind
        when :publish
          release = event.release #: Catalog::Release
          service.dispatch(release, source: event.origin)
        when :images then service.dispatch_images(event.software, origin: event.origin == :sync ? "sync" : "local")
        when :remove_release, :remove_software then service.dispatch_removal(event.record)
        end
      end

      # Returns the sync log as the feed's delivery log
      # (WarpEngine::Feeds::Sync::DeliveryLog).
      def delivery_log = DeliveryLog.new(self)

      # Returns the Base#descriptor with whether the +outbound+ and the
      # +inbound+ direction are on.
      def descriptor = super.merge(outbound: settings.outbound.enabled?, inbound: settings.inbound.enabled?)
    end
  end
end
