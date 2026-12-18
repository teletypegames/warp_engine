module WarpEngine
  module Admin
    module Api
      module Definitions
        # The vocabulary resources: software statuses, software categories, platform links and the
        # store engines' settings.
        module Vocabulary
          # Short name of WarpEngine::Admin::Api::Schema.
          S = Schema
          # Short name of Definitions::Schemas.
          X = Schemas

          module_function

          # Declares the +audiences+, +platform_links+ and +client_configs+ resources on +api+.
          def define(api)
            audiences(api)
            platform_links(api)
            client_configs(api)
          end

          # Declares the +audiences+ resource on +api+, read-only: the rule each
          # audience (WarpEngine::Catalog::Audiences) lets softwares through with,
          # as the host's initializer declares it.
          def audiences(api)
            key = { key: -> { S.enum(WarpEngine::Catalog::Audiences::KEYS) } }
            api.resource(:audiences, label: "Audiences") do |r|
              r.action :get, "/audiences", name: :list, many: true, item: X.audience,
                       summary: "The audiences and the rule of each (set in the host's initializer)" do |ctx|
                ctx.ok(WarpEngine::Catalog::Audiences::KEYS.map { |audience_key| audience(audience_key) })
              end

              r.action :get, "/audiences/:key", name: :get, item: X.audience, path_params: key,
                       summary: "One audience and its rule" do |ctx|
                ctx.ok(audience(ctx[:key]))
              end
            end
          end

          # The +Audience+ answer of the audience +key+.
          def audience(key)
            rule = WarpEngine::Catalog::Audiences.rule(key)
            { key: key.to_s, allow: rule.allow, deny: rule.deny }
          end

          # Declares the +client_configs+ resource on +api+: what the host set for each store engine it
          # serves (WarpEngine::Clients::Config); a blank field takes the default.
          def client_configs(api)
            serializer = -> { Clients::ConfigAdminSerializer }
            api.resource(:client_configs, label: "Store engines") do |r|
              r.list "/client_configs", summary: "List the store engine settings", item: X.client_config,
                     sort: { client: :client } do |ctx|
                ctx.list(Clients::ConfigRepository.listing, serializer.call)
              end

              r.get "/client_configs/:id", summary: "One store engine's settings", item: X.client_config do |ctx|
                ctx.ok(serializer.call.render_as_hash(Clients::ConfigRepository.find(ctx.id)))
              end

              r.create "/client_configs", summary: "Set a store engine up", body: X.client_config_body,
                                         required: %i[client], item: X.client_config do |ctx|
                ctx.created(serializer.call.render_as_hash(ctx.save!(Clients::Config.new(ctx.attributes))))
              end

              r.update "/client_configs/:id", summary: "Change a store engine's settings", body: X.client_config_body,
                                             item: X.client_config do |ctx|
                record = Clients::ConfigRepository.find(ctx.id)
                record.assign_attributes(ctx.attributes)
                ctx.ok(serializer.call.render_as_hash(ctx.save!(record)))
              end

              r.delete "/client_configs/:id", summary: "Drop a store engine's settings (back to the defaults)" do |ctx|
                Clients::ConfigRepository.find(ctx.id).destroy!
                ctx.no_content
              end
            end
          end

          # Declares the +platform_links+ resource on +api+.
          def platform_links(api)
            api.resource(:platform_links, label: "Platform links") do |r|
              r.list "/platform_links", summary: "List the platform links", item: X.platform_link,
                     filters: { platform: S.enum(Platform.names) },
                     sort: { platform: :platform, position: :position, name: :name } do |ctx|
                scope = WarpEngine::Catalog::PlatformLinkRepository.kept(platform: ctx[:platform])
                ctx.list(scope, WarpEngine::Catalog::PlatformLinkAdminSerializer)
              end

              r.get "/platform_links/:id", summary: "One platform link", item: X.platform_link do |ctx|
                ctx.ok(WarpEngine::Catalog::PlatformLinkAdminSerializer.render_as_hash(WarpEngine::Catalog::PlatformLinkRepository.find_kept(ctx.id)))
              end

              r.create "/platform_links", summary: "Add a platform link", body: X.platform_link_body,
                       required: %i[platform name url], item: X.platform_link do |ctx|
                link = ctx.save!(WarpEngine::Catalog::PlatformLink.new(ctx.attributes))
                ctx.created(WarpEngine::Catalog::PlatformLinkAdminSerializer.render_as_hash(link))
              end

              r.update "/platform_links/:id", summary: "Change a platform link", body: X.platform_link_body,
                       item: X.platform_link do |ctx|
                link = WarpEngine::Catalog::PlatformLinkRepository.find_kept(ctx.id)
                link.assign_attributes(ctx.attributes)
                ctx.ok(WarpEngine::Catalog::PlatformLinkAdminSerializer.render_as_hash(ctx.save!(link)))
              end

              r.delete "/platform_links/:id", summary: "Delete a platform link (soft)" do |ctx|
                WarpEngine::Catalog::PlatformLinkRepository.find_kept(ctx.id).soft_delete!
                ctx.no_content
              end
            end
          end
        end
      end
    end
  end
end
