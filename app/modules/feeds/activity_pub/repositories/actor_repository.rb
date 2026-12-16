module WarpEngine
  module Feeds
    class ActivityPub
      # Reads and writes the fediverse actors of the catalog
      # (WarpEngine::Feeds::ActivityPub::Actor, the engine's rows of
      # HailingFrequencies' +hf_actors+): the catalog's own actor and one per
      # software.
      class ActorRepository < ApplicationRepository
        # Returns the model the repository works on, WarpEngine::Feeds::ActivityPub::Actor.
        def self.model = Actor

        # A repository over +scope+, by default the engine's actors.
        def initialize(scope = nil)
          super(scope || Actor.of_engine)
        end

        # Returns the kept catalog actor (kind +instance+), or +nil+.
        def find_instance = scope.kept.instances.first

        # Returns the kept catalog actor. Raises ActiveRecord::RecordNotFound.
        def find_instance! = scope.kept.instances.first!

        # Creates the catalog actor under +handle+. Returns it. Raises
        # ActiveRecord::RecordInvalid.
        def create_instance!(handle) = Actor.new_instance(handle).tap(&:save!)

        # Returns the kept actor of the software +software_id+, or +nil+.
        def find_for_software(software_id) = scope.kept.find_by(owner_ref: Actor.owner_of(software_id))

        # Returns the kept, enabled actor of the software +software_id+, or +nil+.
        def find_enabled_for_software(software_id) = scope.enabled.find_by(owner_ref: Actor.owner_of(software_id))

        # Returns the soft-deleted actor of the software +software_id+ brought
        # back in memory (not saved), or a new one under +handle+.
        def revive_for_software(software_id, handle)
          scope.discarded.find_by(owner_ref: Actor.owner_of(software_id))&.tap { |actor| actor.deleted_at = nil } ||
            Actor.for_software_id(software_id, handle)
        end

        # Whether +handle+ is taken on the actors' domain by an actor that is not
        # the one of the software +except_software_id+ (any actor of the
        # domain: the host's own fediverse actors too).
        def handle_taken?(handle, except_software_id:)
          others = HailingFrequencies::Actor.where(domain: ActivityPub.domain, handle: handle)
          others.where(owner_ref: nil).or(others.where.not(owner_ref: Actor.owner_of(except_software_id))).exists?
        end

        # Returns the kept actor with the id +id+, or +nil+.
        def find_kept(id) = scope.kept.find_by(id: id)

        # Returns the kept actor with the id +id+. Raises ActiveRecord::RecordNotFound.
        def find_kept!(id) = scope.kept.find(id)

        # Returns the kept actor at the address +uri+ (a key's address or
        # one with a fragment too), or +nil+.
        def find_kept_by_uri(uri) = scope.kept.find_by(uri: uri.to_s.sub(/[#?].*\z/, ""))

        # Returns the enabled actor at the address +uri+, or +nil+.
        def find_enabled_by_uri(uri) = scope.enabled.find_by(uri: uri.to_s)

        # Returns the enabled actor with the handle +handle+, or +nil+.
        def find_enabled_by_handle(handle) = scope.enabled.find_by(handle: handle)

        # Returns the enabled software actors.
        def enabled_software_actors = scope.enabled.for_software.to_a

        # Returns how many actors are enabled.
        def enabled_count = scope.enabled.count

        # Returns the kept actors, narrowed by +filters+: +kind+
        # (+software+ or +instance+) and +enabled+.
        def listing(filters = {})
          filters = filters.to_h.symbolize_keys
          relation = scope.kept
          relation = filters[:kind].to_s == "instance" ? relation.instances : relation.for_software if filters[:kind].present?
          relation = relation.where(enabled: filters[:enabled]) if filters.key?(:enabled)
          relation
        end
      end
    end
  end
end
