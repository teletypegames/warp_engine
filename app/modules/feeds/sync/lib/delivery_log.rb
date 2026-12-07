module WarpEngine
  module Feeds
    class Sync < Base
      # The delivery log of the sync feed: the sync log (WarpEngine::Feeds::Sync::Event,
      # both directions) read as WarpEngine::Feeds::Delivery values. A +running+ push
      # reads as +queued+; the recipient is the peer's label.
      class DeliveryLog < Feeds::DeliveryLog
        # Pushes the release of the outbound line +id+ to its peer again
        # (WarpEngine::Feeds::Sync::SyncService#retry) and returns the new line as a
        # WarpEngine::Feeds::Delivery. Raises ActiveRecord::RecordNotFound for an
        # unknown line and WarpEngine::ConfigurationError for a line that
        # cannot be sent again (inbound, or its release or peer is gone).
        def retry(id)
          event = WarpEngine::Feeds::Sync::SyncService.new.retry(WarpEngine::Feeds::Sync::EventRepository.find(id))
          raise ConfigurationError, "sync event #{id} cannot be pushed again" if event.nil?

          delivery(event)
        end

        # Removes the sync log lines older than +days+ days, by default the
        # sync settings' +event_retention_days+. Returns how many it removed.
        def prune(days = WarpEngine.config.sync.event_retention_days)
          return 0 unless days.to_i.positive?

          scope.where(created_at: ...days.to_i.days.ago).delete_all
        end

        private

        def scope = WarpEngine::Feeds::Sync::EventRepository.all

        def delivery(record)
          Feeds::Delivery.new(id: record.id, feed: feed.key, direction: record.direction, recipient: record.sync_peer&.label,
                                   subject: [ record.software_name, record.version ].compact.join(" "),
                                   status: record.status == "running" ? "queued" : record.status, code: record.http_status,
                                   message: record.message, attempts: record.attempt.to_i, created_at: record.created_at)
        end
      end
    end
  end
end
