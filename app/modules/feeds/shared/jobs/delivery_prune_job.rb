module WarpEngine
  module Feeds
    # Background job that keeps the delivery logs of every pushing feed short
    # (WarpEngine::Feeds.prune_deliveries): each log drops the lines older than
    # its retention (the sync log after +event_retention_days+, the fediverse
    # deliveries after +delivery_retention_days+, the general log after
    # WarpEngine::Feeds::FeedDelivery::RETENTION_DAYS). A host schedules it daily; it
    # does what WarpEngine::Feeds::Sync::EventPruneJob and WarpEngine::Feeds::ActivityPub::PruneJob
    # do for their logs, and the general log besides.
    class DeliveryPruneJob < ApplicationJob
      queue_as :default

      # Prunes every pushing feed's delivery log and logs how many lines went.
      # Returns the Hash of feed key to count.
      def perform
        counts = Feeds.prune_deliveries
        Rails.logger.info("[WarpEngine::Feeds] pruned deliveries: #{counts.map { |key, count| "#{key} #{count}" }.join(', ')}")
        counts
      end
    end
  end
end
