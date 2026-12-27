module WarpEngine
  class Access
    # A named set of rules, declared with +role+ in the +access_control+ block.
    #
    # [key]   the role's key, e.g. +:editor+
    # [label] its name for people
    # [rules] its WarpEngine::Access::Role::Rule list, in order; a later rule wins
    class Role < ::Data.define(:key, :label, :rules)
      # One +can+ or +cannot+ line.
      #
      # [allow]     +true+ for +can+
      # [actions]   the actions it is about; +:manage+ is every action
      # [resources] the resource names; +:all+ is every resource
      # [own]       whether it holds only for the software the person owns, and what belongs to it
      class Rule < ::Data.define(:allow, :actions, :resources, :own); end

      # Returns whether the role may do everything: it manages +:all+ and takes nothing back.
      def full?
        rules.all?(&:allow) && rules.any? { |rule| rule.actions.include?(:manage) && rule.resources.include?(:all) }
      end
    end
  end
end
