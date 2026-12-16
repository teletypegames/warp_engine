module WarpEngine
  module Feeds
    class ActivityPub
      # Admin API view of a blocked domain (a HailingFrequencies::Block): id, domain, reason and timestamps.
      class BlockedDomainAdminSerializer < Blueprinter::Base
        identifier :id
        field :value, name: :domain
        field :reason
        include Admin::Timestamps
      end
    end
  end
end
