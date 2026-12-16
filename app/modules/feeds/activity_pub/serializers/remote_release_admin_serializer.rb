module WarpEngine
  module Feeds
    class ActivityPub
      # Admin API view of a WarpEngine::Feeds::ActivityPub::RemoteRelease: id, the follow, the
      # post's address, the software, version, channel and platform, its
      # addresses, notes and assets, when it was published, whether it is
      # hidden, and timestamps.
      class RemoteReleaseAdminSerializer < Blueprinter::Base
        identifier :id
        field(:followId) { |release| release.remote_follow&.id }
        field :object_uri, name: :objectUri
        field :software_name, name: :softwareName
        field :title
        field :version
        field :channel
        field :platform
        field :page_url, name: :pageUrl
        field :play_url, name: :playUrl
        field :image_url, name: :imageUrl
        field :notes
        field(:assets) { |release| release.assets || {} }
        field :published_at, name: :publishedAt
        field :hidden
        include Admin::Timestamps
      end
    end
  end
end
