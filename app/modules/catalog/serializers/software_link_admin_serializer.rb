module WarpEngine
  module Catalog
    # Admin API view of a WarpEngine::Catalog::SoftwareLink: id, software id, label, URL,
    # kind, storefront, the update tracking (+trackUpdates+, the carried
    # release and when, +updated+) and timestamps.
    class SoftwareLinkAdminSerializer < Blueprinter::Base
      identifier :id
      field :software_id, name: :softwareId
      fields :label, :url, :kind, :storefront
      field :track_updates, name: :trackUpdates
      field :carried_release_id, name: :carriedReleaseId
      field :carried_at, name: :carriedAt
      field(:updated) { |link, _options| link.updated? }
      include Admin::Timestamps
    end
  end
end
