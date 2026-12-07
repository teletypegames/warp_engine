module WarpEngine
  module Admin
    module Api
      module Definitions
        # The catalog resources: softwares, releases, release assets, links,
        # sources, forks, software images and the host-defined additional resources (extras).
        module Catalog
          # Short name of AdminApi::Schema.
          S = WarpEngine::Admin::Api::Schema
          # Short name of Definitions::Schemas.
          X = WarpEngine::Admin::Api::Definitions::Schemas

          # What <tt>GET /softwares/:id</tt> can include, comma-separated in +include+.
          INCLUDES = %w[releases images links extras].freeze

          module_function

          # Declares every catalog resource on +api+.
          def define(api)
            softwares(api)
            releases(api)
            release_assets(api)
            links(api)
            sources(api)
            forks(api)
            software_images(api)
            extras(api)
          end

          # Declares the +softwares+ resource on +api+: filtered list, get with includes, create, update, delete.
          def softwares(api)
            api.resource(:softwares, label: "Softwares") do |r|
              r.list "/softwares", summary: "List the softwares", item: WarpEngine::Admin::Api::Definitions::Catalog::X.software,
                     filters: {
                       name:        WarpEngine::Admin::Api::Definitions::Catalog::S.string("Name contains"),
                       title:       WarpEngine::Admin::Api::Definitions::Catalog::S.string("Title contains"),
                       author:      WarpEngine::Admin::Api::Definitions::Catalog::S.string("Author contains"),
                       platform:    WarpEngine::Admin::Api::Definitions::Catalog::S.enum(WarpEngine::Platform.names),
                       status:      WarpEngine::Admin::Api::Definitions::Catalog::S.string("A status key"),
                       category:    WarpEngine::Admin::Api::Definitions::Catalog::S.string("A category key"),
                       highlighted: WarpEngine::Admin::Api::Definitions::Catalog::S.boolean,
                       q:           WarpEngine::Admin::Api::Definitions::Catalog::S.string("Matched against title and name")
                     },
                     sort: { title: :title, name: :name, createdAt: :created_at, updatedAt: :updated_at } do |ctx|
                scope = WarpEngine::Catalog::Software.kept.with_platform(ctx[:platform]).with_statuses(ctx[:status].presence)
                                            .with_category(ctx[:category]).search(ctx[:q])
                %i[name title author].each do |column|
                  scope = scope.where("softwares.#{column} LIKE ?", like(ctx[column])) if ctx[column].present?
                end
                scope = scope.where(highlighted: ctx[:highlighted]) if ctx.key?(:highlighted)
                ctx.list(scope, WarpEngine::Catalog::SoftwareAdminSerializer)
              end

              r.get "/softwares/:id", summary: "One software, optionally with what belongs to it", item: WarpEngine::Admin::Api::Definitions::Catalog::X.software,
                    query: { include: WarpEngine::Admin::Api::Definitions::Catalog::S.string("Comma-separated: #{WarpEngine::Admin::Api::Definitions::Catalog::INCLUDES.join(', ')}") } do |ctx|
                ctx.ok(software_payload(WarpEngine::Catalog::Software.kept.find(ctx.id), ctx[:include]))
              end

              r.create "/softwares", summary: "Create a software (a deleted one of the name comes back)", body: WarpEngine::Admin::Api::Definitions::Catalog::X.software_body,
                       required: %i[name title platform], item: WarpEngine::Admin::Api::Definitions::Catalog::X.software do |ctx|
                software = ctx.save!(revived(WarpEngine::Catalog::Software, ctx.attributes, :name))
                ctx.created(WarpEngine::Catalog::SoftwareAdminSerializer.render_as_hash(software))
              end

              r.action :post, "/softwares/scaffold", name: :scaffold, status: 201,
                       summary: "Start a software: SCM repository, CI, CI token and a draft catalog entry",
                       body: WarpEngine::Admin::Api::Definitions::Catalog::X.scaffold_body, required: %i[name title platform], item: WarpEngine::Admin::Api::Definitions::Catalog::X.scaffold do |ctx|
                result = WarpEngine::Publish::ScaffoldService.new.scaffold(
                  name: ctx[:name].to_s, title: ctx[:title].to_s, platform: ctx[:platform].to_s, app: ctx[:app].presence,
                  owner: ctx.principal.owner,
                  category: ctx[:category], description: ctx[:description], license: ctx[:license],
                  fork_of: ctx[:forkOf].presence
                )
                ctx.created(scaffold_payload(result))
              rescue WarpEngine::Publish::ScaffoldService::Error => e
                raise WarpEngine::Admin::Api::Error.conflict(e.message)
              rescue WarpEngine::Ci::Scm::Error => e
                raise WarpEngine::Admin::Api::Error.new(502, e.message)
              end

              r.update "/softwares/:id", summary: "Change a software", body: WarpEngine::Admin::Api::Definitions::Catalog::X.software_body, item: WarpEngine::Admin::Api::Definitions::Catalog::X.software do |ctx|
                software = WarpEngine::Catalog::Software.kept.find(ctx.id)
                software.assign_attributes(ctx.attributes)
                ctx.ok(WarpEngine::Catalog::SoftwareAdminSerializer.render_as_hash(ctx.save!(software)))
              end

              r.delete "/softwares/:id", summary: "Delete a software (soft): it and its releases leave every listing" do |ctx|
                WarpEngine::Catalog::Software.kept.find(ctx.id).soft_delete!
                ctx.no_content
              end
            end
          end

          # Declares the +releases+ resource on +api+: a software's releases, add, get, update, delete.
          def releases(api)
            api.resource(:releases, label: "Releases") do |r|
              r.list "/softwares/:softwareId/releases", summary: "The releases of a software", item: WarpEngine::Admin::Api::Definitions::Catalog::X.release,
                     filters: { commitSha: WarpEngine::Admin::Api::Definitions::Catalog::S.string("The commit the CI built the release from"), channel: WarpEngine::Admin::Api::Definitions::Catalog::S.enum(WarpEngine::Catalog::ReleaseChannel::ALL) },
                     sort: { createdAt: :created_at, version: :version }, default_sort: "-createdAt" do |ctx|
                software = WarpEngine::Catalog::Software.kept.find(ctx[:softwareId])
                scope = software.releases.includes(:release_assets)
                scope = scope.where(commit_sha: ctx[:commitSha]) if ctx[:commitSha].present?
                scope = scope.where(channel: ctx[:channel]) if ctx[:channel].present?
                ctx.list(scope, WarpEngine::Catalog::ReleaseAdminSerializer)
              end

              r.create "/softwares/:softwareId/releases", summary: "Add a release (a deleted one of the version comes back)",
                       body: WarpEngine::Admin::Api::Definitions::Catalog::X.release_body, required: %i[version], item: WarpEngine::Admin::Api::Definitions::Catalog::X.release do |ctx|
                software = WarpEngine::Catalog::Software.kept.find(ctx[:softwareId])
                release = ctx.save!(revived(WarpEngine::Catalog::Release, ctx.attributes.merge("software_id" => software.id), :software_id, :version))
                ctx.created(WarpEngine::Catalog::ReleaseAdminSerializer.render_as_hash(release))
              end

              r.get "/releases/:id", summary: "One release with its assets", item: WarpEngine::Admin::Api::Definitions::Catalog::X.release do |ctx|
                ctx.ok(WarpEngine::Catalog::ReleaseAdminSerializer.render_as_hash(release(ctx.id)))
              end

              r.update "/releases/:id", summary: "Change a release", body: WarpEngine::Admin::Api::Definitions::Catalog::X.release_body, item: WarpEngine::Admin::Api::Definitions::Catalog::X.release do |ctx|
                release = release(ctx.id)
                release.assign_attributes(ctx.attributes)
                ctx.ok(WarpEngine::Catalog::ReleaseAdminSerializer.render_as_hash(ctx.save!(release)))
              end

              r.delete "/releases/:id", summary: "Delete a release (soft) with its assets" do |ctx|
                release(ctx.id).soft_delete!
                ctx.no_content
              end
            end
          end

          # Declares the +release_assets+ resource on +api+: a release's assets, add, get,
          # update, delete. An +html+ asset is refused (422) on platforms that are not web playable.
          def release_assets(api)
            api.resource(:release_assets, label: "Release assets") do |r|
              r.action :get, "/releases/:releaseId/assets", name: :list, summary: "The assets of a release",
                       item: WarpEngine::Admin::Api::Definitions::Catalog::X.release_asset, many: true do |ctx|
                assets = release(ctx[:releaseId]).release_assets.sort_by(&:kind)
                ctx.ok(WarpEngine::Catalog::ReleaseAssetAdminSerializer.render_as_hash(assets))
              end

              r.create "/releases/:releaseId/assets", summary: "Add an asset to a release", body: WarpEngine::Admin::Api::Definitions::Catalog::X.release_asset_body,
                       required: %i[kind path], item: WarpEngine::Admin::Api::Definitions::Catalog::X.release_asset do |ctx|
                release = release(ctx[:releaseId])
                check_web_playable!(release, WarpEngine::AssetKinds.canonical(ctx[:kind]))
                attributes = asset_attributes(ctx.attributes).merge("release_id" => release.id)
                asset = ctx.save!(revived(WarpEngine::Catalog::ReleaseAsset, attributes, :release_id, :kind))
                ctx.created(WarpEngine::Catalog::ReleaseAssetAdminSerializer.render_as_hash(asset))
              end

              r.get "/assets/:id", summary: "One asset", item: WarpEngine::Admin::Api::Definitions::Catalog::X.release_asset do |ctx|
                ctx.ok(WarpEngine::Catalog::ReleaseAssetAdminSerializer.render_as_hash(asset(ctx.id)))
              end

              r.update "/assets/:id", summary: "Change an asset", body: WarpEngine::Admin::Api::Definitions::Catalog::X.release_asset_body, item: WarpEngine::Admin::Api::Definitions::Catalog::X.release_asset do |ctx|
                asset = asset(ctx.id)
                check_web_playable!(asset.release, ctx[:kind]) if ctx.key?(:kind)
                asset.assign_attributes(asset_attributes(ctx.attributes))
                ctx.ok(WarpEngine::Catalog::ReleaseAssetAdminSerializer.render_as_hash(ctx.save!(asset)))
              end

              r.delete "/assets/:id", summary: "Delete an asset (soft)" do |ctx|
                asset(ctx.id).soft_delete!
                ctx.no_content
              end
            end
          end

          # Declares the +forks+ resource on +api+: the forks other engines
          # announced (WarpEngine::Forks::SoftwareFork), list (filtered by status or
          # software), get, and moderate (change the status).
          def forks(api)
            api.resource(:forks, label: "Forks") do |r|
              r.list "/forks", summary: "The forks other engines announced", item: WarpEngine::Admin::Api::Definitions::Catalog::X.software_fork,
                     filters: { status: WarpEngine::Admin::Api::Definitions::Catalog::S.enum(WarpEngine::Forks::SoftwareFork::STATUSES), softwareId: WarpEngine::Admin::Api::Definitions::Catalog::S.integer },
                     sort: { createdAt: :created_at, checkedAt: :checked_at }, default_sort: "-createdAt" do |ctx|
                scope = WarpEngine::Forks::SoftwareFork.kept.includes(:software)
                scope = scope.where(status: ctx[:status]) if ctx[:status].present?
                scope = scope.where(software_id: ctx[:softwareId]) if ctx[:softwareId].present?
                ctx.list(scope, WarpEngine::Forks::SoftwareForkAdminSerializer)
              end

              r.get "/forks/:id", summary: "One announced fork", item: WarpEngine::Admin::Api::Definitions::Catalog::X.software_fork do |ctx|
                ctx.ok(WarpEngine::Forks::SoftwareForkAdminSerializer.render_as_hash(WarpEngine::Forks::SoftwareFork.kept.find(ctx.id)))
              end

              r.update "/forks/:id", summary: "Moderate an announced fork: visible lists it, hidden keeps it out",
                       body: WarpEngine::Admin::Api::Definitions::Catalog::X.software_fork_body, required: %i[status], item: WarpEngine::Admin::Api::Definitions::Catalog::X.software_fork do |ctx|
                fork = WarpEngine::Forks::SoftwareFork.kept.find(ctx.id)
                fork.assign_attributes(ctx.attributes)
                ctx.ok(WarpEngine::Forks::SoftwareForkAdminSerializer.render_as_hash(ctx.save!(fork)))
              end

              r.delete "/forks/:id", summary: "Delete an announced fork (soft); a new announcement brings it back as pending" do |ctx|
                WarpEngine::Forks::SoftwareFork.kept.find(ctx.id).soft_delete!
                ctx.no_content
              end
            end
          end

          # Declares the +links+ resource on +api+: a software's links
          # (WarpEngine::Catalog::SoftwareLink), add, get, update, delete.
          def links(api)
            api.resource(:links, label: "Links") do |r|
              r.action :get, "/softwares/:softwareId/links", name: :list,
                       summary: "The links of a software", item: WarpEngine::Admin::Api::Definitions::Catalog::X.software_link, many: true do |ctx|
                links = WarpEngine::Catalog::Software.kept.find(ctx[:softwareId]).links.order(:id)
                ctx.ok(WarpEngine::Catalog::SoftwareLinkAdminSerializer.render_as_hash(links))
              end

              r.create "/softwares/:softwareId/links", summary: "Add a link",
                       body: WarpEngine::Admin::Api::Definitions::Catalog::X.software_link_body, required: %i[label url], item: WarpEngine::Admin::Api::Definitions::Catalog::X.software_link do |ctx|
                software = WarpEngine::Catalog::Software.kept.find(ctx[:softwareId])
                link = ctx.save!(WarpEngine::Catalog::SoftwareLink.new(ctx.attributes.merge("software" => software)))
                ctx.created(WarpEngine::Catalog::SoftwareLinkAdminSerializer.render_as_hash(link))
              end

              r.get "/links/:id", summary: "One link", item: WarpEngine::Admin::Api::Definitions::Catalog::X.software_link do |ctx|
                ctx.ok(WarpEngine::Catalog::SoftwareLinkAdminSerializer.render_as_hash(WarpEngine::Catalog::SoftwareLink.kept.find(ctx.id)))
              end

              r.update "/links/:id", summary: "Change a link", body: WarpEngine::Admin::Api::Definitions::Catalog::X.software_link_body, item: WarpEngine::Admin::Api::Definitions::Catalog::X.software_link do |ctx|
                link = WarpEngine::Catalog::SoftwareLink.kept.find(ctx.id)
                link.assign_attributes(ctx.attributes)
                ctx.ok(WarpEngine::Catalog::SoftwareLinkAdminSerializer.render_as_hash(ctx.save!(link)))
              end

              r.delete "/links/:id", summary: "Delete a link (soft)" do |ctx|
                WarpEngine::Catalog::SoftwareLink.kept.find(ctx.id).soft_delete!
                ctx.no_content
              end
            end
          end

          # Declares the +sources+ resource on +api+: the one source of a
          # software (WarpEngine::Catalog::SoftwareSource), get, set and delete. Setting
          # it brings a deleted source back; a new URL or ref clears the check.
          def sources(api)
            api.resource(:sources, label: "Sources") do |r|
              r.get "/softwares/:softwareId/source", summary: "The source repository of a software (404 when it has none)",
                                                     item: WarpEngine::Admin::Api::Definitions::Catalog::X.software_source do |ctx|
                source = WarpEngine::Catalog::Software.kept.find(ctx[:softwareId]).source
                raise WarpEngine::Admin::Api::Error.not_found if source.nil?

                ctx.ok(WarpEngine::Catalog::SoftwareSourceAdminSerializer.render_as_hash(source))
              end

              r.action :put, "/softwares/:softwareId/source", name: :set, summary: "Set the source repository of a software",
                                                              body: WarpEngine::Admin::Api::Definitions::Catalog::X.software_source_body, required: %i[url], item: WarpEngine::Admin::Api::Definitions::Catalog::X.software_source do |ctx|
                source = WarpEngine::Catalog::SoftwareSource.for(WarpEngine::Catalog::Software.kept.find(ctx[:softwareId]))
                source.assign_attributes(ctx.attributes)
                ctx.ok(WarpEngine::Catalog::SoftwareSourceAdminSerializer.render_as_hash(ctx.save!(source)))
              end

              r.delete "/softwares/:softwareId/source", summary: "Delete the source repository of a software (soft)" do |ctx|
                source = WarpEngine::Catalog::Software.kept.find(ctx[:softwareId]).source
                raise WarpEngine::Admin::Api::Error.not_found if source.nil?

                source.soft_delete!
                ctx.no_content
              end
            end
          end

          # Declares the +software_images+ resource on +api+: a software's images, link a
          # library image, upload a new image (multipart), get, update, unlink.
          def software_images(api)
            api.resource(:software_images, label: "Software images") do |r|
              r.action :get, "/softwares/:softwareId/images", name: :list, summary: "The images of a software, in order",
                       item: WarpEngine::Admin::Api::Definitions::Catalog::X.software_image, many: true do |ctx|
                images = WarpEngine::Catalog::Software.kept.find(ctx[:softwareId]).software_images
                ctx.ok(WarpEngine::Catalog::SoftwareImageAdminSerializer.render_as_hash(images))
              end

              r.create "/softwares/:softwareId/images", summary: "Link an image of the image library to a software",
                       body: WarpEngine::Admin::Api::Definitions::Catalog::X.software_image_body, required: %i[imageId], item: WarpEngine::Admin::Api::Definitions::Catalog::X.software_image do |ctx|
                unless WarpEngine::Catalog::Images.model.exists?(ctx[:imageId])
                  raise WarpEngine::Admin::Api::Error.new(422, "Validation failed", details: { imageId: [ "is not in the image library" ] })
                end
                ctx.created(WarpEngine::Catalog::SoftwareImageAdminSerializer.render_as_hash(add_image(ctx, ctx.attributes)))
              end

              r.create "/softwares/:softwareId/images/upload", name: :upload,
                       summary: "Upload a new image into the library and link it to a software",
                       body: WarpEngine::Admin::Api::Definitions::Catalog::X.software_image_upload_body, required: %i[file], item: WarpEngine::Admin::Api::Definitions::Catalog::X.software_image,
                       multipart: true do |ctx|
                upload = ctx[:file]
                raise WarpEngine::Admin::Api::Error.bad_request("file must be an uploaded file") unless upload.respond_to?(:original_filename)

                attributes = ctx.attributes("isDefault", "position").merge("file_upload" => upload)
                ctx.created(WarpEngine::Catalog::SoftwareImageAdminSerializer.render_as_hash(add_image(ctx, attributes)))
              end

              r.get "/software_images/:id", summary: "One software image", item: WarpEngine::Admin::Api::Definitions::Catalog::X.software_image do |ctx|
                ctx.ok(WarpEngine::Catalog::SoftwareImageAdminSerializer.render_as_hash(WarpEngine::Catalog::SoftwareImage.find(ctx.id)))
              end

              r.update "/software_images/:id", summary: "Make an image the default, or move it",
                       body: WarpEngine::Admin::Api::Definitions::Catalog::S.object({ isDefault: WarpEngine::Admin::Api::Definitions::Catalog::S.boolean, position: WarpEngine::Admin::Api::Definitions::Catalog::S.integer(minimum: 0) }),
                       item: WarpEngine::Admin::Api::Definitions::Catalog::X.software_image do |ctx|
                image = WarpEngine::Catalog::SoftwareImage.find(ctx.id)
                image.assign_attributes(ctx.attributes.merge("origin" => "local"))
                ctx.ok(WarpEngine::Catalog::SoftwareImageAdminSerializer.render_as_hash(ctx.save!(image)))
              end

              r.delete "/software_images/:id", summary: "Unlink an image from its software" do |ctx|
                WarpEngine::Catalog::SoftwareImage.find(ctx.id).destroy!
                ctx.no_content
              end
            end
          end

          # Declares the +extras+ resource on +api+: read or replace (nested attributes)
          # what a WarpEngine::Feeds::AdditionalResource holds for a software. Available when the
          # host defines any for the API.
          def extras(api)
            association = -> { WarpEngine::Admin::Api::Definitions::Catalog::S.enum(WarpEngine::Feeds::AdditionalResource.api_for(:software).map(&:association)) }

            api.resource(:extras, label: "Additional resources",
                                  condition: -> { WarpEngine::Feeds::AdditionalResource.api_for(:software).any? }) do |r|
              r.get "/softwares/:softwareId/extras/:association", summary: "What a host-defined resource holds for a software",
                    item: WarpEngine::Admin::Api::Definitions::Catalog::X.extra, path_params: { association: association } do |ctx|
                software = WarpEngine::Catalog::Software.kept.find(ctx[:softwareId])
                ctx.ok(extra_payload(extra(ctx[:association]), software))
              end

              r.update "/softwares/:softwareId/extras/:association",
                       summary: "Replace what a host-defined resource holds for a software (nested attributes)",
                       body: WarpEngine::Admin::Api::Definitions::Catalog::S.object({ value: { description: "An object, or an array of objects when multiple; " \
                                                              "an entry with id and _destroy removes one" } }),
                       required: %i[value], item: WarpEngine::Admin::Api::Definitions::Catalog::X.extra, path_params: { association: association } do |ctx|
                software = WarpEngine::Catalog::Software.kept.find(ctx[:softwareId])
                extra = extra(ctx[:association])
                software.assign_attributes(extra.attributes_key => extra.nested_attributes(ctx[:value]))
                ctx.save!(software)
                ctx.ok(extra_payload(extra, software.reload))
              end
            end
          end

          # Returns the answer of a scaffold: the software (as Admin::SoftwareSerializer),
          # the repository's URLs, the pipeline id and the warnings of a
          # WarpEngine::Publish::ScaffoldService::Result.
          def scaffold_payload(result)
            repo = result.repo
            {
              software: WarpEngine::Catalog::SoftwareAdminSerializer.render_as_hash(result.software),
              repository: { owner: repo.owner, name: repo.name, htmlUrl: repo.html_url, cloneUrl: repo.clone_url, sshUrl: repo.ssh_url },
              ciRepositoryId: result.ci_repository&.id,
              warnings: result.warnings
            }
          end

          # The serialized +software+ with the lists named in +include+ (see INCLUDES).
          # Raises a 400 Error for an unknown include.
          def software_payload(software, include)
            data = WarpEngine::Catalog::SoftwareAdminSerializer.render_as_hash(software)
            wanted = include.to_s.split(",").map(&:strip)
            unknown = wanted - WarpEngine::Admin::Api::Definitions::Catalog::INCLUDES
            raise WarpEngine::Admin::Api::Error.bad_request("Unknown include: #{unknown.join(', ')}") if unknown.any?

            if wanted.include?("releases")
              data[:releases] = WarpEngine::Catalog::ReleaseAdminSerializer.render_as_hash(software.releases.includes(:release_assets).order(created_at: :desc))
            end
            data[:images] = WarpEngine::Catalog::SoftwareImageAdminSerializer.render_as_hash(software.software_images) if wanted.include?("images")
            data[:links] = WarpEngine::Catalog::SoftwareLinkAdminSerializer.render_as_hash(software.links) if wanted.include?("links")
            if wanted.include?("extras")
              data[:extras] = WarpEngine::Feeds::AdditionalResource.api_for(:software).to_h { |e| [ e.association, e.value_for(software) ] }
            end
            data
          end

          # The API-enabled WarpEngine::Feeds::AdditionalResource of association +name+. Raises a 404 Error.
          def extra(name)
            WarpEngine::Feeds::AdditionalResource.api_for(:software).find { |e| e.association.to_s == name.to_s } ||
              raise(WarpEngine::Admin::Api::Error.not_found)
          end

          # The +Extra+ answer of +extra+ for +software+.
          def extra_payload(extra, software)
            { association: extra.association.to_s, multiple: extra.multiple ? true : false, value: extra.value_for(software) }
          end

          # Saves a WarpEngine::Catalog::SoftwareImage with +attributes+ for the software of
          # +ctx+, placed last unless a position is given. Raises a 422 Error when invalid.
          def add_image(ctx, attributes)
            software = WarpEngine::Catalog::Software.kept.find(ctx[:softwareId])
            attributes["position"] ||= software.software_images.maximum(:position).to_i + 1
            ctx.save!(WarpEngine::Catalog::SoftwareImage.new(attributes.merge("software" => software)))
          end

          # The +model+ record built from +attributes+: the soft-deleted one whose
          # +keys+ match, brought back (WarpEngine::SoftDeletable.revive), or a new one.
          def revived(model, attributes, *keys)
            model.revive(attributes.slice(*keys.map(&:to_s))).tap { |record| record.assign_attributes(attributes) }
          end

          # The release asset +attributes+ of a request body with an old kind name
          # read as its new one (WarpEngine::AssetKinds.canonical).
          def asset_attributes(attributes)
            attributes.key?("kind") ? attributes.merge("kind" => WarpEngine::AssetKinds.canonical(attributes["kind"])) : attributes
          end

          # The kept WarpEngine::Catalog::Release +id+ of a kept software. Raises ActiveRecord::RecordNotFound.
          def release(id)
            WarpEngine::Catalog::Release.kept.joins(:software).merge(WarpEngine::Catalog::Software.kept).find(id)
          end

          # The kept WarpEngine::Catalog::ReleaseAsset +id+ whose release is reachable. Raises ActiveRecord::RecordNotFound.
          def asset(id)
            asset = WarpEngine::Catalog::ReleaseAsset.kept.find(id)
            release(asset.release_id)
            asset
          end

          # Raises a 422 Error when +kind+ is +html+ and the platform of +release+ is download only.
          def check_web_playable!(release, kind)
            software = release.software
            platform = software && WarpEngine::Platform.find(software.platform, app: software.app)
            return if kind.to_s != "html" || platform.nil? || platform.expected_kinds.include?("html")

            raise WarpEngine::Admin::Api::Error.new(422, "Validation failed",
                            details: { kind: [ "#{platform.label} releases cannot be web playable (download only)" ] })
          end

          # A LIKE pattern matching +value+ anywhere, with its wildcards escaped.
          def like(value)
            "%#{ActiveRecord::Base.sanitize_sql_like(value.to_s.strip)}%"
          end
        end
      end
    end
  end
end
