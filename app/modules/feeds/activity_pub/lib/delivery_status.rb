module WarpEngine
  module Feeds
    class ActivityPub
      # The engine's words for the state of a fediverse delivery (the delivery
      # log, the Admin API), over the states HailingFrequencies::Delivery keeps:
      #
      # [queued]    +pending+: waiting for its first or next try
      # [succeeded] +sent+
      # [failed]    +failed+: no try left
      # [skipped]   +gone+: the inbox answered 404 or 410
      module DeliveryStatus
        # The statuses, in the order a delivery passes them.
        STATUSES = %w[queued succeeded failed skipped].freeze

        # The engine's word for each stored state.
        FROM_STORED = { "pending" => "queued", "sent" => "succeeded", "failed" => "failed", "gone" => "skipped" }.freeze

        module_function

        # Returns the engine's word for the stored state +state+.
        def of(state) = FROM_STORED.fetch(state.to_s, state.to_s)

        # Returns the stored state of the engine's word +status+.
        def stored(status) = FROM_STORED.key(status.to_s) || status.to_s
      end
    end
  end
end
