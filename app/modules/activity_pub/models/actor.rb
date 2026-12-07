module WarpEngine
  module ActivityPub
    # An ActivityPub actor of this server (table +ap_actors+): a software's
    # (+kind+ +software+, posting as a +Service+) or the catalog's own (+kind+
    # +instance+, an +Application+ that boosts every post and follows other
    # engines). It has a unique +handle+ (WarpEngine::ActivityPub::Handle), an
    # +enabled+ switch, an RSA key pair (the private key sealed with
    # WarpEngine::Sync::SecretBox), its +followers+ and +notes+. Soft-deletable.
    class Actor < ApplicationRecord
      self.table_name = "ap_actors"

      include SoftDeletable

      # The kinds of actor.
      KINDS = %w[software instance].freeze

      # The size of the RSA keys.
      KEY_BITS = 2048

      belongs_to :software, optional: true, class_name: "WarpEngine::Catalog::Software"
      has_many :followers, class_name: "WarpEngine::ActivityPub::Follower", dependent: :delete_all, inverse_of: :ap_actor, foreign_key: :ap_actor_id
      has_many :notes, -> { kept }, class_name: "WarpEngine::ActivityPub::Note", inverse_of: :ap_actor, foreign_key: :ap_actor_id

      validates :kind, inclusion: { in: WarpEngine::ActivityPub::Actor::KINDS }
      validates :handle, presence: true, uniqueness: true, length: { maximum: WarpEngine::ActivityPub::Handle::MAX_LENGTH }
      validates :software, presence: true, if: -> { kind == "software" }
      validate :handle_is_valid

      before_validation { self.handle = handle.to_s.downcase.presence }
      before_create :generate_keys

      scope :enabled, -> { kept.where(enabled: true) }
      scope :for_software, -> { where(kind: "software") }

      # Returns the PEM of the private key, or +nil+ when it does not open.
      def private_key_pem = WarpEngine::Sync::SecretBox.decrypt(private_key)

      # Whether this is the catalog's own actor.
      def instance? = kind == "instance"

      # Allows the plain columns in Ransack searches, without the keys.
      def self.ransackable_attributes(auth_object = nil) = %w[id kind software_id handle enabled created_at updated_at]

      private

      def generate_keys
        return if public_key.present? && private_key.present?

        key = OpenSSL::PKey::RSA.generate(WarpEngine::ActivityPub::Actor::KEY_BITS)
        self.public_key = key.public_key.to_pem
        self.private_key = WarpEngine::Sync::SecretBox.encrypt(key.to_pem)
      end

      def handle_is_valid
        return if handle.blank?

        errors.add(:handle, "is not a valid handle (lowercase letters, digits, _ . -)") unless WarpEngine::ActivityPub::Handle.valid?(handle)
        errors.add(:handle, "is reserved") if kind == "software" && WarpEngine::ActivityPub::Handle.reserved?(handle)
      end

      ActiveSupport.run_load_hooks(:warp_engine_ap_actor, self)
    end
  end
end
