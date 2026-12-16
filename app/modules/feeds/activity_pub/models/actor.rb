module WarpEngine
  module Feeds
    class ActivityPub
      # An ActivityPub actor of the catalog, kept by HailingFrequencies (table
      # +hf_actors+): a software's (+kind+ +software+, posting as a +Service+)
      # or the catalog's own (+kind+ +instance+, an +Application+ that boosts
      # every post and follows other engines). Its +owner_ref+ says which
      # (<tt>warp_engine:software:ID</tt>, <tt>warp_engine:instance</tt>); its
      # address is its own (<tt>BASE/ap/actors/N</tt>, see
      # HailingFrequencies::Actor), so the engine serves its documents. It has a
      # unique +handle+ (WarpEngine::Feeds::ActivityPub::Handle), an +enabled+
      # switch, an RSA key pair, its +followers+ and +notes+. Soft-deletable.
      class Actor < HailingFrequencies::Actor
        include SoftDeletable
        include OwnAddress

        self.address_kind = "actors"

        # The kinds of actor.
        KINDS = %w[software instance].freeze

        # The prefix of the +owner_ref+ of the engine's actors.
        OWNER = "warp_engine:".freeze

        # The +owner_ref+ of the catalog's own actor.
        INSTANCE_OWNER = "#{OWNER}instance".freeze

        has_many :notes, -> { kept }, class_name: "WarpEngine::Feeds::ActivityPub::Note", foreign_key: :actor_id, inverse_of: :actor

        validate :handle_is_valid

        scope :of_engine, -> { where(arel_table[:owner_ref].matches("#{OWNER}%")) }
        scope :enabled, -> { of_engine.kept.where(enabled: true) }
        scope :for_software, -> { where(arel_table[:owner_ref].matches("#{OWNER}software:%")) }
        scope :instances, -> { where(owner_ref: INSTANCE_OWNER) }

        # Returns the +owner_ref+ of the actor of the software +software_id+.
        def self.owner_of(software_id) = "#{OWNER}software:#{software_id}"

        # Returns a new actor of the software +software_id+ under +handle+
        # (not saved).
        def self.for_software_id(software_id, handle) = new(owner_ref: owner_of(software_id), actor_type: "Service", handle: handle, domain: ActivityPub.domain)

        # Returns a new catalog actor under +handle+ (not saved).
        def self.new_instance(handle) = new(owner_ref: INSTANCE_OWNER, actor_type: "Application", handle: handle, domain: ActivityPub.domain)

        # Returns +software+ or +instance+.
        def kind = owner_ref == INSTANCE_OWNER ? "instance" : "software"

        # Whether this is the catalog's own actor.
        def instance? = kind == "instance"

        # Returns the id of its WarpEngine::Catalog::Software, or +nil+.
        def software_id = owner_ref.to_s[/\A#{OWNER}software:(\d+)\z/o, 1]&.to_i

        # Returns its WarpEngine::Catalog::Software (deleted ones too), or +nil+.
        def software
          return @software if defined?(@software) && @software&.id == software_id

          @software = software_id && Catalog::Software.includes(:software_images).find_by(id: software_id)
        end

        # Sets its WarpEngine::Catalog::Software (a preloaded one).
        attr_writer :software

        private

        def handle_is_valid
          return if handle.blank?

          errors.add(:handle, "is not a valid handle (lowercase letters, digits, _ . -)") unless Handle.valid?(handle)
          errors.add(:handle, "is reserved") if kind == "software" && Handle.reserved?(handle)
        end

        ActiveSupport.run_load_hooks(:warp_engine_ap_actor, self)
      end
    end
  end
end
