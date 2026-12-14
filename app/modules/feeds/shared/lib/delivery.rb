module WarpEngine
  module Feeds
    # steep:ignore:start

    # One line of a feed's delivery log, whatever table it lives in
    # (DeliveryLog): its +id+ in that table, the +feed+ key, the +direction+
    # (+outbound+, +inbound+), the +recipient+ (a peer, an inbox, an engine
    # URL), the +subject+ (<tt>name version</tt> or an activity), the +status+
    # (one of STATUSES), the other side's +code+, a +message+, the +attempts+
    # and when it was +created_at+.
    Delivery = ::Data.define(:id, :feed, :direction, :recipient, :subject, :status, :code, :message, :attempts, :created_at) do
      # The statuses a delivery passes, in order.
      const_set(:STATUSES, %w[pending queued succeeded failed skipped].freeze)

      # Returns the delivery as the Admin API answers it, with camelCase keys.
      def to_payload
        { id: id, feed: feed, direction: direction, recipient: recipient, subject: subject, status: status,
          code: code, message: message, attempts: attempts, createdAt: created_at&.iso8601(3) }
      end
    end
    # steep:ignore:end
  end
end
