module WarpEngine
  class Access
    # The access control of the host: which resources there are and which roles
    # may do what on them. Set with the +access_control+ block of
    # WarpEngine.configure (WarpEngine::Configuration::AccessControlDSL).
    #
    # Without the block it is off (#enabled?), and everyone who gets into the
    # admin or the Admin API may do everything the token's scopes allow.
    class Control
      # The permission catalogue: resource name to WarpEngine::Access::Permission.
      attr_reader :permissions

      # The roles: key to WarpEngine::Access::Role, in the order declared.
      attr_reader :roles

      # The key of the role of a person who has none, or +nil+.
      attr_reader :default_role

      # The host's callable that returns the role keys of a person, or +nil+
      # when they are in the +role_assignments+ table.
      attr_accessor :role_source

      # Creates an access control with the engine's resources and no roles.
      def initialize
        @permissions = Permissions.all
        @roles = {} #: Hash[Symbol, Role]
      end

      # Returns whether there are roles to go by.
      def enabled? = roles.any?

      # Returns whether the roles of people are in the +role_assignments+ table.
      def assignments? = enabled? && (role_source ? false : true)

      # Adds +permission+ to the catalogue. Raises
      # WarpEngine::ConfigurationError when the engine has a resource of that name.
      def add_permission(permission)
        raise ConfigurationError, "access_control: the resource #{permission.name} is already there" if permissions.key?(permission.name)

        permissions[permission.name] = permission
      end

      # Adds +role+. Raises WarpEngine::ConfigurationError for a second role of
      # its key and for a rule about something the catalogue does not have.
      def add_role(role)
        raise ConfigurationError, "access_control: the role #{role.key} is declared twice" if roles.key?(role.key)

        role.rules.each { |rule| check!(role, rule) }
        roles[role.key] = role
      end

      # Sets #default_role. Raises WarpEngine::ConfigurationError for an unknown role.
      def default_role=(key)
        raise ConfigurationError, "access_control: default_role names no role: #{key.inspect}" unless key.nil? || roles.key?(key)

        @default_role = key
      end

      # Returns the names of the resources in +group+. Raises
      # WarpEngine::ConfigurationError for a group without any.
      def group(group)
        names = permissions.values.select { |permission| permission.group == group.to_sym }.map(&:name)
        raise ConfigurationError, "access_control: no resource is in the group #{group}" if names.empty?

        names
      end

      # Returns the roles of +subject+: the declared ones among those it was
      # given, or the default role when it has none. Empty for +nil+.
      def roles_of(subject)
        return [] if subject.nil?

        source = role_source
        keys = source ? source.call(subject) : RoleAssignmentRepository.roles_of(subject)
        given = Array(keys).map(&:to_sym)
        found = roles.values.select { |role| given.include?(role.key) }
        found.empty? ? [ roles[default_role] ].compact : found
      end

      private

      def check!(role, rule)
        rule.resources.each { |name| check_resource!(role, rule, name) }
        return unless rule.own

        fail_rule!(role, "own: true goes with can, not with cannot") unless rule.allow
        fail_rule!(role, "own: true does not narrow read") if rule.actions.include?(:read)
      end

      def check_resource!(role, rule, name)
        if name == :all
          unknown = rule.actions - [ :manage ] - permissions.values.flat_map(&:actions)
          fail_rule!(role, "no resource has the action #{unknown.join(', ')}") if unknown.any?
          fail_rule!(role, "own: true needs named resources, not :all") if rule.own
          return
        end

        permission = permissions[name] || fail_rule!(role, "unknown resource #{name}")
        unknown = rule.actions.reject { |action| permission.action?(action) }
        fail_rule!(role, "#{name} has no action #{unknown.join(', ')}") if unknown.any?
        fail_rule!(role, "own: true does not go with #{name}, it belongs to no software") if rule.own && !permission.owned
      end

      def fail_rule!(role, message)
        raise ConfigurationError, "access_control: role #{role.key}: #{message}"
      end
    end
  end
end
