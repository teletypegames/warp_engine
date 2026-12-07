module WarpEngine
  module Catalog
    # Admin API view of a WarpEngine::Catalog::SoftwareCategory: id, key, label,
    # position, +needsReview+, the number of kept softwares carrying it and
    # timestamps.
    class SoftwareCategoryAdminSerializer < Blueprinter::Base
      identifier :id
      fields :key, :label, :position
      field :needs_review, name: :needsReview
      field(:softwareCount) { |category| Software.kept.where(category: category.key).count }
      include Admin::Timestamps
    end
  end
end
