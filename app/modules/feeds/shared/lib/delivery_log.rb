module WarpEngine
  module Feeds
    # The delivery log of a pushing feed (WarpEngine::Feeds::Pushing#delivery_log),
    # read as WarpEngine::Feeds::Delivery values whatever table it lives in. This base
    # reads the general log, WarpEngine::Feeds::FeedDelivery, under the feed's key;
    # the sync feed (Feeds::Sync::DeliveryLog, +sync_events+) and the
    # ActivityPub feed (Feeds::ActivityPub::DeliveryLog, +ap_deliveries+) keep
    # their own tables behind their own adapters.
    #
    # An adapter answers #recent, #find, #retry and #prune.
    class DeliveryLog
      # The feed (a WarpEngine::Feeds::Base) whose log this is.
      attr_reader :feed

      # [feed] the pushing feed
      def initialize(feed)
        @feed = feed
      end

      # Returns the newest +limit+ deliveries, newest first, as
      # WarpEngine::Feeds::Delivery values.
      def recent(limit: 100) = scope.order(created_at: :desc, id: :desc).limit(limit).map { |record| delivery(record) }

      # Returns the WarpEngine::Feeds::Delivery +id+. Raises
      # ActiveRecord::RecordNotFound when the log has no such line.
      def find(id) = delivery(scope.find(id)) # steep:ignore UnresolvedOverloading

      # Sends the delivery +id+ again through the feed (Pushing#redeliver)
      # and returns it as a WarpEngine::Feeds::Delivery. Raises
      # ActiveRecord::RecordNotFound for an unknown line and
      # WarpEngine::ConfigurationError when the feed cannot send it again.
      def retry(id)
        record = scope.find(id) # steep:ignore UnresolvedOverloading
        feed.redeliver(record)
        delivery(record.reload)
      end

      # Removes the lines older than +days+ days (nothing for 0 or less),
      # never a +pending+ one.
      # Returns how many it removed.
      def prune(days = FeedDelivery::RETENTION_DAYS)
        return 0 unless days.to_i.positive?

        FeedDeliveryRepository.prune_before(feed.key, days.to_i.days.ago)
      end

      private

      def scope = FeedDeliveryRepository.for_feed(feed.key)

      def delivery(record)
        Delivery.new(id: record.id, feed: feed.key, direction: record.direction, recipient: record.recipient,
                                 subject: record.subject, status: record.status, code: record.http_status,
                                 message: record.message, attempts: record.attempts, created_at: record.created_at)
      end
    end
  end
end
