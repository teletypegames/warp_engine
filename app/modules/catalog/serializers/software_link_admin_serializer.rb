module WarpEngine
  module Catalog
    # Admin API view of a WarpEngine::Catalog::SoftwareLink: id, software id, label, URL,
    # +store+ and +baseUrl+, the release last carried to the store and when,
    # +updated+, and timestamps.
    class SoftwareLinkAdminSerializer < Blueprinter::Base
      identifier :id
      field :software_id, name: :softwareId
      fields :label, :url
      field(:store) { |link, _options| link.store? }
      field :store_base_url, name: :baseUrl
      field :carried_release_id, name: :carriedReleaseId
      field :carried_at, name: :carriedAt
      field(:updated) { |link, _options| link.updated? }
      include Admin::Timestamps
    end
  end
end
