module WarpEngine
  module Feeds
    # Reads and writes the feeds' own metadata of the softwares
    # (WarpEngine::Feeds::SoftwareMetadata).
    class SoftwareMetadataRepository < ApplicationRepository
      # Returns WarpEngine::Feeds::SoftwareMetadata.
      def self.model = SoftwareMetadata

      # Returns the own metadata of +software_id+ on the feed +feed_key+, or +nil+.
      def find_for(feed_key, software_id) = scope.find_by(feed_key: feed_key.to_s, software_id: software_id)

      # Returns the own values of the softwares +software_ids+ on the feed
      # +feed_key+ in one query: a Hash of software id to its values (a Hash
      # with String keys); a software without any is left out.
      def values_for(feed_key, software_ids)
        scope.where(feed_key: feed_key.to_s, software_id: software_ids).to_h { |record| [ record.software_id, record.values ] }
      end

      # Returns the own metadata of +software_id+ on +feed_key+, or a new
      # record (not saved).
      def find_or_initialize_for(feed_key, software_id)
        scope.find_or_initialize_by(feed_key: feed_key.to_s, software_id: software_id)
      end
    end
  end
end
