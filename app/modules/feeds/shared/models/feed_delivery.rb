module WarpEngine
  module Feeds
    # One line of the general delivery log (table +feed_deliveries+), kept by
    # the feeds that have no log of their own (the forks feed, and the types a
    # host registers): the +feed_key+, the +direction+, the +recipient+ (an
    # engine URL, an inbox), the +software+ and +release+ it is about and a
    # +subject+ that outlives them, the +event+ kind it carries
    # (WarpEngine::Catalog::Event, +nil+ on older lines), the +status+
    # (+pending+ while a manual feed waits for the admin,
    # WarpEngine::Feeds::Publishing), the other side's
    # +http_status+ and +message+, and the +attempts+.
    class FeedDelivery < ApplicationRecord
      self.table_name = "feed_deliveries"

      # The statuses, in the order a delivery passes them (WarpEngine::Feeds::Delivery::STATUSES).
      STATUSES = %w[pending queued succeeded failed skipped].freeze

      # The directions.
      DIRECTIONS = %w[outbound inbound].freeze

      # How many days a line is kept by default (WarpEngine::Feeds::DeliveryPruneJob).
      RETENTION_DAYS = 30

      belongs_to :software, optional: true, class_name: "WarpEngine::Catalog::Software"
      belongs_to :release, optional: true, class_name: "WarpEngine::Catalog::Release"

      enum :status, STATUSES.index_by(&:itself) # steep:ignore BlockTypeMismatch

      validates :feed_key, presence: true
      validates :direction, inclusion: { in: DIRECTIONS }

      # The columns the admin may filter on.
      def self.ransackable_attributes(_auth_object = nil) = %w[feed_key direction status recipient subject event created_at]

      # The associations the admin may filter on: none.
      def self.ransackable_associations(_auth_object = nil) = []
    end
  end
end
