module WarpEngine
  module Catalog
    # Admin API view of a WarpEngine::Catalog::SoftwareLink: id, software id, label, URL
    # and timestamps.
    class SoftwareLinkAdminSerializer < Blueprinter::Base
      identifier :id
      field :software_id, name: :softwareId
      fields :label, :url
      include WarpEngine::Admin::Timestamps
    end
  end
end
