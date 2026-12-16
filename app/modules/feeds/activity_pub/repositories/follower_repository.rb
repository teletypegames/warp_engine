module WarpEngine
  module Feeds
    class ActivityPub
      # Reads and writes the remote followers of the actors
      # (HailingFrequencies::Follower, table +hf_followers+).
      class FollowerRepository < ApplicationRepository
        # Returns the model the repository works on, HailingFrequencies::Follower.
        def self.model = HailingFrequencies::Follower

        # Returns the follower +actor_uri+ of the actor +actor_id+, or a new,
        # unsaved one with both set.
        def find_or_initialize(actor_id:, actor_uri:) = scope.find_or_initialize_by(actor_id: actor_id, uri: actor_uri)

        # Removes the follower +actor_uri+ of the actor +actor_id+. Returns how
        # many records went.
        def remove(actor_id:, actor_uri:) = scope.where(actor_id: actor_id, uri: actor_uri).delete_all

        # Removes every follow of the remote actor +actor_uri+. Returns how many
        # records went.
        def remove_actor(actor_uri) = scope.where(uri: actor_uri).delete_all

        # Returns how many followers each of the engine's actors has, as a Hash
        # of actor id to count.
        def counts_by_actor = scope.where(actor_id: Actor.of_engine.select(:id)).group(:actor_id).count

        # Returns the newest +limit+ followers of +actor+.
        def newest_of(actor, limit:) = scope.where(actor_id: actor.id).order(created_at: :desc).limit(limit).to_a

        # Removes the followers from +domain+ and its subdomains, of every
        # actor. Returns how many records went.
        def remove_domain(domain)
          scope.where(domain: domain).or(scope.where("domain LIKE ?", "%.#{domain}")).delete_all
        end
      end
    end
  end
end
