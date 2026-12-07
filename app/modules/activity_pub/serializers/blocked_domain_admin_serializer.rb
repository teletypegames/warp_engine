module WarpEngine
  module ActivityPub
    # Admin API view of a WarpEngine::ActivityPub::BlockedDomain: id, domain, reason and timestamps.
    class BlockedDomainAdminSerializer < Blueprinter::Base
      identifier :id
      field :domain
      field :reason
      include WarpEngine::Admin::Timestamps
    end
  end
end
