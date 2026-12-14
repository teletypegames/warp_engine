module WarpEngine
  module Feeds
    # Reads and writes the feeds' own metadata of the softwares
    # (WarpEngine::Feeds::SoftwareMetadata).
    class SoftwareMetadataRepository < ApplicationRepository
      # Returns WarpEngine::Feeds::SoftwareMetadata.
      def self.model = SoftwareMetadata

      # Returns the own metadata of +software_id+ on the feed +feed_key+, or +nil+.
      def find_for(feed_key, software_id) = scope.find_by(feed_key: feed_key.to_s, software_id: software_id)

      # Returns the own metadata of +software_id+ on +feed_key+, or a new
      # record (not saved).
      def find_or_initialize_for(feed_key, software_id)
        scope.find_or_initialize_by(feed_key: feed_key.to_s, software_id: software_id)
      end
    end
  end
end
