module WarpEngine
  module Feeds
    class ActivityPub
      # Reads and writes the likes and boosts of the posts
      # (WarpEngine::Feeds::ActivityPub::Reaction).
      class ReactionRepository < ApplicationRepository
        # Returns the model the repository works on, WarpEngine::Feeds::ActivityPub::Reaction.
        def self.model = Reaction

        # Returns the reactions the activity +activity_uri+ of +actor_uri+
        # made, with their notes, as a relation.
        def for_activity(activity_uri, actor_uri:)
          scope.where(activity_uri: activity_uri, actor_uri: actor_uri).includes(:ap_note)
        end

        # Returns the reactions of the remote actor +actor_uri+, with their
        # notes, as a relation.
        def by_actor(actor_uri) = scope.where(actor_uri: actor_uri).includes(:ap_note)
      end
    end
  end
end
