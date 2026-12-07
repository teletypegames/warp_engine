module WarpEngine
  module Catalog
    # Admin API view of a WarpEngine::Catalog::PlatformLink: id, platform, name, URL,
    # position and timestamps.
    class PlatformLinkAdminSerializer < Blueprinter::Base
      identifier :id
      fields :platform, :name, :url, :position
      include WarpEngine::Admin::Timestamps
    end
  end
end
