module WarpEngine
  module Feeds
    class ActivityPub
      # A domain whose follows are refused and whose activities are dropped
      # (table +ap_blocked_domains+), with the +reason+; besides
      # WarpEngine::Feeds::ActivityPub::Configuration#blocked_domains.
      class BlockedDomain < ApplicationRecord
        self.table_name = "ap_blocked_domains"

        validates :domain, presence: true, uniqueness: true, length: { maximum: 255 },
                           format: { with: /\A[a-z0-9.-]+\z/, message: "is not a domain name" }

        before_validation { self.domain = domain.to_s.strip.downcase.delete_prefix("@").presence }

        ActiveSupport.run_load_hooks(:warp_engine_ap_blocked_domain, self)
      end
    end
  end
end
