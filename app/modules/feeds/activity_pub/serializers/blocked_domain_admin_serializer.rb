module WarpEngine
  module Feeds
    class ActivityPub
      # Admin API view of a WarpEngine::Feeds::ActivityPub::BlockedDomain: id, domain, reason and timestamps.
      class BlockedDomainAdminSerializer < Blueprinter::Base
        identifier :id
        field :domain
        field :reason
        include Admin::Timestamps
      end
    end
  end
end
