module WarpEngine
  module Feeds
    class ActivityPub
      # A release another engine posted, from an engine this one follows (table
      # +ap_remote_releases+): the post's +object_uri+ and +actor_uri+, the
      # software's +software_name+, +title+ and +platform+, the +version+ and
      # +channel+, the +page_url+, +play_url+ and +image_url+, the +notes+, the
      # +assets+ (kind to address on that engine) and +published_at+. Nothing is
      # copied: the files stay on the other engine. An administrator can set it
      # +hidden+. Soft-deletable.
      class RemoteRelease < ApplicationRecord
        self.table_name = "ap_remote_releases"

        include SoftDeletable

        belongs_to :ap_remote_follow, inverse_of: :remote_releases, class_name: "WarpEngine::Feeds::ActivityPub::RemoteFollow"

        validates :object_uri, presence: true, uniqueness: true
        validates :software_name, :version, presence: true

        scope :listed, -> { kept.where(hidden: false).joins(:ap_remote_follow).merge(RemoteFollow.accepted) }
        scope :newest_first, -> { order(published_at: :desc, id: :desc) }

        ActiveSupport.run_load_hooks(:warp_engine_ap_remote_release, self)
      end
    end
  end
end
