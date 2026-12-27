module WarpEngine
  class Access
    # Gives roles to people and takes them back.
    class RoleService
      # Raised when the last person who may do everything would lose that role.
      class LastFullRole < Error; end

      # Raised for a role the +access_control+ block does not have.
      class UnknownRole < Error; end

      # [control] the WarpEngine::Access::Control, the configured one by default
      def initialize(control: WarpEngine.config.access_control)
        @control = control
      end

      # Gives +role+ to +subject+; nothing changes when it has it. +by+ is who
      # gives it. Returns the WarpEngine::Access::RoleAssignment. Raises UnknownRole.
      def grant(subject:, role:, by: nil)
        raise UnknownRole, "no such role: #{role}" unless @control.roles.key?(role.to_sym)

        RoleAssignmentRepository.find_for(subject, role) ||
          RoleAssignmentRepository.create!(subject: subject, role: role.to_s, granted_by: by)
      end

      # Takes +role+ back from +subject+. Returns whether it had it. Raises
      # LastFullRole like #remove.
      def revoke(subject:, role:)
        assignment = RoleAssignmentRepository.find_for(subject, role)
        return false if assignment.nil?

        remove(assignment)
        true
      end

      # Deletes +assignment+. Raises LastFullRole when nobody else would be left
      # with a role that may do everything (WarpEngine::Access::Role#full?).
      def remove(assignment)
        RoleAssignmentRepository.transaction do
          full = @control.roles.values.select(&:full?).map(&:key)
          others = RoleAssignmentRepository.locked_with_roles(full).reject { |other| other.id == assignment.id }
          if full.include?(assignment.role.to_sym) && !assignment.subject.nil? && others.none?(&:subject)
            raise LastFullRole, "#{assignment.role} cannot be taken from the last one who has it"
          end

          assignment.destroy!
        end
      end
    end
  end
end
