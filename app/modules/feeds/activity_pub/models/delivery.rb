module WarpEngine
  module Feeds
    class ActivityPub
      # One line of the delivery log (table +ap_deliveries+): an activity of an
      # actor sent to an +inbox+, with its +activity_type+, +activity_uri+, the
      # JSON +payload+, the +status+, the other side's +http_status+ and
      # +message+, the +attempts+ and when it was +delivered_at+.
      class Delivery < ApplicationRecord
        self.table_name = "ap_deliveries"

        # The statuses, in the order a delivery passes them.
        STATUSES = %w[queued succeeded failed skipped].freeze

        belongs_to :ap_actor, optional: true, class_name: "WarpEngine::Feeds::ActivityPub::Actor"

        enum :status, STATUSES.index_by(&:itself)

        validates :activity_type, :inbox, :payload, presence: true

        scope :recent, -> { order(created_at: :desc, id: :desc) }

        # Allows the plain columns in Ransack searches, without the payload.
        def self.ransackable_attributes(auth_object = nil)
          %w[id ap_actor_id activity_type activity_uri inbox status http_status attempts created_at delivered_at]
        end

        ActiveSupport.run_load_hooks(:warp_engine_ap_delivery, self)
      end
    end
  end
end
