module WarpEngine
  module Feeds
    class Sync
      # The settings of one sync direction, the shared part of
      # WarpEngine::Feeds::Sync::Outbound and WarpEngine::Feeds::Sync::Inbound: whether it is
      # on, and the lists that decide which releases pass (WarpEngine::Feeds::Sync::Filter).
      class Direction
        # The filter lists both directions have, each an Array of strings (empty:
        # no filter on that axis). The +softwares+ lists take software names with
        # <tt>*</tt> as a wildcard; the +tags+ lists named tag values as
        # <tt>tag:value</tt> (WarpEngine::Catalog::TagRule: within one tag any
        # of them, across tags all; +status+ and +category+ are tags too); the
        # others exact keys.
        LISTS = %i[allowed_softwares denied_softwares allowed_platforms denied_platforms allowed_tags denied_tags
                   allowed_channels].freeze

        # [enabled]            the direction is on (default +false+)
        # [allowed_softwares]  software names (<tt>*</tt> wildcards) that may pass
        # [denied_softwares]   software names (<tt>*</tt> wildcards) that never pass
        # [allowed_platforms]  platform names that may pass
        # [denied_platforms]   platform names that never pass
        # [allowed_tags]       named tag values (<tt>tag:value</tt>) a software must match: one value of each tag named
        # [denied_tags]        named tag values (<tt>tag:value</tt>) a software carrying one of never passes
        # [allowed_channels]   the release channels that pass (default <tt>%w[stable]</tt>)
        attr_accessor :enabled, *LISTS

        # Sets the defaults listed above.
        def initialize
          @enabled = false
          self.class.lists.each { |list| instance_variable_set(:"@#{list}", []) }
          @allowed_channels = [ Catalog::ReleaseChannel::STABLE ]
        end

        # Returns the list settings of the class: LISTS, plus a subclass's own.
        def self.lists = LISTS

        # Returns the name of the direction in messages (+outbound+, +inbound+).
        def self.label = name.demodulize.downcase

        # Whether the direction is on.
        def enabled? = enabled == true

        # Returns +false+: only WarpEngine::Feeds::Sync::Outbound has a per-software switch.
        def software_switch = false

        # Returns a copy with +overrides+ (setting name to value) applied.
        def with(**overrides)
          dup.tap do |copy|
            self.class.lists.each { |list| copy.public_send(:"#{list}=", Array(public_send(list)).dup) }
            overrides.each { |name, value| copy.public_send(:"#{name}=", value) }
          end
        end

        # Checks the lists. Raises ArgumentError for a platform or channel no
        # list may name, or a tag entry that is not <tt>tag:value</tt>.
        # Returns the warnings worth logging: tag entries the catalog does
        # not declare.
        def validate!
          check_keys(%i[allowed_platforms denied_platforms], Platform.names, "platform")
          check_keys(%i[allowed_channels], Catalog::ReleaseChannel::ALL, "channel")
          unknown = Catalog::TagRule.build(allow: Array(allowed_tags), deny: Array(denied_tags)).unknown
          unknown.any? ? [ "sync #{self.class.label}: tag entries not declared here: #{unknown.join(', ')}" ] : []
        end

        private

        def check_keys(lists, known, what)
          lists.each do |list|
            values = Array(public_send(list)) #: Array[_ToS]
            unknown = values.map(&:to_s) - known
            next if unknown.empty?

            raise ArgumentError, "sync #{self.class.label} #{list}: unknown #{what} #{unknown.join(', ')} (#{known.join(', ')})"
          end
        end
      end
    end
  end
end
