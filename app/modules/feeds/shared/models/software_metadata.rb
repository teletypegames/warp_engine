module WarpEngine
  module Feeds
    # A feed's own metadata of one software (table +feed_software_metadata+):
    # the values of the feed's schema (WarpEngine::Feeds::MetadataSchema) the
    # catalog has no mapping for, or that override a mapped one, as +data+ (a
    # JSON object). One row per feed and software. The metadata is the host's
    # own: a sync peer does not get it.
    class SoftwareMetadata < ApplicationRecord
      self.table_name = "feed_software_metadata"

      belongs_to :software, class_name: "WarpEngine::Catalog::Software"

      validates :feed_key, presence: true

      # Returns +data+ as a Hash with String keys (empty when unset).
      def values = (data || {}).to_h.deep_stringify_keys
    end
  end
end
