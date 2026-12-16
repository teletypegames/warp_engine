module WarpEngine
  module Feeds
    class ActivityPub
      # Reads and writes the likes and boosts of the posts
      # (HailingFrequencies::Reaction, table +hf_reactions+).
      class ReactionRepository < ApplicationRepository
        # Returns the model the repository works on, HailingFrequencies::Reaction.
        def self.model = HailingFrequencies::Reaction

        # Records a reaction (+kind+, +actor_uri+, +activity_uri+) to +note+.
        # Returns it. Raises ActiveRecord::RecordNotUnique or
        # ActiveRecord::RecordInvalid when it is there already.
        def create_for!(note, kind:, actor_uri:, activity_uri:)
          scope.create!(item_id: note.id, kind: kind, actor_uri: actor_uri, activity_uri: activity_uri)
        end

        # Returns the reactions of +note+ of +kind+ by +actor_uri+.
        def of_note(note, kind:, actor_uri:) = scope.where(item_id: note.id, kind: kind, actor_uri: actor_uri)

        # Returns the reactions the activity +activity_uri+ of +actor_uri+
        # brought, with their posts.
        def for_activity(activity_uri, actor_uri:)
          scope.where(activity_uri: activity_uri, actor_uri: actor_uri).includes(:item)
        end

        # Returns the reactions of the remote actor +actor_uri+, with their posts.
        def by_actor(actor_uri) = scope.where(actor_uri: actor_uri).includes(:item)
      end
    end
  end
end
