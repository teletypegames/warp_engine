module WarpEngine
  module Feeds
    class ActivityPub
      # Reads and writes the engines the catalog follows
      # (WarpEngine::Feeds::ActivityPub::RemoteFollow, the catalog actor's rows
      # of HailingFrequencies' +hf_followings+).
      class RemoteFollowRepository < ApplicationRepository
        # Returns the model the repository works on, WarpEngine::Feeds::ActivityPub::RemoteFollow.
        def self.model = RemoteFollow

        # A repository over +scope+, by default the follows of the catalog's actor.
        def initialize(scope = nil)
          super(scope || RemoteFollow.of_engine)
        end

        # Returns the follow of the remote actor +actor_uri+, or +nil+.
        def find_by_actor(actor_uri) = scope.find_by(uri: actor_uri)

        # Returns the follow of the remote actor +actor_uri+ by +instance+, or
        # a new, unsaved one.
        def find_or_initialize_for(instance, actor_uri) = scope.find_or_initialize_by(actor_id: instance.id, uri: actor_uri)

        # Returns the accepted follow with the id +id+, or +nil+.
        def find_accepted(id) = scope.accepted.find_by(id: id)

        # Returns the accepted follows.
        def accepted = scope.accepted

        # Returns the follow with the id +id+. Raises ActiveRecord::RecordNotFound.
        def find_kept!(id) = scope.find(id)

        # Returns the follows, narrowed by +filters+: +status+.
        def listing(filters = {})
          filters = filters.to_h.symbolize_keys
          relation = scope
          relation = relation.where(state: filters[:status]) if filters[:status].present?
          relation
        end
      end
    end
  end
end
