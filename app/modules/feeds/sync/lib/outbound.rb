module WarpEngine
  module Feeds
    class Sync
      # The <tt>outbound</tt> settings: whether this engine pushes its releases
      # to the sync peers, and which. Besides the lists of WarpEngine::Feeds::Sync::Direction:
      #
      # [software_switch] one of SOFTWARE_SWITCHES (default +false+)
      # [allowed_kinds]   asset kinds whose files go (required kinds always do)
      # [denied_kinds]    asset kinds whose files stay (required kinds still go)
      # [timeout]         seconds one request to a peer may take (default 120)
      class Outbound < Direction
        # The values of #software_switch: no switch, every software unless
        # switched off, no software unless switched on.
        SOFTWARE_SWITCHES = [ false, :opt_out, :opt_in ].freeze

        # The kind lists, which choose a release's files rather than the release.
        KIND_LISTS = %i[allowed_kinds denied_kinds].freeze

        # The per-software switch, the kind lists and the request timeout (see above).
        attr_accessor :software_switch, :timeout, *KIND_LISTS

        # Sets the defaults.
        def initialize
          super
          @software_switch = false
          @timeout = 120
        end

        # Returns the list settings: Direction::LISTS and KIND_LISTS.
        def self.lists = LISTS + KIND_LISTS

        # Whether the software admin shows the per-software switch.
        def software_switch? = software_switch.present?

        # Returns a copy that holds nothing back: no switch, no lists, every
        # kind, only the +channels+ (default every channel).
        def permissive(channels: Catalog::ReleaseChannel::ALL)
          cleared = (self.class.lists - [ :allowed_channels ]).to_h do |list|
            empty = [] #: Array[String]
            [ list, empty ] #: [Symbol, Array[String]]
          end
          given = Array(channels) #: Array[_ToS]
          with(software_switch: false, **cleared, allowed_channels: given.map(&:to_s))
        end

        # Checks the settings (see Direction#validate!) and the switch and kind
        # lists. Raises ArgumentError for an unknown value. Returns the warnings:
        # the kinds a list leaves out although a platform requires them, which
        # still go.
        def validate!
          raise ArgumentError, "sync outbound software_switch must be one of #{SOFTWARE_SWITCHES.inspect}" unless SOFTWARE_SWITCHES.include?(software_switch)

          super
          check_keys(KIND_LISTS, AssetKinds.names + AssetKinds::ALIASES.keys, "asset kind")
          required_kind_warnings
        end

        private

        def required_kind_warnings
          return [] if allowed_kinds.blank? && denied_kinds.blank?

          Platform.all.flat_map do |platform|
            platform.required_kinds.reject { |kind| Filter.kind_allowed?(kind, self) }.map do |kind|
              "sync: the #{platform.name} platform requires #{kind}, so it goes although the kind lists leave it out"
            end
          end
        end
      end
    end
  end
end
