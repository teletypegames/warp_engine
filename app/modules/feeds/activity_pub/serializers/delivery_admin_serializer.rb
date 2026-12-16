module WarpEngine
  module Feeds
    class ActivityPub
      # Admin API view of a delivery of the catalog's actors (a
      # HailingFrequencies::Delivery), without the payload: id,
      # actor, the activity's type and address, the inbox, the status, the
      # other side's answer, the attempts, when it went and timestamps; the
      # status in the engine's words (DeliveryStatus).
      class DeliveryAdminSerializer < Blueprinter::Base
        identifier :id
        field :actor_id, name: :actorId
        field :activity_type, name: :activityType
        field :activity_uri, name: :activityUri
        field :inbox
        field(:status) { |delivery| DeliveryStatus.of(delivery.status) }
        field :http_status, name: :httpStatus
        field :last_error, name: :message
        field :attempts
        field :sent_at, name: :deliveredAt
        include Admin::Timestamps
      end
    end
  end
end
