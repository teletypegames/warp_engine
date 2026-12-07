module WarpEngine
  module ActivityPub
    # Another engine's catalog actor this one follows (table
    # +ap_remote_follows+): its +actor_uri+, +handle+, +inbox+ and
    # +engine_url+, the +status+ of the follow (+pending+ until it accepts),
    # the +follow_uri+ of our +Follow+ and the +last_error+. Its posts become
    # +remote_releases+. Soft-deletable.
    class RemoteFollow < ApplicationRecord
      self.table_name = "ap_remote_follows"

      include SoftDeletable

      # The statuses of a follow.
      STATUSES = %w[pending accepted rejected].freeze

      has_many :remote_releases, -> { kept }, class_name: "WarpEngine::ActivityPub::RemoteRelease", inverse_of: :ap_remote_follow, foreign_key: :ap_remote_follow_id

      validates :actor_uri, presence: true, uniqueness: true
      validates :status, inclusion: { in: WarpEngine::ActivityPub::RemoteFollow::STATUSES }

      scope :accepted, -> { kept.where(status: "accepted") }

      ActiveSupport.run_load_hooks(:warp_engine_ap_remote_follow, self)
    end
  end
end
