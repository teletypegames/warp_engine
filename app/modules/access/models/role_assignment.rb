module WarpEngine
  class Access
    # A role given to a person (table +role_assignments+): the polymorphic
    # +subject+, the key of a role of the +access_control+ block, and
    # +granted_by+, who gave it (+nil+ from a console or a migration). A person
    # may have several. WarpEngine::Access::RoleService gives and takes them.
    class RoleAssignment < ApplicationRecord
      self.table_name = "role_assignments"

      belongs_to :subject, polymorphic: true
      belongs_to :granted_by, polymorphic: true, optional: true

      validates :role, presence: true, uniqueness: { scope: %i[subject_type subject_id] }
      validate :role_declared, on: :create

      # Allows no association in Ransack searches.
      def self.ransackable_associations(auth_object = nil)
        []
      end

      private

      def role_declared
        return if role.blank? || WarpEngine.config.access_control.roles.key?(role.to_sym)

        errors.add(:role, "is not a role of the access_control block")
      end
    end
  end
end
