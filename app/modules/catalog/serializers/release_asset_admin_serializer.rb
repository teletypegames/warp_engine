module WarpEngine
  module Catalog
    # Admin API view of a WarpEngine::Catalog::ReleaseAsset: id, release id, kind, path
    # and timestamps.
    class ReleaseAssetAdminSerializer < Blueprinter::Base
      identifier :id
      field :release_id, name: :releaseId
      fields :kind, :path
      include WarpEngine::Admin::Timestamps
    end
  end
end
