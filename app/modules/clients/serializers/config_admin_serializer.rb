module WarpEngine
  module Clients
    # Admin API view of a WarpEngine::Clients::Config: id, client, the settings
    # the host made (+null+ where the default holds) and timestamps.
    class ConfigAdminSerializer < Blueprinter::Base
      identifier :id
      fields :client, :name, :subfolder
      field :allowed_tags, name: :allowedTags
      field :denied_tags, name: :deniedTags
      field :software_name, name: :softwareName
      field :store_key, name: :storeKey
      field :logo_urls, name: :logoUrls
      field :pinned_version, name: :pinnedVersion
      include Admin::Timestamps
    end
  end
end
