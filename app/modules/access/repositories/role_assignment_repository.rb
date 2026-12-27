module WarpEngine
  class Access
    # Reads and writes the WarpEngine::Access::RoleAssignment records.
    #
    #   RoleAssignmentRepository.roles_of(admin_user) # => ["editor"]
    class RoleAssignmentRepository < ApplicationRepository
      # Returns WarpEngine::Access::RoleAssignment.
      def self.model = RoleAssignment

      # Returns the keys of the roles +subject+ was given, declared or not.
      def roles_of(subject) = of(subject).order(:id).pluck(:role)

      # Returns the assignment of +role+ to +subject+, or +nil+.
      def find_for(subject, role) = of(subject).find_by(role: role.to_s)

      # Returns the assignments of the +roles+ as a list, their rows locked
      # until the end of the transaction.
      def locked_with_roles(roles) = scope.where(role: roles.map(&:to_s)).order(:id).lock.to_a

      private

      def of(subject) = scope.where(subject_type: subject.class.polymorphic_name, subject_id: subject.id)
    end
  end
end
