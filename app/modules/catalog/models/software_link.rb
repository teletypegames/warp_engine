module WarpEngine
  module Catalog
    # A labelled link of a software to a page somewhere else (table
    # +software_links+). Needs a +label+ and a +url+. Its +kind+ is +link+ (a
    # plain link) or +store+: the software's page in a store somewhere else,
    # whose +storefront+ names one of WarpEngine::Catalog::Storefronts, so a
    # client can show it apart. Soft-deletable. The git repository a software
    # is built from is not a link but its WarpEngine::Catalog::SoftwareSource.
    class SoftwareLink < ApplicationRecord
      self.table_name = "software_links"

      # The kinds of a link.
      KINDS = %w[link store].freeze

      include SoftDeletable

      belongs_to :software, class_name: "WarpEngine::Catalog::Software"

      validates :label, presence: true
      validates :url, presence: true
      validates :kind, inclusion: { in: KINDS }
      validate :storefront_matches_kind

      # Returns +true+ for a store link.
      def store? = kind == "store"

      # Returns the WarpEngine::Catalog::Storefronts::Storefront of a store
      # link, or +nil+.
      def storefront_record = store? ? Storefronts.find(storefront) : nil

      ActiveSupport.run_load_hooks(:warp_engine_software_link, self)

      private

      def storefront_matches_kind
        if store?
          errors.add(:storefront, "must be one of #{Storefronts.keys.join(', ').presence || '(none declared)'}") unless Storefronts.exists?(storefront)
        elsif storefront.present?
          errors.add(:storefront, "is only for a store link")
        end
      end
    end
  end
end
