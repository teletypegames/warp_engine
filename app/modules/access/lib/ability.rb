require "cancan"

module WarpEngine
  class Access
    # The CanCanCan ability of one role held by one person. Its subjects are
    # resource names, not records; what a record belongs to travels beside
    # them. Ask WarpEngine::Access::Rights, which knows every role of a person.
    class Ability
      include CanCan::Ability

      # Returns the WarpEngine::Access::Role and the person it is for.
      attr_reader :role, :subject

      # Defines the rules of +role+ for +subject+.
      def initialize(role, subject)
        @role = role
        @subject = subject
        role.rules.each { |rule| define(rule) }
      end

      # Returns whether the role allows +action+ on +resource+. +software+ is
      # the one the record belongs to; without it no <tt>own: true</tt> rule holds.
      def allows?(action, resource, software: nil)
        can?(action, resource, nil, software)
      end

      private

      def define(rule)
        if !rule.allow
          cannot(rule.actions, rule.resources)
        elsif rule.own
          can(rule.actions, rule.resources) { |_resource, software| own?(software) }
        else
          can(rule.actions, rule.resources)
        end
      end

      def own?(software)
        person = subject
        return false if software.nil? || person.nil? || person.id.nil?

        software.owner_id == person.id && software.owner_type == person.class.polymorphic_name
      end
    end
  end
end
