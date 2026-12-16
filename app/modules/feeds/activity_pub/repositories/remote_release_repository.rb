module WarpEngine
  module Feeds
    class ActivityPub
      # Reads and writes the releases of the followed engines
      # (WarpEngine::Feeds::ActivityPub::RemoteRelease, the +feed+ posts of the
      # catalog's actor in HailingFrequencies' +hf_inbounds+).
      class RemoteReleaseRepository < ApplicationRepository
        # Returns the model the repository works on, WarpEngine::Feeds::ActivityPub::RemoteRelease.
        def self.model = RemoteRelease

        # A repository over +scope+, by default the +feed+ posts of the catalog's actor.
        def initialize(scope = nil)
          super(scope || RemoteRelease.where(kind: "feed", actor_id: Actor.instances.select(:id)))
        end

        # Returns the kept releases of the post +object_uri+.
        def kept_by_object_uri(object_uri) = scope.kept.where(object_uri: object_uri)

        # Returns the release of the post +object_uri+ received by +instance+,
        # or a new, unsaved one.
        def find_or_initialize_for(instance, object_uri) = scope.find_or_initialize_by(actor_id: instance.id, object_uri: object_uri)

        # Returns the release of the post +object_uri+, or +nil+.
        def find_by_object_uri(object_uri) = scope.find_by(object_uri: object_uri)

        # Returns the listed releases: kept, not hidden, of the engines in
        # +follows+ (accepted RemoteFollow records), newest first, at most +limit+.
        def listed(follows, limit:)
          engines = follows.map(&:engine_url).compact
          return [] if engines.empty?

          conditions = engines.map { |url| scope.arel_table[:author_uri].matches("#{RemoteRelease.sanitize_sql_like(url)}/%") }.reduce(:or)
          scope.kept.where(hidden_at: nil).where(conditions).newest_first.limit(limit).to_a
        end

        # Returns the kept release with the id +id+. Raises ActiveRecord::RecordNotFound.
        def find_kept!(id) = scope.kept.find(id)

        # Returns the kept releases, narrowed by +filters+: +follow_id+ (the
        # releases of that follow's engine), +hidden+ and +software+ (a name).
        def listing(filters = {})
          filters = filters.to_h.symbolize_keys
          relation = scope.kept
          if filters[:follow_id].present?
            follow = RemoteFollow.of_engine.find_by(id: filters[:follow_id])
            relation = follow ? relation.of_engine(follow.engine_url) : relation.none
          end
          if filters.key?(:hidden)
            relation = ActiveModel::Type::Boolean.new.cast(filters[:hidden]) ? relation.where.not(hidden_at: nil) : relation.where(hidden_at: nil)
          end
          relation = relation.where(key: filters[:software]) if filters[:software].present?
          relation
        end
      end
    end
  end
end
