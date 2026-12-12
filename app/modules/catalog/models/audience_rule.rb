module WarpEngine
  module Catalog
    # The admin's override of an audience rule (table +audience_rules+): the
    # audience +key+ (one of WarpEngine::Catalog::Audiences::KEYS) and its
    # +allow+ and +deny+ lists of <tt>tag:value</tt> entries
    # (WarpEngine::Catalog::TagRule). While a row exists it wins over the
    # host's code; deleting it returns to the code. A change refreshes the
    # feeds.
    class AudienceRule < ApplicationRecord
      self.table_name = "audience_rules"

      include Feeds::FeedRefreshing

      validates :key, presence: true, uniqueness: true, inclusion: { in: Audiences::KEYS }
      validate :entries_known

      # Sets the +allow+ list from a list or a String of entries separated by
      # commas or white space (as WarpEngine::Catalog::TagRule.build reads it).
      def allow=(value)
        super(TagRule.entries(value).to_a)
      end

      # Sets the +deny+ list like #allow=.
      def deny=(value)
        super(TagRule.entries(value).to_a)
      end

      # Returns the WarpEngine::Catalog::TagRule of the row.
      def rule = TagRule.build(allow: allow || [], deny: deny || [])

      private

      def entries_known
        unknown = rule.unknown
        errors.add(:base, "unknown tag or value: #{unknown.join(', ')}") if unknown.any?
      end
    end
  end
end
