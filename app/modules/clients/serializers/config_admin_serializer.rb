module WarpEngine
  module Clients
    # Admin API view of a WarpEngine::Clients::Config: id, client, the settings
    # the host made (+null+ where the default holds) and timestamps.
    class ConfigAdminSerializer < Blueprinter::Base
      identifier :id
      fields :client, :name, :subfolder, :statuses
      field :software_name, name: :softwareName
      field :store_key, name: :storeKey
      field :logo_urls, name: :logoUrls
      field :pinned_version, name: :pinnedVersion
      include WarpEngine::Admin::Timestamps
    end
  end
end
