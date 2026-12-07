module WarpEngine
  module Feeds
    class ActivityPub
      # Reads and writes the remote actors this server knows
      # (WarpEngine::Feeds::ActivityPub::RemoteActor).
      class RemoteActorRepository < ApplicationRepository
        # Returns the model the repository works on, WarpEngine::Feeds::ActivityPub::RemoteActor.
        def self.model = RemoteActor

        # Returns the remote actor at +uri+, or a new, unsaved one with it set.
        def find_or_initialize_by_uri(uri) = scope.find_or_initialize_by(uri: uri)

        # Deletes the remote actor at +uri+. Returns how many records went.
        def delete_by_uri(uri) = scope.where(uri: uri).delete_all
      end
    end
  end
end
