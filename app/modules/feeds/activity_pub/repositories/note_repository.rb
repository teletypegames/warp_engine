module WarpEngine
  module Feeds
    class ActivityPub
      # Reads and writes the posts of the releases
      # (WarpEngine::Feeds::ActivityPub::Note, the engine's rows of
      # HailingFrequencies' +hf_items+).
      class NoteRepository < ApplicationRepository
        # Returns the model the repository works on, WarpEngine::Feeds::ActivityPub::Note.
        def self.model = Note

        # A repository over +scope+, by default the posts of the releases.
        def initialize(scope = nil)
          super(scope || Note.of_releases.where(actor_id: Actor.of_engine.select(:id)))
        end

        # Writes the post of +release+ by +actor+ with +attributes+
        # (+published_at+, +delivered+). Returns it. Raises
        # ActiveRecord::RecordInvalid or ActiveRecord::RecordNotUnique.
        def create_for!(actor, release, **attributes)
          scope.create!(actor: actor, key: Note.key_of(release.id), object_type: "Note", visibility: "public", **attributes)
        end

        # Returns the post of +release+ by +actor+ (deleted too), or +nil+.
        def find_for(actor, release) = scope.find_by(actor_id: actor.id, key: Note.key_of(release.id))

        # Whether +actor+ has a post of +release+ (deleted too).
        def posted?(actor, release) = scope.exists?(actor_id: actor.id, key: Note.key_of(release.id))

        # Returns the kept post at the address +uri+, or +nil+.
        def find_kept_by_uri(uri) = scope.kept.find_by(uri: uri.to_s.sub(/[#?].*\z/, "").delete_suffix("/activity"))

        # Returns the post at the address +uri+ (+deleted+ ones too), with its
        # release, or +nil+.
        def find_by_uri(uri, deleted: false)
          note = (deleted ? scope : scope.kept).find_by(uri: uri.to_s)
          note && Note.preload_releases([ note ]).first
        end

        # Returns the kept posts of +actor+.
        def kept_of(actor) = scope.kept.where(actor_id: actor.id)

        # Returns the kept posts of the enabled actors.
        def of_enabled_actors = scope.kept.where(actor_id: Actor.enabled.select(:id))

        # Returns page +page+ (from 1) of +relation+ (posts), newest first,
        # +size+ of them and one more to tell whether there is a next page,
        # with their releases.
        def page(relation, page:, size:)
          Note.preload_releases(relation.includes(:actor).newest_first.offset((page - 1) * size).limit(size + 1).to_a)
        end

        # Returns the newest kept post of +actor+ in an Array (empty when it has none).
        def newest_of(actor) = Note.preload_releases(kept_of(actor).newest_first.limit(1).to_a)

        # Returns the likes and boosts of the kept posts per actor, as a Hash
        # of actor id to <tt>[likes, boosts]</tt>.
        def reaction_totals_by_actor
          scope.kept.group(:actor_id).pluck(:actor_id, Arel.sql("SUM(likes_count)"), Arel.sql("SUM(announces_count)"))
               .to_h { |actor_id, likes, boosts| [ actor_id, [ likes.to_i, boosts.to_i ] ] }
        end

        # Returns the kept posts of +release+, with their actors.
        def kept_for_release(release) = scope.kept.where(key: Note.key_of(release.id)).includes(:actor)

        # Returns the kept posts, narrowed by +filters+: +actor_id+ and
        # +delivered+.
        def listing(filters = {})
          filters = filters.to_h.symbolize_keys
          relation = scope.kept
          relation = relation.where(actor_id: filters[:actor_id]) if filters[:actor_id].present?
          relation = relation.where(delivered: filters[:delivered]) if filters.key?(:delivered)
          relation
        end
      end
    end
  end
end
