module WarpEngine
  module Feeds
    class ActivityPub
      # A remote account following an actor of this server (table
      # +ap_followers+): its +actor_uri+, the +inbox+ and +shared_inbox+ posts
      # go to, and its +domain+.
      class Follower < ApplicationRecord
        self.table_name = "ap_followers"

        belongs_to :ap_actor, inverse_of: :followers, class_name: "WarpEngine::Feeds::ActivityPub::Actor"

        validates :actor_uri, :inbox, :domain, presence: true
        validates :actor_uri, uniqueness: { scope: :ap_actor_id }

        # Returns the inbox a post goes to: the shared one when the server has one.
        def delivery_inbox = shared_inbox.presence || inbox

        ActiveSupport.run_load_hooks(:warp_engine_ap_follower, self)
      end
    end
  end
end
