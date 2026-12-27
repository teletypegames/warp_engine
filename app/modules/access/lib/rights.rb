module WarpEngine
  class Access
    # What one person may do: the question the admin, the Admin API and the MCP
    # endpoint all ask.
    #
    #   rights = WarpEngine::Access::Rights.of(admin_user)
    #   rights.allows?(:update, :softwares, software: software)
    #
    # Each role decides on its own and one that allows is enough, so a further
    # role never takes anything away. While access control is off everything is allowed.
    class Rights
      # Returns the rights of +subject+ under the configured access control;
      # +nil+ is a caller without a person, who has no role.
      def self.of(subject, control: WarpEngine.config.access_control)
        new(control: control, subject: subject, roles: control.enabled? ? control.roles_of(subject) : [])
      end

      # Returns the WarpEngine::Access::Role list the rights come from.
      attr_reader :roles

      # Creates the rights +roles+ give +subject+ under +control+.
      def initialize(control:, subject:, roles:)
        @control = control
        @roles = roles
        @abilities = roles.map { |role| Ability.new(role, subject) }
      end

      # Returns whether access control is on, so the rights come from roles.
      def controlled? = @control.enabled?

      # Returns what is allowed, resource name to a Hash of action to +:all+ or
      # +:own+ (only the software the person owns); what is not allowed is left out.
      def to_h
        held = {} #: Hash[Symbol, Hash[Symbol, Symbol]]
        @control.permissions.each_value do |permission|
          actions = {} #: Hash[Symbol, Symbol]
          permission.actions.each do |action|
            if allows?(action, permission.name) then actions[action] = :all
            elsif allows_some?(action, permission.name) then actions[action] = :own
            end
          end
          held[permission.name] = actions if actions.any?
        end
        held
      end

      # Returns whether +action+ is allowed on +resource+; +software+ is the one
      # the record belongs to, if any. An action or resource the catalogue does
      # not have is refused.
      def allows?(action, resource, software: nil)
        return true unless @control.enabled?
        return false unless @control.permissions[resource]&.action?(action)

        @abilities.any? { |ability| ability.allows?(action, resource, software: software) }
      end

      # Returns the scopes among +scopes+ the person may not put into a token,
      # because it works whoever holds it: +update+ and +upload+ publish any
      # software, +sync+ is the token of a sync peer. The Admin API scopes are
      # not among them, a call has only the rights of the token's owner.
      def refused_scopes(scopes)
        scopes.map(&:to_s).select do |scope|
          case scope
          when ApplicationToken::UPDATE_SCOPE, ApplicationToken::UPLOAD_SCOPE then !allows?(:update, :softwares)
          when ApplicationToken::SYNC_SCOPE then !allows?(:issue_token, :sync_peers)
          end
        end
      end

      # Returns whether +action+ is allowed on +resource+ at least for the
      # software the person owns: what a menu or a list of tools goes by.
      def allows_some?(action, resource)
        return true if allows?(action, resource)

        permission = @control.permissions[resource]
        return false if permission.nil? || !permission.owned

        roles.any? do |role|
          rule = role.rules.reverse.find { |line| line.resources.intersect?([ resource, :all ]) && line.actions.intersect?([ action, :manage ]) }
          rule&.allow
        end
      end
    end
  end
end
