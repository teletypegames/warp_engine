module WarpEngine
  module Feeds
    class ActivityPub < Base
      # The delivery log of the ActivityPub feed: the fediverse deliveries
      # (WarpEngine::ActivityPub::Delivery, one per inbox) read as WarpEngine::Feeds::Delivery
      # values; the recipient is the inbox, the subject the activity.
      class DeliveryLog < Feeds::DeliveryLog
        # Sends the delivery +id+ again
        # (WarpEngine::ActivityPub::DeliveryService#retry) and returns it as a
        # WarpEngine::Feeds::Delivery. Raises ActiveRecord::RecordNotFound for an
        # unknown line.
        def retry(id) = delivery(WarpEngine::ActivityPub::DeliveryService.new.retry(WarpEngine::ActivityPub::DeliveryRepository.find(id)))

        # Removes the deliveries older than +days+ days, by default the
        # ActivityPub settings' +delivery_retention_days+. Returns how many it removed.
        def prune(days = WarpEngine::ActivityPub.config.delivery_retention_days)
          return 0 unless days.to_i.positive?

          WarpEngine::ActivityPub::DeliveryRepository.delete_older_than(days.to_i.days.ago)
        end

        private

        def scope = WarpEngine::ActivityPub::DeliveryRepository.new.scope

        def delivery(record)
          Delivery.new(id: record.id, feed: feed.key, direction: "outbound", recipient: record.inbox,
                                   subject: [ record.activity_type, record.activity_uri ].compact.join(" "),
                                   status: record.status, code: record.http_status, message: record.message,
                                   attempts: record.attempts, created_at: record.created_at)
        end
      end
    end
  end
end
