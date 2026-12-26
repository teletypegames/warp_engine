module WarpEngine
  module Catalog
    # Catalog view of a WarpEngine::Catalog::SoftwareLink: id, timestamps (see
    # WarpEngine::TimestampFields), software id, label, URL, +store+ (whether
    # it is the software's page in a store) and +baseUrl+ (that store's home,
    # +nil+ for a plain link).
    class SoftwareLinkSerializer < Blueprinter::Base
      include TimestampFields

      field(:id)         { |link| link.id }
      field(:createdAt)  { |link| link.created_at&.utc&.strftime(TS_FORMAT) || GO_ZERO_TIME }
      field(:updatedAt)  { |link| link.updated_at&.utc&.strftime(TS_FORMAT) || GO_ZERO_TIME }
      field(:deletedAt)  { |link| link.deleted_at&.utc&.strftime(TS_FORMAT) }
      field(:softwareId) { |link| link.software_id }
      field :label
      field :url
      field(:store) { |link| link.store? }
      field :store_base_url, name: :baseUrl
    end
  end
end
