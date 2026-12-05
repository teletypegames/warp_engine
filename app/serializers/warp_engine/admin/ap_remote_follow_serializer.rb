module WarpEngine
  module Admin
    # Admin API view of a WarpEngine::ApRemoteFollow: id, the followed
    # actor, its handle and engine, the status, the last error, how many of
    # its releases are kept, and timestamps.
    class ApRemoteFollowSerializer < Blueprinter::Base
      identifier :id
      field :actor_uri, name: :actorUri
      field :handle
      field :engine_url, name: :engineUrl
      field :status
      field :last_error, name: :lastError
      field(:releasesCount) { |follow| follow.remote_releases.count }
      include Timestamps
    end
  end
end
