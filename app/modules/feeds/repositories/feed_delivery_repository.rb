module WarpEngine
  module Feeds
    # Reads and writes the general delivery log (WarpEngine::Feeds::FeedDelivery).
    #
    #   FeedDeliveryRepository.for_feed("forks").order(created_at: :desc)
    #   FeedDeliveryRepository.create!(feed_key: "forks", recipient: url)
    class FeedDeliveryRepository < ApplicationRepository
      # Returns WarpEngine::Feeds::FeedDelivery.
      def self.model = FeedDelivery

      # Returns the relation of the lines of the feed +feed_key+.
      def for_feed(feed_key) = scope.where(feed_key: feed_key)
    end
  end
end
