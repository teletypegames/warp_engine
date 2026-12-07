module WarpEngine
  module Catalog
    # Admin API view of a WarpEngine::Catalog::SoftwareStatus: id, key, label, position,
    # badge, +defaultVisible+, the number of kept softwares carrying it and
    # timestamps.
    class SoftwareStatusAdminSerializer < Blueprinter::Base
      identifier :id
      fields :key, :label, :position, :badge
      field :default_visible, name: :defaultVisible
      field(:softwareCount) { |status| WarpEngine::Catalog::Software.kept.where(status: status.key).count }
      include WarpEngine::Admin::Timestamps
    end
  end
end
