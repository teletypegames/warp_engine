module WarpEngine
  module Admin
    module Api
      # The authenticated caller of the Admin API: who owns it, which scopes it holds
      # and, when it came from one, the WarpEngine::Access::ApplicationToken behind it.
      # Returned by the Authenticator (or the host's own authenticator).
      class Principal
        # The owning record (the host's token owner, e.g. a user), the frozen scope
        # strings, a display label and the application token, when there is one.
        attr_reader :owner, :scopes, :label, :token

        # Builds the principal of an authenticated WarpEngine::Access::ApplicationToken +token+.
        def self.from_token(token)
          new(owner: token.owner, scopes: token.scopes, unrestricted: token.unrestricted?,
              label: token.name, token: token)
        end

        # [owner]        the record the caller acts for
        # [scopes]       the scopes it holds, strings or symbols
        # [unrestricted] whether it may grant unrestricted tokens
        # [label]        a display name
        # [token]        the WarpEngine::Access::ApplicationToken it came from, if any
        # [roles]        the keys of the caller's roles, when the host's authenticator knows them;
        #                by default the roles of the owner count
        def initialize(owner:, scopes:, unrestricted: false, label: nil, token: nil, roles: nil)
          @owner        = owner
          @scopes       = Array(scopes).map(&:to_s).freeze
          @unrestricted = unrestricted ? true : false
          @label        = label
          @token        = token
          @role_keys    = roles&.map(&:to_sym)
        end

        # What the caller's roles allow (WarpEngine::Access::Rights), looked up once.
        def rights
          @rights ||= begin
            control = WarpEngine.config.access_control
            keys = @role_keys
            keys ? Access::Rights.new(control: control, subject: owner, roles: control.roles.values_at(*keys).compact) : Access::Rights.of(owner)
          end
        end

        # Whether there is a person or a role behind the caller for access control to go by.
        def identified? = !owner.nil? || !@role_keys.nil?

        # Whether the caller is unrestricted.
        def unrestricted? = @unrestricted

        # Whether the caller holds +scope+.
        def scope?(scope)
          scopes.include?(scope.to_s)
        end

        # When the caller's token expires, or +nil+ when it never does or there is no token.
        def expires_at = token&.expires_at

        # The key the RateLimiter counts requests under: the token id, or the owner and label.
        def rate_limit_key
          return "token:#{token.id}" if token

          "principal:#{owner.class.name}:#{owner.try(:id)}:#{label}"
        end

        # The JSON form shown by <tt>GET /me</tt>: label, ownerType, ownerId, scopes,
        # unrestricted, tokenPrefix and expiresAt.
        def as_json(*)
          {
            label:        label,
            ownerType:    owner&.class&.name,
            ownerId:      owner.try(:id),
            scopes:       scopes,
            unrestricted: unrestricted?,
            tokenPrefix:  token&.token_prefix,
            expiresAt:    expires_at
          }
        end
      end
    end
  end
end
