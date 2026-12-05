module WarpEngine
  module Admin
    # Admin API view of a WarpEngine::ApFollower: id, the actor followed, the
    # remote account, its inboxes and domain, and timestamps.
    class ApFollowerSerializer < Blueprinter::Base
      identifier :id
      field :ap_actor_id, name: :actorId
      field :actor_uri, name: :actorUri
      field :inbox
      field :shared_inbox, name: :sharedInbox
      field :domain
      include Timestamps
    end
  end
end
