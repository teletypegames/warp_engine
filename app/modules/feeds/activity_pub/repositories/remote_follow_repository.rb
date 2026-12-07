module WarpEngine
  module Feeds
    class ActivityPub
      # Reads and writes the follows of other engines
      # (WarpEngine::Feeds::ActivityPub::RemoteFollow).
      class RemoteFollowRepository < ApplicationRepository
        # Returns the model the repository works on, WarpEngine::Feeds::ActivityPub::RemoteFollow.
        def self.model = RemoteFollow

        # Returns the kept follow of the remote actor +actor_uri+, or +nil+.
        def find_kept_by_actor(actor_uri) = scope.kept.find_by(actor_uri: actor_uri)

        # Returns the soft-deleted follow of +actor_uri+, restored in memory and
        # not yet saved, or a new one (WarpEngine::SoftDeletable.revive).
        def revive_for_actor(actor_uri) = self.class.model.revive(actor_uri: actor_uri)

        # Returns the accepted, kept follow with the id +id+, or +nil+.
        def find_accepted(id) = scope.accepted.find_by(id: id)

        # Returns the accepted, kept follows, as a relation.
        def accepted = scope.accepted

        # Returns the kept follow with the id +id+. Raises
        # ActiveRecord::RecordNotFound.
        def find_kept!(id) = scope.kept.find(id)

        # Returns the kept follows, narrowed by the given +filters+ (a Hash,
        # string or symbol keys):
        #
        # [status] only follows of this status, when present
        def listing(filters = {})
          filters = filters.to_h.symbolize_keys
          relation = scope.kept
          relation = relation.where(status: filters[:status]) if filters[:status].present?
          relation
        end
      end
    end
  end
end
