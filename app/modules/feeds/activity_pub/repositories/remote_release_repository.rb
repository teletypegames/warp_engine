module WarpEngine
  module Feeds
    class ActivityPub
      # Reads and writes the releases the followed engines posted
      # (WarpEngine::Feeds::ActivityPub::RemoteRelease).
      class RemoteReleaseRepository < ApplicationRepository
        # Returns the model the repository works on, WarpEngine::Feeds::ActivityPub::RemoteRelease.
        def self.model = RemoteRelease

        # Returns the kept releases of the post +object_uri+, as a relation.
        def kept_by_object_uri(object_uri) = scope.kept.where(object_uri: object_uri)

        # Returns the release (deleted or not) of the post +object_uri+, or a
        # new, unsaved one with it set.
        def find_or_initialize_by_object_uri(object_uri) = scope.find_or_initialize_by(object_uri: object_uri)

        # Returns the listed releases (kept, not hidden, of accepted follows)
        # with their follows, newest first, at most +limit+, as a relation.
        def listed(limit:) = scope.listed.includes(:ap_remote_follow).newest_first.limit(limit)

        # Returns the kept release with the id +id+. Raises
        # ActiveRecord::RecordNotFound.
        def find_kept!(id) = scope.kept.find(id)

        # Returns the kept releases, narrowed by the given +filters+ (a Hash,
        # string or symbol keys):
        #
        # [follow_id] only releases of this follow, when present
        # [hidden]    only releases with this +hidden+ value, when the key is given
        # [software]  only releases of this software name, when present
        def listing(filters = {})
          filters = filters.to_h.symbolize_keys
          relation = scope.kept
          relation = relation.where(ap_remote_follow_id: filters[:follow_id]) if filters[:follow_id].present?
          relation = relation.where(hidden: filters[:hidden]) if filters.key?(:hidden)
          relation = relation.where(software_name: filters[:software]) if filters[:software].present?
          relation
        end
      end
    end
  end
end
