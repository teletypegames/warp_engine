module WarpEngine
  module Admin
    module Api
      module Definitions
        # The +application_tokens+ and +device_grants+ resources, both needing the
        # Scopes::TOKENS scope. A caller can never grant more than it holds.
        module Tokens
          # Short name of WarpEngine::Admin::Api::Schema.
          S = Schema
          # Short name of Definitions::Schemas.
          X = Schemas

          # The scope both resources need.
          TOKENS_SCOPE = Scopes::TOKENS

          module_function

          # Declares the +application_tokens+ and +device_grants+ resources on +api+.
          def define(api)
            application_tokens(api)
            device_grants(api)
          end

          # Declares the +application_tokens+ resource on +api+: list, get, issue (the
          # plain token is in that answer only; a +sync+ token is always unrestricted,
          # so only an unrestricted caller may issue one), update, revoke (a token
          # cannot revoke itself) and rotate. All go through WarpEngine::Access::ApplicationTokenService.
          def application_tokens(api)
            api.resource(:application_tokens, label: "Application tokens", scope: TOKENS_SCOPE) do |r|
              r.list "/application_tokens", summary: "The live application tokens", item: X.application_token,
                     filters: { state: S.enum(%w[active expired]), kind: S.enum(%w[publishing clients admin sync]) },
                     sort: { createdAt: :created_at, lastUsedAt: :last_used_at, name: :name },
                     default_sort: "-createdAt" do |ctx|
                ctx.list(filtered(ctx), Access::ApplicationTokenAdminSerializer)
              end

              r.get "/application_tokens/:id", summary: "One application token", item: X.application_token do |ctx|
                ctx.ok(Access::ApplicationTokenAdminSerializer.render_as_hash(token(ctx.id)))
              end

              r.create "/application_tokens", summary: "Issue a token; the plain token is in this answer only",
                       body: X.application_token_body, required: %i[name scopes], item: X.application_token do |ctx|
                requested = Array(ctx[:scopes]) #: Array[String | Symbol]
                scopes = requested.map(&:to_s).uniq
                unrestricted = ctx[:unrestricted] || scopes.include?(Access::ApplicationToken::SYNC_SCOPE) ? true : false
                expires_at = granted_expiry(ctx)
                authorize_grant!(ctx.principal, scopes: scopes, unrestricted: unrestricted, expires_at: expires_at)

                owner_type = owner_type_for(scopes)
                owner_id = owner_id_for(ctx, owner_type)
                authorize_scopes!(ctx, scopes)
                ctx.authorize!(:update, :application_tokens) unless own?(ctx, owner_type, owner_id)
                result = Access::ApplicationTokenService.new.create(
                  name: ctx[:name], scopes: scopes, unrestricted: unrestricted, expires_at: expires_at,
                  owner_type: owner_type, owner_id: owner_id
                )
                raise Error.invalid(result.token) unless result.created?

                ctx.created(issued_payload(result.token, result.sync))
              end

              r.update "/application_tokens/:id", summary: "Rename a token, or change its scopes or expiry",
                       body: S.object(X.application_token_body[:properties].except(:ownerId)),
                       item: X.application_token do |ctx|
                token = token(ctx.id)
                token.name = ctx[:name] if ctx.key?(:name)
                if ctx.key?(:scopes)
                  requested = Array(ctx[:scopes]) #: Array[String | Symbol]
                  token.scopes = requested.map(&:to_s).uniq
                end
                authorize_scopes!(ctx, Array(token.scopes))
                token.unrestricted = ctx[:unrestricted] ? true : false if ctx.key?(:unrestricted)
                token.unrestricted = true if token.sync?
                token.expires_at = time(ctx[:expiresAt]) if ctx.key?(:expiresAt)
                authorize_grant!(ctx.principal, scopes: Array(token.scopes), unrestricted: token.unrestricted?,
                                                expires_at: token.expires_at)
                ctx.ok(Access::ApplicationTokenAdminSerializer.render_as_hash(ctx.save!(token)))
              end

              r.delete "/application_tokens/:id", summary: "Revoke a token and remove it from the CI secrets" do |ctx|
                token = token(ctx.id)
                raise Error.conflict("A token cannot revoke itself here") if ctx.principal.token&.id == token.id

                Access::ApplicationTokenService.new.revoke(token)
                ctx.no_content
              end

              r.action :post, "/application_tokens/:id/rotate", name: :rotate, permission: :rotate,
                       summary: "Replace a token with a new one and push it to its pipelines",
                       item: X.application_token, status: 201 do |ctx|
                token = token(ctx.id)
                authorize_grant!(ctx.principal, scopes: Array(token.scopes), unrestricted: token.unrestricted?,
                                                expires_at: token.expires_at)
                result = Access::ApplicationTokenService.new.rotate(token)
                raise Error.conflict("Rotation failed: #{result[:reason]}") unless result[:rotated]

                ctx.created(issued_payload(result[:new_token], result[:sync_result]))
              end
            end
          end

          # Declares the read-only +device_grants+ resource on +api+, available when identity is configured.
          def device_grants(api)
            api.resource(:device_grants, label: "Device sign-ins", scope: TOKENS_SCOPE,
                                         condition: -> { WarpEngine.identity_configured? }) do |r|
              r.list "/device_grants", summary: "Device sign-ins, newest first", item: X.device_grant,
                     filters: { state: S.enum(%w[pending approved denied]) },
                     sort: { createdAt: :created_at }, default_sort: "-createdAt" do |ctx|
                ctx.list(Access::DeviceGrantRepository.listing(state: ctx[:state]), Access::DeviceGrantAdminSerializer)
              end

              r.get "/device_grants/:id", summary: "One device sign-in", item: X.device_grant do |ctx|
                ctx.ok(Access::DeviceGrantAdminSerializer.render_as_hash(Access::DeviceGrantRepository.find(ctx.id)))
              end
            end
          end

          # The active WarpEngine::Access::ApplicationToken +id+. Raises ActiveRecord::RecordNotFound.
          def token(id) = Access::ApplicationTokenRepository.find_active(id)

          # The kept tokens matching the +state+ (active, expired) and +kind+ (publishing, clients,
          # admin, sync) params of +ctx+.
          def filtered(ctx) = Access::ApplicationTokenRepository.listing(state: ctx[:state], kind: ctx[:kind])

          # Raises a 403 Error when +principal+ may not grant a token with +scopes+,
          # +unrestricted+ and +expires_at+: admin scopes it lacks, unrestricted without
          # being so, or an expiry later than its own.
          def authorize_grant!(principal, scopes:, unrestricted:, expires_at:)
            wider = (scopes & Scopes::ALL) - principal.scopes
            raise Error.forbidden("You cannot grant admin scopes you do not hold: #{wider.join(', ')}") if wider.any?
            raise Error.forbidden("Only an unrestricted caller can grant unrestricted") if unrestricted && !principal.unrestricted?

            limit = principal.expires_at
            return if limit.nil?
            return if expires_at.present? && expires_at <= limit

            raise Error.forbidden("The token cannot outlive yours (#{limit.utc.iso8601})")
          end

          # Raises a 403 Error when the roles of the caller of +ctx+ do not cover what a
          # token with +scopes+ can do whoever holds it (WarpEngine::Access::Rights#refused_scopes).
          def authorize_scopes!(ctx, scopes)
            refused = ctx.principal.rights.refused_scopes(scopes)
            raise Error.forbidden("Your role does not allow a token with #{refused.join(', ')}") if refused.any?
          end

          # Whether +owner_type+ and +owner_id+ are the caller of +ctx+.
          def own?(ctx, owner_type, owner_id)
            owner = ctx.principal.owner
            !owner.nil? && owner.class.name == owner_type && owner.id == owner_id
          end

          # The requested expiry of +ctx+, or the caller's own expiry when none is given.
          def granted_expiry(ctx)
            return time(ctx[:expiresAt]) if ctx.key?(:expiresAt)

            ctx.principal.expires_at
          end

          # The owner class name for a token with +scopes+: the sync peer class for
          # the sync scope, the admin owner class for admin scopes, else the engine's.
          def owner_type_for(scopes)
            return Access::ApplicationToken::SYNC_OWNER_TYPE if scopes.include?(Access::ApplicationToken::SYNC_SCOPE)

            admin = scopes.intersect?(Scopes::ALL)
            admin ? Api.config.owner_class_name : WarpEngine.config.application_token_owner_class
          end

          # The owner id of the new token: the +ownerId+ param, or the caller's owner when
          # it is of +owner_type+. Raises a 422 Error otherwise.
          def owner_id_for(ctx, owner_type)
            return ctx[:ownerId] if ctx.key?(:ownerId)

            owner = ctx.principal.owner
            return owner.id if owner && owner.class.name == owner_type

            raise Error.new(422, "Validation failed", details: { ownerId: [ "is required for a #{owner_type} token" ] })
          end

          # Parses the ISO 8601 +value+, +nil+ when blank. Raises a 400 Error when malformed.
          def time(value)
            return nil if value.blank?

            Time.iso8601(value.to_s)
          rescue ArgumentError
            raise Error.bad_request("expiresAt must be an ISO 8601 time")
          end

          # The answer of an issued +token+: its serialization, the plain token and the CI +sync+ counts.
          def issued_payload(token, sync)
            data = Access::ApplicationTokenAdminSerializer.render_as_hash(token) #: Hash[Symbol, untyped]
            data.merge(
              plainToken: token.plain_token,
              sync:       sync && { synced: Array(sync[:synced]).size, failed: Array(sync[:failed]).size }
            )
          end
        end
      end
    end
  end
end
