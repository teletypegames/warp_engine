module WarpEngine
  class Access
    # One resource of the permission catalogue (WarpEngine::Access::Permissions
    # and the host's own, declared in the +access_control+ block).
    #
    # [name]    the resource name, e.g. +:softwares+
    # [group]   the group it is listed in, e.g. +:catalog+
    # [actions] the actions a role can be given on it, BASE_ACTIONS and its own
    # [owned]   whether its records belong to a software, so a rule may say <tt>own: true</tt>
    # [model]   the class name of its records, by which the admin finds it, or +nil+
    # [page]    the name of its ActiveAdmin page, or +nil+
    class Permission < ::Data.define(:name, :group, :actions, :owned, :model, :page)
      # The actions every resource has.
      BASE_ACTIONS = %i[read create update destroy].freeze

      # Builds a permission; +actions+ are the ones besides BASE_ACTIONS.
      def self.build(name, group:, actions: [], owned: false, model: nil, page: nil)
        new(name: name.to_sym, group: group.to_sym, actions: (BASE_ACTIONS + Array(actions).map(&:to_sym)).uniq.freeze,
            owned: owned ? true : false, model: model&.to_s, page: page&.to_s)
      end

      # Returns whether +action+ (or +:manage+, all of them) exists on the resource.
      def action?(action) = action == :manage || actions.include?(action)
    end
  end
end
