module WarpEngine
  module Catalog
    # Admin API view of a WarpEngine::Catalog::Release: id, software id, version, +channel+, the
    # commit the CI built it from, its +notes+, its assets sorted by kind (as
    # ReleaseAssetSerializer) and timestamps.
    class ReleaseAdminSerializer < Blueprinter::Base
      identifier :id
      field :software_id, name: :softwareId
      field :version
      field :channel
      field :commit_sha, name: :commitSha
      field :notes
      field(:assets) { |release| WarpEngine::Catalog::ReleaseAssetAdminSerializer.render_as_hash(release.release_assets.sort_by(&:kind)) }
      include WarpEngine::Admin::Timestamps
    end
  end
end
