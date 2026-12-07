module WarpEngine
  module Catalog
    # Admin API view of a WarpEngine::Catalog::Download: id, file path, release and
    # software ids, IP address, user agent, referer, feed key, Client-Id and
    # timestamps.
    class DownloadAdminSerializer < Blueprinter::Base
      identifier :id
      field :file_path,  name: :filePath
      field :release_id, name: :releaseId
      field(:softwareId) { |download| download.release&.software_id }
      field :ip_address, name: :ipAddress
      field :user_agent, name: :userAgent
      field :referer
      field :feed
      field :client_id, name: :clientId
      include WarpEngine::Admin::Timestamps
    end
  end
end
