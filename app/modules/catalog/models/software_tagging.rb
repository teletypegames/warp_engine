module WarpEngine
  module Catalog
    # One named tag value of a software (table +software_taggings+): the
    # +software+, the +tag_key+ and the +value_key+ (see
    # WarpEngine::Catalog::Tags). A software has at most one row a tag.
    class SoftwareTagging < ApplicationRecord
      self.table_name = "software_taggings"

      belongs_to :software, class_name: "WarpEngine::Catalog::Software", inverse_of: :taggings

      validates :tag_key, presence: true, length: { maximum: Tags::KEY_LENGTH }, uniqueness: { scope: :software_id }
      validates :value_key, presence: true, length: { maximum: Tags::KEY_LENGTH }
    end
  end
end
