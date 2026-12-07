module WarpEngine
  module Feeds
    class ActivityPub
      # Reads and writes the outgoing deliveries, one per inbox and activity
      # (WarpEngine::Feeds::ActivityPub::Delivery).
      class DeliveryRepository < ApplicationRepository
        # Returns the model the repository works on, WarpEngine::Feeds::ActivityPub::Delivery.
        def self.model = Delivery

        # Deletes the deliveries created before +time+. Returns how many.
        def delete_older_than(time) = scope.where(created_at: ...time).delete_all

        # Returns the deliveries narrowed by the given +filters+ (a Hash, string
        # or symbol keys), each applied when present:
        #
        # [status]        only deliveries of this status
        # [actor_id]      only deliveries of this actor
        # [activity_type] only deliveries of this activity type
        def listing(filters = {})
          filters = filters.to_h.symbolize_keys
          relation = scope
          relation = relation.where(status: filters[:status]) if filters[:status].present?
          relation = relation.where(ap_actor_id: filters[:actor_id]) if filters[:actor_id].present?
          relation = relation.where(activity_type: filters[:activity_type]) if filters[:activity_type].present?
          relation
        end
      end
    end
  end
end
