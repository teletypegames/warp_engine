module WarpEngine
  module Feeds
    class ActivityPub
      # Reads the delivery log of the catalog's actors: their
      # HailingFrequencies::Delivery records (table +hf_deliveries+), told in
      # the engine's words (DeliveryStatus).
      class DeliveryRepository < ApplicationRepository
        # Returns the model the repository works on, HailingFrequencies::Delivery.
        def self.model = HailingFrequencies::Delivery

        # A repository over +scope+, by default the deliveries of the engine's actors.
        def initialize(scope = nil)
          super(scope || HailingFrequencies::Delivery.where(actor_id: Actor.of_engine.select(:id)))
        end

        # Deletes the deliveries created before +time+. Returns how many.
        def delete_older_than(time) = scope.where(created_at: ...time).delete_all

        # Returns the deliveries, narrowed by +filters+: +status+ (the engine's
        # word, DeliveryStatus::STATUSES), +actor_id+ and +activity_type+.
        def listing(filters = {})
          filters = filters.to_h.symbolize_keys
          relation = scope
          relation = relation.where(status: DeliveryStatus.stored(filters[:status])) if filters[:status].present?
          relation = relation.where(actor_id: filters[:actor_id]) if filters[:actor_id].present?
          relation = relation.where(activity_type: filters[:activity_type]) if filters[:activity_type].present?
          relation
        end
      end
    end
  end
end
