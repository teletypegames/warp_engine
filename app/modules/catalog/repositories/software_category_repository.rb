module WarpEngine
  module Catalog
    # Reads and registers the software categories
    # (WarpEngine::Catalog::SoftwareCategory).
    #
    #   SoftwareCategoryRepository.keys
    #   SoftwareCategoryRepository.register("shooter")
    class SoftwareCategoryRepository < ApplicationRepository
      # Returns WarpEngine::Catalog::SoftwareCategory.
      def self.model = SoftwareCategory

      # Returns the relation of every category in display order.
      def ordered = scope.ordered

      # Returns every category key in display order.
      def keys = scope.ordered.pluck(:key)

      # Returns the label of the category +key+, or +nil+ when there is no
      # such category.
      def label_of(key) = scope.find_by(key: key)&.label

      # Returns the category with +key+, creating it at the end of the order with
      # the key as its label and +needs_review+ set when there is none. Returns
      # +nil+ for a blank key.
      def register(key)
        return nil if key.blank?

        scope.find_or_create_by!(key: key) do |category|
          category.label = key
          category.needs_review = true
          category.position = scope.maximum(:position).to_i + 1
        end
      end
    end
  end
end
