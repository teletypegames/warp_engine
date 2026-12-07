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

          # Declares the +software_statuses+, +software_categories+, +platform_links+ and +client_configs+
          # resources on +api+.
          def define(api)
            crud(api, :software_statuses, label: "Software statuses", model: -> { seeded_statuses },
                      item: X.software_status, body: X.software_status_body, required: %i[key label],
                      serializer: -> { WarpEngine::Catalog::SoftwareStatusAdminSerializer },
                      filters: { defaultVisible: S.boolean }) do |scope, ctx|
              ctx.key?(:defaultVisible) ? scope.where(default_visible: ctx[:defaultVisible]) : scope
            end

            crud(api, :software_categories, label: "Software categories", model: -> { WarpEngine::Catalog::SoftwareCategory },
                      item: X.software_category, body: X.software_category_body, required: %i[key label],
                      serializer: -> { WarpEngine::Catalog::SoftwareCategoryAdminSerializer },
                      filters: { needsReview: S.boolean }) do |scope, ctx|
              ctx.key?(:needsReview) ? scope.where(needs_review: ctx[:needsReview]) : scope
            end

            platform_links(api)
            client_configs(api)
          end

          # Declares a resource +name+ with list, get, create, update and delete
          # operations under <tt>/name</tt>.
          #
          # [label]      the resource label
          # [model]      a callable returning the model class
          # [item]       the answer schema
          # [body]       the create and update body schema
          # [required]   the fields required on create
          # [serializer] a callable returning the serializer
          # [filters]    the list filter schemas
          #
          # The block takes the list scope and the Context and returns the filtered scope.
          def crud(api, name, label:, model:, item:, body:, required:, serializer:, filters:, &filter)
            path = "/#{name}"
            api.resource(name, label: label) do |r|
              r.list path, summary: "List the #{label.downcase}", item: item, filters: filters,
                     sort: { position: :position, key: :key } do |ctx|
                ctx.list(filter.call(model.call.all, ctx), serializer.call)
              end

              r.get "#{path}/:id", summary: "One of the #{label.downcase}", item: item do |ctx|
                ctx.ok(serializer.call.render_as_hash(model.call.find(ctx.id)))
              end

              r.create path, summary: "Add to the #{label.downcase}", body: body, required: required, item: item do |ctx|
                ctx.created(serializer.call.render_as_hash(ctx.save!(model.call.new(ctx.attributes))))
              end

              r.update "#{path}/:id", summary: "Change one of the #{label.downcase}", body: body, item: item do |ctx|
                record = model.call.find(ctx.id)
                record.assign_attributes(ctx.attributes)
                ctx.ok(serializer.call.render_as_hash(ctx.save!(record)))
              end

              r.delete "#{path}/:id", summary: "Delete one of the #{label.downcase}" do |ctx|
                model.call.find(ctx.id).destroy!
                ctx.no_content
              end
            end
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

          # WarpEngine::Catalog::SoftwareStatus, after seeding its default rows.
          def seeded_statuses
            WarpEngine::Catalog::SoftwareStatusRepository.seed_defaults!
            WarpEngine::Catalog::SoftwareStatus
          end
        end
      end
    end
  end
end
