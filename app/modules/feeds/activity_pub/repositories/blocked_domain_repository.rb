module WarpEngine
  module Feeds
    class ActivityPub
      # Reads and writes the blocked fediverse domains
      # (WarpEngine::Feeds::ActivityPub::BlockedDomain).
      class BlockedDomainRepository < ApplicationRepository
        # Returns the model the repository works on, WarpEngine::Feeds::ActivityPub::BlockedDomain.
        def self.model = BlockedDomain

        # Returns every blocked domain record, as a relation.
        def listing = scope

        # Returns the names of the blocked domains, as stored.
        def domains = scope.pluck(:domain)
      end
    end
  end
end
