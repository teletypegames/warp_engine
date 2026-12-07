module WarpEngine
  module Feeds
    class ActivityPub
      # Admin API view of a WarpEngine::Feeds::ActivityPub::RemoteFollow: id, the followed
      # actor, its handle and engine, the status, the last error, how many of
      # its releases are kept, and timestamps.
      class RemoteFollowAdminSerializer < Blueprinter::Base
        identifier :id
        field :actor_uri, name: :actorUri
        field :handle
        field :engine_url, name: :engineUrl
        field :status
        field :last_error, name: :lastError
        field(:releasesCount) { |follow| follow.remote_releases.count }
        include Admin::Timestamps
      end
    end
  end
end
