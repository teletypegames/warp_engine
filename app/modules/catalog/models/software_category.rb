module WarpEngine
  module Catalog
    # A category a software may carry (table +software_categories+): its
    # +key+ (the value of WarpEngine::Catalog::Software +category+), a display +label+
    # and +position+ (scope +ordered+), and +needs_review+ for categories
    # registered automatically.
    class SoftwareCategory < ApplicationRecord
      self.table_name = "software_categories"

      validates :key, presence: true, uniqueness: true, length: { maximum: 64 }
      validates :label, presence: true, length: { maximum: 128 }
      validates :position, numericality: { only_integer: true }

      scope :ordered, -> { order(:position, :key) }
    end
  end
end
