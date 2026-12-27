module WarpEngine
  class Access
    # The table of roles and permissions, for <tt>rake warp_engine:access:matrix</tt>.
    class MatrixService
      # [control] the WarpEngine::Access::Control, the configured one by default
      def initialize(control: WarpEngine.config.access_control)
        @control = control
      end

      # Returns the actions +role+ has on +permission+ as text: the action
      # names, a <tt>*</tt> after one that holds only for the person's own
      # software, <tt>all</tt> when it has every action and <tt>-</tt> for none.
      def cell(role, permission)
        rights = Rights.new(control: @control, subject: nil, roles: [ role ])
        full, partial = permission.actions.partition { |action| rights.allows?(action, permission.name) }
        return "all" if partial.empty?

        own = partial.select { |action| rights.allows_some?(action, permission.name) }
        (full.map(&:to_s) + own.map { |action| "#{action}*" }).join(" ").presence || "-"
      end

      # Returns the table as lines: a line per resource, a line per role under it.
      def lines
        @control.permissions.values.sort_by { |permission| [ permission.group, permission.name ] }.flat_map do |permission|
          [ "#{permission.group}/#{permission.name}" ] + @control.roles.values.map do |role|
            "  #{role.key.to_s.ljust(12)} #{cell(role, permission)}"
          end
        end
      end
    end
  end
end
