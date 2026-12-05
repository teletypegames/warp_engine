module WarpEngine
  module Admin
    # Admin API view of a WarpEngine::ApBlockedDomain: id, domain, reason and timestamps.
    class ApBlockedDomainSerializer < Blueprinter::Base
      identifier :id
      field :domain
      field :reason
      include Timestamps
    end
  end
end
