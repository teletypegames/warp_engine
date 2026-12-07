module WarpEngine
  module ActivityPub
    # Admin API view of a WarpEngine::ActivityPub::Follower: id, the actor followed, the
    # remote account, its inboxes and domain, and timestamps.
    class FollowerAdminSerializer < Blueprinter::Base
      identifier :id
      field :ap_actor_id, name: :actorId
      field :actor_uri, name: :actorUri
      field :inbox
      field :shared_inbox, name: :sharedInbox
      field :domain
      include WarpEngine::Admin::Timestamps
    end
  end
end
