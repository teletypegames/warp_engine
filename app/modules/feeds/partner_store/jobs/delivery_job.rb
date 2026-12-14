module WarpEngine
  module Feeds
    class PartnerStore
      # Background job that carries out one line of a partner store's delivery
      # log (WarpEngine::Feeds::PartnerStore::DeliveryService); retried on
      # network errors.
      class DeliveryJob < ApplicationJob
        queue_as :default

        retry_on Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNREFUSED, SocketError, wait: 5.minutes, attempts: 3

        # Carries out the WarpEngine::Feeds::FeedDelivery +line_id+ of the feed
        # +feed_key+. Does nothing when the feed or the line is gone or the
        # feed is not a partner store.
        def perform(feed_key, line_id)
          feed = Feeds[feed_key]
          line = FeedDeliveryRepository.find_by(id: line_id)
          return unless feed.is_a?(PartnerStore) && line

          DeliveryService.new.deliver(feed: feed, line: line)
        end
      end
    end
  end
end
