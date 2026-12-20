module WarpEngine
  module Feeds
    # Reads and writes what the publishing feeds have put up
    # (WarpEngine::Feeds::FeedPublication).
    class FeedPublicationRepository < ApplicationRepository
      # Returns WarpEngine::Feeds::FeedPublication.
      def self.model = FeedPublication

      # Returns the publications of the feed +feed_key+ as a Hash of
      # software id to WarpEngine::Feeds::FeedPublication.
      def by_software(feed_key) = scope.where(feed_key: feed_key.to_s).index_by(&:software_id) # steep:ignore BlockTypeMismatch

      # Returns the publication of +software_id+ on the feed +feed_key+, or +nil+.
      def find_for(feed_key, software_id) = scope.find_by(feed_key: feed_key.to_s, software_id: software_id)

      # Returns the publication of +software_id+ on +feed_key+, or a new one (not saved).
      def find_or_initialize_for(feed_key, software_id)
        scope.find_or_initialize_by(feed_key: feed_key.to_s, software_id: software_id)
      end
    end
  end
end
