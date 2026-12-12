module WarpEngine
  module Catalog
    # The audiences of the catalog and the rule (WarpEngine::Catalog::TagRule)
    # each lets softwares through with:
    #
    # [public]  every public feed (RSS, ActivityPub, the directories,
    #           Assembly64) through WarpEngine::Catalog::PublicRule, unless the
    #           feed names its own +allowed_tags+/+denied_tags+
    # [clients] the default list of the store engines
    #           (WarpEngine::Clients::ConfigService) and the vocabulary's
    #           +defaultVisible+ of a status
    #
    # The rule in force is the admin's override (an
    # WarpEngine::Catalog::AudienceRule row) when there is one, otherwise the
    # host's code (WarpEngine::Configuration#audience), otherwise the engine's
    # default (DEFAULT_DENY).
    #
    #   Audiences.rule(:public).admits?(software)
    module Audiences
      # The key of the audience of the public feeds.
      PUBLIC = "public".freeze

      # The key of the audience of the store engines.
      CLIENTS = "clients".freeze

      # The audience keys.
      KEYS = [ PUBLIC, CLIENTS ].freeze

      # What the engine's default rule of every audience denies, while the
      # catalog has the +status+ tag with a +development+ value.
      DEFAULT_DENY = %w[status:development].freeze

      module_function

      # Returns the WarpEngine::Catalog::TagRule in force for the audience
      # +key+. Raises ArgumentError for a key not in KEYS.
      def rule(key)
        override(key)&.rule || code_rule(key)
      end

      # Returns the rule of the audience +key+ the host's code declares (or
      # the engine's default). Raises ArgumentError for a key not in KEYS.
      def code_rule(key)
        key = checked(key)
        WarpEngine.config.audiences.fetch(key) { default_rule }
      end

      # Returns the engine's default rule: DEFAULT_DENY, without the entries
      # whose tag or value the catalog does not declare (a host without a
      # +status+ tag lets everything through).
      def default_rule
        TagRule.build(deny: DEFAULT_DENY.select { |entry| Tags.valid?(*entry.split(":", 2)) })
      end

      # Returns the admin's override of the audience +key+ (a
      # WarpEngine::Catalog::AudienceRule), or +nil+. Raises ArgumentError for
      # a key not in KEYS.
      def override(key) = AudienceRuleRepository.find_by_key(checked(key))

      # Returns +:admin+ when the admin overrides the audience +key+,
      # +:code+ otherwise.
      def source(key) = override(key) ? :admin : :code

      # Returns +key+ as a String. Raises ArgumentError when it is not one of KEYS.
      def checked(key)
        key = key.to_s
        raise ArgumentError, "audience must be one of #{KEYS.join(', ')}, not #{key.inspect}" unless KEYS.include?(key)

        key
      end
    end
  end
end
