module WarpEngine
  module Admin
    # Admin API view of a WarpEngine::ApDelivery, without the payload: id,
    # actor, the activity's type and address, the inbox, the status, the
    # other side's answer, the attempts, when it went and timestamps.
    class ApDeliverySerializer < Blueprinter::Base
      identifier :id
      field :ap_actor_id, name: :actorId
      field :activity_type, name: :activityType
      field :activity_uri, name: :activityUri
      field :inbox
      field :status
      field :http_status, name: :httpStatus
      field :message
      field :attempts
      field :delivered_at, name: :deliveredAt
      include Timestamps
    end
  end
end
