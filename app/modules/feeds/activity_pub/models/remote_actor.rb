module WarpEngine
  module Feeds
    class ActivityPub
      # A remote actor this server has read (table +ap_remote_actors+): its
      # +uri+, the +key_id+ and +public_key+ its requests are checked with, its
      # +inbox+ and +shared_inbox+, its +handle+ and when it was +fetched_at+.
      class RemoteActor < ApplicationRecord
        self.table_name = "ap_remote_actors"

        validates :uri, presence: true, uniqueness: true

        # Returns the inbox a post goes to: the shared one when the server has one.
        def delivery_inbox = shared_inbox.presence || inbox

        ActiveSupport.run_load_hooks(:warp_engine_ap_remote_actor, self)
      end
    end
  end
end
