module WarpEngine
  module Feeds
    class ActivityPub < Base
      # The delivery log of the ActivityPub feed: the fediverse deliveries
      # (WarpEngine::Feeds::ActivityPub::Delivery, one per inbox) read as WarpEngine::Feeds::Delivery
      # values; the recipient is the inbox, the subject the activity.
      class DeliveryLog < Feeds::DeliveryLog
        # Sends the delivery +id+ again
        # (WarpEngine::Feeds::ActivityPub::DeliveryService#retry) and returns it as a
        # WarpEngine::Feeds::Delivery. Raises ActiveRecord::RecordNotFound for an
        # unknown line.
        def retry(id) = delivery(WarpEngine::Feeds::ActivityPub::DeliveryService.new.retry(WarpEngine::Feeds::ActivityPub::DeliveryRepository.find(id)))

        # Removes the deliveries older than +days+ days, by default the
        # ActivityPub settings' +delivery_retention_days+. Returns how many it removed.
        def prune(days = WarpEngine::Feeds::ActivityPub.config.delivery_retention_days)
          return 0 unless days.to_i.positive?

          WarpEngine::Feeds::ActivityPub::DeliveryRepository.delete_older_than(days.to_i.days.ago)
        end

        private

        def scope = WarpEngine::Feeds::ActivityPub::DeliveryRepository.new.scope

        def delivery(record)
          Feeds::Delivery.new(id: record.id, feed: feed.key, direction: "outbound", recipient: record.inbox,
                                   subject: [ record.activity_type, record.activity_uri ].compact.join(" "),
                                   status: record.status, code: record.http_status, message: record.message,
                                   attempts: record.attempts, created_at: record.created_at)
        end
      end
    end
  end
end
