module WarpEngine
  module Feeds
    class Sync
      # One line of the sync log (table +sync_events+): a push to a
      # WarpEngine::Feeds::Sync::Peer (+outbound+) or a release a peer pushed here
      # (+inbound+, with the +token_prefix+ it came with). It names the release
      # by +software_name+, +platform+ and +version+, and links the +software+
      # and the +release+ while they exist; it records the +status+, the +step+ it stopped at,
      # the other side's +http_status+ and +message+, the files and +bytes+
      # sent, the +duration_ms+ and the +attempt+. Written only while
      # WarpEngine::Feeds::Sync::Configuration#events? holds.
      class Event < ApplicationRecord
        self.table_name = "sync_events"

        # The directions.
        DIRECTIONS = %w[outbound inbound].freeze

        # The statuses, in the order a push passes them.
        STATUSES = %w[queued running succeeded failed skipped].freeze

        belongs_to :sync_peer, optional: true, inverse_of: :sync_events, class_name: "WarpEngine::Feeds::Sync::Peer"
        belongs_to :software, optional: true, class_name: "WarpEngine::Catalog::Software"
        belongs_to :release, optional: true, class_name: "WarpEngine::Catalog::Release"

        enum :direction, DIRECTIONS.index_by(&:itself) # steep:ignore BlockTypeMismatch
        enum :status, STATUSES.index_by(&:itself) # steep:ignore BlockTypeMismatch

        validates :direction, :status, presence: true

        scope :recent, -> { order(created_at: :desc, id: :desc) }

        # Allows the peer and software associations in Ransack searches.
        def self.ransackable_associations(auth_object = nil) = %w[sync_peer software]

        # Allows the plain columns in Ransack searches.
        def self.ransackable_attributes(auth_object = nil)
          %w[id sync_peer_id software_id direction status software_name platform version http_status created_at]
        end

        ActiveSupport.run_load_hooks(:warp_engine_sync_event, self)
      end
    end
  end
end
