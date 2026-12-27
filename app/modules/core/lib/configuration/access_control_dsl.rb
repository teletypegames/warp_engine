module WarpEngine
  class Configuration
    # The <tt>access_control do ... end</tt> block of
    # WarpEngine::Configuration::DSL: the host's own resources and the roles.
    # It builds a new WarpEngine::Access::Control, so a block that runs again
    # on a reload starts over.
    #
    #   access_control do
    #     resource :events, model: "Event", group: :site
    #
    #     role :admin do
    #       can :manage, :all
    #     end
    #
    #     role :author do
    #       can :read, :all
    #       can %i[update destroy], :softwares, own: true
    #     end
    #
    #     default_role :author
    #   end
    class AccessControlDSL
      # Evaluates +block+ and returns the WarpEngine::Access::Control it
      # describes. The roles are read after the resources, whatever their order.
      # Raises WarpEngine::ConfigurationError when something does not fit or
      # there is no role.
      def self.build(&block)
        dsl = new
        dsl.instance_eval(&block)
        dsl.control
      end

      # Creates a DSL with nothing declared.
      def initialize
        @control = Access::Control.new
        @roles = [] #: Array[[Symbol, String, ^(RoleDSL) [self: RoleDSL] -> void]]
      end

      # Declares a resource of the host.
      #
      # [group]   the group it is in, one of the engine's or a new one
      # [model]   the class name of its records, by which the admin finds it
      # [page]    the name of its ActiveAdmin page (+register_page+), when it has one
      # [actions] its actions besides +read+, +create+, +update+ and +destroy+
      def resource(name, group:, model: nil, page: nil, actions: [])
        @control.add_permission(Access::Permission.build(name, group: group, model: model, page: page, actions: actions))
      end

      # Declares the role +key+; +block+ holds its +can+ and +cannot+ lines
      # (WarpEngine::Configuration::AccessControlDSL::RoleDSL).
      def role(key, label: key.to_s.humanize, &block)
        @roles << [ key.to_sym, label, block ]
      end

      # Names the role of a person who was given none.
      def default_role(key) = @default_role = key.to_sym

      # Sets the callable (or the block) that takes a person and returns the
      # keys of their roles, for a host that keeps them itself.
      def roles_from(callable = nil, &block)
        source = callable || block #: Access::_RoleSource?
        @control.role_source = source
      end

      # Returns the WarpEngine::Access::Control declared so far.
      def control
        raise ConfigurationError, "access_control declares no role" if @roles.empty?

        @roles.each do |key, label, block|
          rules = RoleDSL.new(@control)
          rules.instance_eval(&block)
          @control.add_role(Access::Role.new(key: key, label: label, rules: rules.rules.freeze))
        end
        @control.default_role = @default_role
        @control
      end

      # The block of one +role+.
      class RoleDSL
        # The WarpEngine::Access::Role::Rule list collected so far.
        attr_reader :rules

        # Creates a DSL for a role under the WarpEngine::Access::Control +control+.
        def initialize(control)
          @control = control
          @rules = [] #: Array[Access::Role::Rule]
        end

        # Allows +actions+ (one or a list; +:manage+ is all of them) on
        # +resources+ (one, a list or +:all+). With +own+ only on the software
        # the person owns and what belongs to it.
        def can(actions, resources, own: false) = add(true, actions, resources, own)

        # Takes +actions+ on +resources+ back from the lines above.
        def cannot(actions, resources) = add(false, actions, resources, false)

        # Returns the names of the resources in the group +name+.
        def group(name) = @control.group(name)

        private

        def add(allow, actions, resources, own)
          @rules << Access::Role::Rule.new(allow: allow, actions: [ actions ].flatten,
                                           resources: [ resources ].flatten, own: own)
        end
      end
    end
  end
end
