module WarpEngine
  module Feeds
    class ActivityPub
      # Reads and writes the fediverse actors (WarpEngine::Feeds::ActivityPub::Actor):
      # the catalog's own actor and one per software.
      class ActorRepository < ApplicationRepository
        # Returns the model the repository works on, WarpEngine::Feeds::ActivityPub::Actor.
        def self.model = Actor

        # Returns the kept catalog actor (kind +instance+), or +nil+.
        def find_instance = scope.kept.find_by(kind: "instance")

        # Returns the kept catalog actor (kind +instance+). Raises
        # ActiveRecord::RecordNotFound.
        def find_instance! = scope.kept.find_by!(kind: "instance")

        # Returns the kept actor of the WarpEngine::Catalog::Software with the id
        # +software_id+, or +nil+.
        def find_for_software(software_id) = scope.kept.find_by(software_id: software_id)

        # Returns the enabled actor of the WarpEngine::Catalog::Software with the
        # id +software_id+, or +nil+.
        def find_enabled_for_software(software_id) = scope.enabled.find_by(software_id: software_id)

        # Returns the soft-deleted actor of the software +software_id+, restored
        # in memory and not yet saved, or a new one (WarpEngine::SoftDeletable.revive).
        def revive_for_software(software_id) = self.class.model.revive(software_id: software_id)

        # Returns +true+ when an actor (deleted ones included) other than the one
        # of the software +except_software_id+ holds +handle+.
        def handle_taken?(handle, except_software_id:)
          scope.where(handle: handle).where.not(software_id: except_software_id).exists?
        end

        # Returns the kept actor with the id +id+, or +nil+.
        def find_kept(id) = scope.kept.find_by(id: id)

        # Returns the kept actor with the id +id+. Raises
        # ActiveRecord::RecordNotFound.
        def find_kept!(id) = scope.kept.find(id)

        # Returns the enabled actor with the id +id+, its software and the
        # software's images loaded, or +nil+.
        def find_enabled(id) = scope.enabled.includes(software: :software_images).find_by(id: id)

        # Returns the enabled actor with the handle +handle+, or +nil+.
        def find_enabled_by_handle(handle) = scope.enabled.find_by(handle: handle)

        # Returns how many kept, enabled actors there are.
        def enabled_count = scope.kept.enabled.count

        # Returns the kept actors with their software, narrowed by the given
        # +filters+ (a Hash, string or symbol keys):
        #
        # [kind]    only actors of this kind, when present
        # [enabled] only actors with this +enabled+ value, when the key is given
        def listing(filters = {})
          filters = filters.to_h.symbolize_keys
          relation = scope.kept.includes(:software)
          relation = relation.where(kind: filters[:kind]) if filters[:kind].present?
          relation = relation.where(enabled: filters[:enabled]) if filters.key?(:enabled)
          relation
        end
      end
    end
  end
end
