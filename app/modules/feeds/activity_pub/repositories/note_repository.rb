module WarpEngine
  module Feeds
    class ActivityPub
      # Reads and writes the posts of the actors (WarpEngine::Feeds::ActivityPub::Note).
      class NoteRepository < ApplicationRepository
        # Returns the model the repository works on, WarpEngine::Feeds::ActivityPub::Note.
        def self.model = Note

        # Returns the note (deleted or not) of +actor+ (a
        # WarpEngine::Feeds::ActivityPub::Actor) for +release+ (a
        # WarpEngine::Catalog::Release), or +nil+.
        def find_for(actor, release) = scope.find_by(ap_actor_id: actor.id, release_id: release.id)

        # Returns +true+ when +actor+ has a note (deleted or not) for +release+.
        def posted?(actor, release) = scope.exists?(ap_actor_id: actor.id, release_id: release.id)

        # Returns the kept note with the id +id+, or +nil+.
        def find_kept(id) = scope.kept.find_by(id: id)

        # Returns the note with the id +id+, its release, software and images
        # loaded: a kept one, or with +deleted+ a soft-deleted one too. Returns
        # +nil+ when there is none.
        def find_with_release(id, deleted: false)
          (deleted ? scope : scope.kept).includes(release: { software: :software_images }).find_by(id: id)
        end

        # Returns the kept notes of the enabled actors, as a relation (the posts
        # the catalog's actor announces).
        def of_enabled_actors = scope.kept.joins(:ap_actor).merge(Actor.enabled)

        # Returns how many likes and boosts the kept notes of each actor got,
        # as a Hash of actor id to <tt>[likes, boosts]</tt>.
        def reaction_totals_by_actor
          scope.kept.group(:ap_actor_id).pluck(:ap_actor_id, Arel.sql("SUM(likes_count)"), Arel.sql("SUM(announces_count)"))
               .to_h { |actor_id, likes, boosts| [ actor_id, [ likes.to_i, boosts.to_i ] ] }
        end

        # Returns the kept notes of +release+ with their actors, as a relation.
        def kept_for_release(release) = scope.kept.where(release_id: release.id).includes(:ap_actor)

        # Returns the kept notes with their release and software, narrowed by
        # the given +filters+ (a Hash, string or symbol keys):
        #
        # [actor_id]  only notes of this actor, when present
        # [delivered] only notes with this +delivered+ value, when the key is given
        def listing(filters = {})
          filters = filters.to_h.symbolize_keys
          relation = scope.kept.includes(release: :software)
          relation = relation.where(ap_actor_id: filters[:actor_id]) if filters[:actor_id].present?
          relation = relation.where(delivered: filters[:delivered]) if filters.key?(:delivered)
          relation
        end
      end
    end
  end
end
