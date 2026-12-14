module WarpEngine
  module Feeds
    # Reads and writes the admin's feed settings (WarpEngine::Feeds::FeedSetting).
    class FeedSettingRepository < ApplicationRepository
      # Returns WarpEngine::Feeds::FeedSetting.
      def self.model = FeedSetting

      # Returns the setting of the feed +feed_key+, or +nil+.
      def find_for(feed_key) = scope.find_by(feed_key: feed_key.to_s)

      # Returns the setting of the feed +feed_key+, or a new one (not saved).
      def find_or_initialize_for(feed_key) = scope.find_or_initialize_by(feed_key: feed_key.to_s)
    end
  end
end
