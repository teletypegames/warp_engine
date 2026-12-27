module WarpEngine
  module Admin
    module Api
      module Definitions
        # The catalog resources: softwares, releases, release assets, links,
        # store updates, sources, forks, software images, the image library and the host-defined additional
        # resources (extras).
        module Catalog
          # Short name of WarpEngine::Admin::Api::Schema.
          S = Schema
          # Short name of Definitions::Schemas.
          X = Schemas

          # What <tt>GET /softwares/:id</tt> can include, comma-separated in +include+.
          INCLUDES = %w[releases images links extras].freeze

          module_function

          # Declares every catalog resource on +api+.
          def define(api)
            softwares(api)
            releases(api)
            release_assets(api)
            links(api)
            store_updates(api)
            sources(api)
            forks(api)
            software_images(api)
            images(api)
            extras(api)
          end

          # Declares the +softwares+ resource on +api+: filtered list, get with includes, create, update, delete.
          def softwares(api)
            api.resource(:softwares, label: "Softwares", software: ->(ctx) { WarpEngine::Catalog::SoftwareRepository.find_kept(ctx.id) if ctx.key?(:id) }) do |r|
              r.list "/softwares", summary: "List the softwares", item: X.software,
                     filters: {
                       name:        S.string("Name contains"),
                       title:       S.string("Title contains"),
                       author:      S.string("Author contains"),
                       platform:    S.enum(Platform.names),
                       status:      S.string("A status key"),
                       category:    S.string("A category key"),
                       tag:         S.string("Named tag values as tag:value, comma-separated (origin:adaptation,content:none); none: no value"),
                       highlighted: S.boolean,
                       q:           S.string("Matched against title and name")
                     },
                     sort: { title: :title, name: :name, createdAt: :created_at, updatedAt: :updated_at } do |ctx|
                scope = WarpEngine::Catalog::SoftwareRepository.admin_listing(platform: ctx[:platform], statuses: ctx[:status].presence,
                                                                        category: ctx[:category], tags: tag_filter(ctx[:tag]),
                                                                        search: ctx[:q])
                %i[name title author].each do |column|
                  scope = scope.where("softwares.#{column} LIKE ?", like(ctx[column])) if ctx[column].present?
                end
                scope = scope.where(highlighted: ctx[:highlighted]) if ctx.key?(:highlighted)
                ctx.list(scope, WarpEngine::Catalog::SoftwareAdminSerializer)
              end

              r.get "/softwares/:id", summary: "One software, optionally with what belongs to it", item: X.software,
                    query: { include: S.string("Comma-separated: #{INCLUDES.join(', ')}") } do |ctx|
                ctx.ok(software_payload(WarpEngine::Catalog::SoftwareRepository.find_kept(ctx.id), ctx[:include]))
              end

              r.create "/softwares", summary: "Create a software (a deleted one of the name comes back)", body: X.software_body,
                       required: %i[name title platform], item: X.software do |ctx|
                software = revived(WarpEngine::Catalog::Software, ctx.attributes.except("owner_id"), :name)
                if software.persisted?
                  ctx.authorize!(:update, :softwares, software: software)
                elsif ctx.principal.rights.controlled?
                  software.owner = ctx.principal.owner
                end
                assign_owner(ctx, software)
                ctx.save!(software)
                ctx.created(WarpEngine::Catalog::SoftwareAdminSerializer.render_as_hash(software))
              end

              r.action :post, "/softwares/scaffold", name: :scaffold, status: 201,
                       summary: "Start a software: SCM repository, CI, CI token and a draft catalog entry",
                       body: X.scaffold_body, required: %i[name title platform], item: X.scaffold do |ctx|
                result = Publish::ScaffoldService.new.scaffold(
                  name: ctx[:name].to_s, title: ctx[:title].to_s, platform: ctx[:platform].to_s, app: ctx[:app].presence,
                  owner: ctx.principal.owner,
                  category: ctx[:category], description: ctx[:description], license: ctx[:license],
                  fork_of: ctx[:forkOf].presence
                )
                ctx.created(scaffold_payload(result))
              rescue Publish::ScaffoldService::Error => e
                raise Error.conflict(e.message)
              rescue Ci::Scm::Error => e
                raise Error.new(502, e.message)
              end

              r.update "/softwares/:id", summary: "Change a software", body: X.software_body, item: X.software do |ctx|
                software = WarpEngine::Catalog::SoftwareRepository.find_kept(ctx.id)
                software.assign_attributes(ctx.attributes.except("owner_id"))
                assign_owner(ctx, software)
                ctx.ok(WarpEngine::Catalog::SoftwareAdminSerializer.render_as_hash(ctx.save!(software)))
              end

              r.delete "/softwares/:id", summary: "Delete a software (soft): it and its releases leave every listing" do |ctx|
                WarpEngine::Catalog::SoftwareRepository.find_kept(ctx.id).soft_delete!
                ctx.no_content
              end
            end
          end

          # Declares the +releases+ resource on +api+: a software's releases, add, get, update, delete.
          def releases(api)
            api.resource(:releases, label: "Releases", software: ->(ctx) { software_of(ctx) { release(ctx.id) } }) do |r|
              r.list "/softwares/:softwareId/releases", summary: "The releases of a software", item: X.release,
                     filters: { commitSha: S.string("The commit the CI built the release from"), channel: S.enum(WarpEngine::Catalog::ReleaseChannel::ALL) },
                     sort: { createdAt: :created_at, version: :version }, default_sort: "-createdAt" do |ctx|
                software = WarpEngine::Catalog::SoftwareRepository.find_kept(ctx[:softwareId])
                scope = software.releases.includes(:release_assets)
                scope = scope.where(commit_sha: ctx[:commitSha]) if ctx[:commitSha].present?
                scope = scope.where(channel: ctx[:channel]) if ctx[:channel].present?
                ctx.list(scope, WarpEngine::Catalog::ReleaseAdminSerializer)
              end

              r.create "/softwares/:softwareId/releases", summary: "Add a release (a deleted one of the version comes back)",
                       body: X.release_body, required: %i[version], item: X.release do |ctx|
                software = WarpEngine::Catalog::SoftwareRepository.find_kept(ctx[:softwareId])
                release = ctx.save!(revived(WarpEngine::Catalog::Release, ctx.attributes.merge("software_id" => software.id), :software_id, :version))
                ctx.created(WarpEngine::Catalog::ReleaseAdminSerializer.render_as_hash(release))
              end

              r.get "/releases/:id", summary: "One release with its assets", item: X.release do |ctx|
                ctx.ok(WarpEngine::Catalog::ReleaseAdminSerializer.render_as_hash(release(ctx.id)))
              end

              r.update "/releases/:id", summary: "Change a release", body: X.release_body, item: X.release do |ctx|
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
            api.resource(:release_assets, label: "Release assets", software: ->(ctx) { (ctx.key?(:releaseId) ? release(ctx[:releaseId]) : asset(ctx.id).release).software }) do |r|
              r.action :get, "/releases/:releaseId/assets", name: :list, summary: "The assets of a release",
                       item: X.release_asset, many: true do |ctx|
                assets = release(ctx[:releaseId]).release_assets.sort_by(&:kind)
                ctx.ok(WarpEngine::Catalog::ReleaseAssetAdminSerializer.render_as_hash(assets))
              end

              r.create "/releases/:releaseId/assets", summary: "Add an asset to a release", body: X.release_asset_body,
                       required: %i[kind path], item: X.release_asset do |ctx|
                release = release(ctx[:releaseId])
                check_web_playable!(release, AssetKinds.canonical(ctx[:kind]))
                check_asset_path!(ctx, release)
                attributes = asset_attributes(ctx.attributes).merge("release_id" => release.id)
                asset = ctx.save!(revived(WarpEngine::Catalog::ReleaseAsset, attributes, :release_id, :kind))
                ctx.created(WarpEngine::Catalog::ReleaseAssetAdminSerializer.render_as_hash(asset))
              end

              r.get "/assets/:id", summary: "One asset", item: X.release_asset do |ctx|
                ctx.ok(WarpEngine::Catalog::ReleaseAssetAdminSerializer.render_as_hash(asset(ctx.id)))
              end

              r.update "/assets/:id", summary: "Change an asset", body: X.release_asset_body, item: X.release_asset do |ctx|
                asset = asset(ctx.id)
                check_web_playable!(asset.release, ctx[:kind]) if ctx.key?(:kind)
                check_asset_path!(ctx, asset.release) if ctx.key?(:path)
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
          # announced (WarpEngine::Feeds::Forks::SoftwareFork), list (filtered by status or
          # software), get, and moderate (change the status).
          def forks(api)
            api.resource(:forks, label: "Forks") do |r|
              r.list "/forks", summary: "The forks other engines announced", item: X.software_fork,
                     filters: { status: S.enum(WarpEngine::Feeds::Forks::SoftwareFork::STATUSES), softwareId: S.integer },
                     sort: { createdAt: :created_at, checkedAt: :checked_at }, default_sort: "-createdAt" do |ctx|
                scope = WarpEngine::Feeds::Forks::SoftwareForkRepository.kept.includes(:software)
                scope = scope.where(status: ctx[:status]) if ctx[:status].present?
                scope = scope.where(software_id: ctx[:softwareId]) if ctx[:softwareId].present?
                ctx.list(scope, WarpEngine::Feeds::Forks::SoftwareForkAdminSerializer)
              end

              r.get "/forks/:id", summary: "One announced fork", item: X.software_fork do |ctx|
                ctx.ok(WarpEngine::Feeds::Forks::SoftwareForkAdminSerializer.render_as_hash(WarpEngine::Feeds::Forks::SoftwareForkRepository.find_kept(ctx.id)))
              end

              r.update "/forks/:id", permission: :moderate, summary: "Moderate an announced fork: visible lists it, hidden keeps it out",
                       body: X.software_fork_body, required: %i[status], item: X.software_fork do |ctx|
                fork = WarpEngine::Feeds::Forks::SoftwareForkRepository.find_kept(ctx.id)
                fork.assign_attributes(ctx.attributes)
                ctx.ok(WarpEngine::Feeds::Forks::SoftwareForkAdminSerializer.render_as_hash(ctx.save!(fork)))
              end

              r.delete "/forks/:id", summary: "Delete an announced fork (soft); a new announcement brings it back as pending" do |ctx|
                WarpEngine::Feeds::Forks::SoftwareForkRepository.find_kept(ctx.id).soft_delete!
                ctx.no_content
              end
            end
          end

          # Declares the +links+ resource on +api+: a software's links
          # (WarpEngine::Catalog::SoftwareLink), add, get, update, delete.
          def links(api)
            api.resource(:links, label: "Links", software: ->(ctx) { software_of(ctx) { WarpEngine::Catalog::SoftwareLinkRepository.find_kept(ctx.id) } }) do |r|
              r.action :get, "/softwares/:softwareId/links", name: :list,
                       summary: "The links of a software", item: X.software_link, many: true do |ctx|
                links = WarpEngine::Catalog::SoftwareRepository.find_kept(ctx[:softwareId]).links.order(:id)
                ctx.ok(WarpEngine::Catalog::SoftwareLinkAdminSerializer.render_as_hash(links))
              end

              r.create "/softwares/:softwareId/links", summary: "Add a link",
                       body: X.software_link_body, required: %i[url], item: X.software_link do |ctx|
                software = WarpEngine::Catalog::SoftwareRepository.find_kept(ctx[:softwareId])
                link = ctx.save!(WarpEngine::Catalog::SoftwareLink.new(ctx.attributes.merge("software" => software)))
                ctx.created(WarpEngine::Catalog::SoftwareLinkAdminSerializer.render_as_hash(link))
              end

              r.get "/links/:id", summary: "One link", item: X.software_link do |ctx|
                ctx.ok(WarpEngine::Catalog::SoftwareLinkAdminSerializer.render_as_hash(WarpEngine::Catalog::SoftwareLinkRepository.find_kept(ctx.id)))
              end

              r.update "/links/:id", summary: "Change a link", body: X.software_link_body, item: X.software_link do |ctx|
                link = WarpEngine::Catalog::SoftwareLinkRepository.find_kept(ctx.id)
                link.assign_attributes(ctx.attributes)
                ctx.ok(WarpEngine::Catalog::SoftwareLinkAdminSerializer.render_as_hash(ctx.save!(link)))
              end

              r.delete "/links/:id", summary: "Delete a link (soft)" do |ctx|
                WarpEngine::Catalog::SoftwareLinkRepository.find_kept(ctx.id).soft_delete!
                ctx.no_content
              end
            end
          end


          # Declares the +store_updates+ resource on +api+: the store links and
          # the release each has (WarpEngine::Catalog::StoreUpdateService),
          # the list and ticking one off or back.
          def store_updates(api)
            api.resource(:store_updates, label: "Store updates", software: ->(ctx) { WarpEngine::Catalog::SoftwareLinkRepository.find_kept(ctx.id).software if ctx.key?(:id) }) do |r|
              r.action :get, "/store_updates", name: :list, many: true, item: X.store_update,
                       summary: "The store links; only the due ones unless all=true",
                       query: { baseUrl: S.string("Only the links to the store with this base URL"), all: S.boolean("Also the updated ones") } do |ctx|
                rows = WarpEngine::Catalog::StoreUpdateService.new.rows(base_url: ctx[:baseUrl], all: ctx[:all].to_s == "true")
                ctx.ok(rows.map { |row| store_update_payload(row) })
              end

              r.action :post, "/links/:id/carried", name: :carry, permission: :update, item: X.store_update, body: X.store_update_carry_body,
                                                    required: %i[releaseId],
                                                    summary: "Tick a store link off: the release was carried to the store (409 when a newer one came out)" do |ctx|
                row = WarpEngine::Catalog::StoreUpdateService.new.carry!(link_id: ctx.id, release_id: ctx[:releaseId])
                ctx.ok(store_update_payload(row))
              rescue WarpEngine::Catalog::StoreUpdateService::NotLatest => e
                raise Error.conflict(e.message)
              end

              r.action :delete, "/links/:id/carried", name: :uncarry, permission: :update, item: X.store_update,
                                                      summary: "Take the tick back from a store link" do |ctx|
                ctx.ok(store_update_payload(WarpEngine::Catalog::StoreUpdateService.new.uncarry!(link_id: ctx.id)))
              end
            end
          end

          # Returns the +StoreUpdate+ payload of a WarpEngine::Catalog::StoreUpdateService::Row.
          def store_update_payload(row)
            link = row.link
            { linkId: link.id, softwareId: link.software_id, software: link.software.name, label: link.label.to_s, baseUrl: link.store_base_url.to_s, url: link.url.to_s,
              latestReleaseId: row.latest&.id, latestVersion: row.latest&.version,
              carriedReleaseId: row.carried&.id, carriedVersion: row.carried&.version, carriedAt: link.carried_at&.iso8601(3), updated: row.updated }
          end

          # Declares the +sources+ resource on +api+: the one source of a
          # software (WarpEngine::Catalog::SoftwareSource), get, set and delete. Setting
          # it brings a deleted source back; a new URL or ref clears the check.
          def sources(api)
            api.resource(:sources, label: "Sources", software: ->(ctx) { WarpEngine::Catalog::SoftwareRepository.find_kept(ctx[:softwareId]) }) do |r|
              r.get "/softwares/:softwareId/source", summary: "The source repository of a software (404 when it has none)",
                                                     item: X.software_source do |ctx|
                source = WarpEngine::Catalog::SoftwareRepository.find_kept(ctx[:softwareId]).source
                raise Error.not_found if source.nil?

                ctx.ok(WarpEngine::Catalog::SoftwareSourceAdminSerializer.render_as_hash(source))
              end

              r.action :put, "/softwares/:softwareId/source", name: :set, summary: "Set the source repository of a software",
                                                              body: X.software_source_body, required: %i[url], item: X.software_source do |ctx|
                source = WarpEngine::Catalog::SoftwareSourceRepository.for_software(WarpEngine::Catalog::SoftwareRepository.find_kept(ctx[:softwareId]))
                source.assign_attributes(ctx.attributes)
                ctx.ok(WarpEngine::Catalog::SoftwareSourceAdminSerializer.render_as_hash(ctx.save!(source)))
              end

              r.delete "/softwares/:softwareId/source", summary: "Delete the source repository of a software (soft)" do |ctx|
                source = WarpEngine::Catalog::SoftwareRepository.find_kept(ctx[:softwareId]).source
                raise Error.not_found if source.nil?

                source.soft_delete!
                ctx.no_content
              end
            end
          end

          # Declares the +software_images+ resource on +api+: a software's images, link a
          # library image, upload a new image (multipart), get, update, unlink.
          def software_images(api)
            api.resource(:software_images, label: "Software images", software: ->(ctx) { software_of(ctx) { WarpEngine::Catalog::SoftwareImageRepository.find(ctx.id) } }) do |r|
              r.action :get, "/softwares/:softwareId/images", name: :list, summary: "The images of a software, in order",
                       item: X.software_image, many: true do |ctx|
                images = WarpEngine::Catalog::SoftwareRepository.find_kept(ctx[:softwareId]).software_images
                ctx.ok(WarpEngine::Catalog::SoftwareImageAdminSerializer.render_as_hash(images))
              end

              r.create "/softwares/:softwareId/images", summary: "Link an image of the image library to a software",
                       body: X.software_image_body, required: %i[imageId], item: X.software_image do |ctx|
                unless WarpEngine::Catalog::Images.model.exists?(ctx[:imageId])
                  raise Error.new(422, "Validation failed", details: { imageId: [ "is not in the image library" ] })
                end
                ctx.created(WarpEngine::Catalog::SoftwareImageAdminSerializer.render_as_hash(add_image(ctx, ctx.attributes)))
              end

              r.create "/softwares/:softwareId/images/upload", name: :upload,
                       summary: "Upload a new image into the library and link it to a software",
                       body: X.software_image_upload_body, required: %i[file], item: X.software_image,
                       multipart: true do |ctx|
                upload = ctx[:file]
                raise Error.bad_request("file must be an uploaded file") unless upload.respond_to?(:original_filename)

                attributes = ctx.attributes("isDefault", "position").merge("file_upload" => upload)
                ctx.created(WarpEngine::Catalog::SoftwareImageAdminSerializer.render_as_hash(add_image(ctx, attributes)))
              end

              r.get "/software_images/:id", summary: "One software image", item: X.software_image do |ctx|
                ctx.ok(WarpEngine::Catalog::SoftwareImageAdminSerializer.render_as_hash(WarpEngine::Catalog::SoftwareImageRepository.find(ctx.id)))
              end

              r.update "/software_images/:id", summary: "Make an image the default, or move it",
                       body: S.object({ isDefault: S.boolean, position: S.integer(minimum: 0) }),
                       item: X.software_image do |ctx|
                image = WarpEngine::Catalog::SoftwareImageRepository.find(ctx.id)
                image.assign_attributes(ctx.attributes.merge("origin" => "local"))
                ctx.ok(WarpEngine::Catalog::SoftwareImageAdminSerializer.render_as_hash(ctx.save!(image)))
              end

              r.delete "/software_images/:id", summary: "Unlink an image from its software" do |ctx|
                WarpEngine::Catalog::SoftwareImageRepository.find(ctx.id).destroy!
                ctx.no_content
              end
            end
          end

          # Declares the +images+ resource on +api+: the host's image library
          # (WarpEngine::Catalog::Images): list, get, upload, rename, delete. Available
          # when the image adapter manages its library (Images.library?).
          def images(api)
            api.resource(:images, label: "Image library", condition: -> { WarpEngine::Catalog::Images.library? }) do |r|
              r.list "/images", summary: "The images of the library, by name", item: X.image,
                                filters: { q: S.string("Name contains") } do |ctx|
                ctx.list(WarpEngine::Catalog::Images.library(ctx[:q]), WarpEngine::Catalog::ImageAdminSerializer)
              end

              r.get "/images/:id", summary: "One image of the library", item: X.image do |ctx|
                ctx.ok(WarpEngine::Catalog::ImageAdminSerializer.render_as_hash(library_image(ctx.id)))
              end

              r.create "/images", summary: "Upload an image into the library", body: X.image_upload_body,
                                  required: %i[file], item: X.image, multipart: true do |ctx|
                upload = ctx[:file]
                raise Error.bad_request("file must be an uploaded file") unless upload.respond_to?(:original_filename)

                image = ctx.save!(WarpEngine::Catalog::Images.build_from_upload(upload))
                image = ctx.save!(WarpEngine::Catalog::Images.rename(image, ctx[:name].to_s.strip)) if ctx[:name].present?
                ctx.created(WarpEngine::Catalog::ImageAdminSerializer.render_as_hash(image))
              end

              r.update "/images/:id", summary: "Rename an image (its file keeps its name)", body: X.image_body,
                                      required: %i[name], item: X.image do |ctx|
                name = ctx[:name].to_s.strip
                raise Error.new(422, "Validation failed", details: { name: [ "can't be blank" ] }) if name.empty?

                image = WarpEngine::Catalog::Images.rename(library_image(ctx.id), name)
                ctx.ok(WarpEngine::Catalog::ImageAdminSerializer.render_as_hash(ctx.save!(image)))
              end

              r.delete "/images/:id", summary: "Delete an image and its file (409 while it is in use)" do |ctx|
                image = library_image(ctx.id)
                unless WarpEngine::Catalog::Images.delete(image)
                  raise Error.conflict(image.errors.full_messages.to_sentence.presence || "The image is in use")
                end

                ctx.no_content
              end
            end
          end

          # The image +id+ of the library, or Error.not_found.
          def library_image(id)
            WarpEngine::Catalog::Images.model.find_by(id: id) || raise(Error.not_found)
          end

          # Declares the +extras+ resource on +api+: read or replace (nested attributes)
          # what a WarpEngine::Feeds::AdditionalResource holds for a software. Available when the
          # host defines any for the API.
          def extras(api)
            association = -> { S.enum(WarpEngine::Feeds::AdditionalResource.api_for(:software).map(&:association)) }

            api.resource(:extras, label: "Additional resources", software: ->(ctx) { WarpEngine::Catalog::SoftwareRepository.find_kept(ctx[:softwareId]) },
                                  condition: -> { WarpEngine::Feeds::AdditionalResource.api_for(:software).any? }) do |r|
              r.get "/softwares/:softwareId/extras/:association", summary: "What a host-defined resource holds for a software",
                    item: X.extra, path_params: { association: association } do |ctx|
                software = WarpEngine::Catalog::SoftwareRepository.find_kept(ctx[:softwareId])
                ctx.ok(extra_payload(extra(ctx[:association]), software))
              end

              r.update "/softwares/:softwareId/extras/:association",
                       summary: "Replace what a host-defined resource holds for a software (nested attributes)",
                       body: S.object({ value: { description: "An object, or an array of objects when multiple; " \
                                                              "an entry with id and _destroy removes one" } }),
                       required: %i[value], item: X.extra, path_params: { association: association } do |ctx|
                software = WarpEngine::Catalog::SoftwareRepository.find_kept(ctx[:softwareId])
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
            data = WarpEngine::Catalog::SoftwareAdminSerializer.render_as_hash(software) #: Hash[Symbol, untyped]
            wanted = include.to_s.split(",").map(&:strip)
            unknown = wanted - INCLUDES
            raise Error.bad_request("Unknown include: #{unknown.join(', ')}") if unknown.any?

            if wanted.include?("releases")
              data[:releases] = WarpEngine::Catalog::ReleaseAdminSerializer.render_as_hash(software.releases.includes(:release_assets).order(created_at: :desc))
            end
            data[:images] = WarpEngine::Catalog::SoftwareImageAdminSerializer.render_as_hash(software.software_images) if wanted.include?("images")
            data[:links] = WarpEngine::Catalog::SoftwareLinkAdminSerializer.render_as_hash(software.links) if wanted.include?("links")
            if wanted.include?("extras")
              data[:extras] = WarpEngine::Feeds::AdditionalResource.api_for(:software).to_h do |e|
                [ e.association, e.value_for(software) ] #: [Symbol, untyped]
              end
            end
            data
          end

          # The API-enabled WarpEngine::Feeds::AdditionalResource of association +name+. Raises a 404 Error.
          def extra(name)
            WarpEngine::Feeds::AdditionalResource.api_for(:software).find { |e| e.association.to_s == name.to_s } ||
              raise(Error.not_found)
          end

          # The +Extra+ answer of +extra+ for +software+.
          def extra_payload(extra, software)
            { association: extra.association.to_s, multiple: extra.multiple ? true : false, value: extra.value_for(software) }
          end

          # Saves a WarpEngine::Catalog::SoftwareImage with +attributes+ for the software of
          # +ctx+, placed last unless a position is given. Raises a 422 Error when invalid.
          def add_image(ctx, attributes)
            software = WarpEngine::Catalog::SoftwareRepository.find_kept(ctx[:softwareId])
            attributes["position"] ||= software.software_images.maximum(:position).to_i + 1
            ctx.save!(WarpEngine::Catalog::SoftwareImage.new(attributes.merge("software" => software)))
          end

          # The kept software of the +softwareId+ path param of +ctx+, or without one
          # the software of the record the block returns.
          def software_of(ctx)
            return WarpEngine::Catalog::SoftwareRepository.find_kept(ctx[:softwareId]) if ctx.key?(:softwareId)

            yield.software
          end

          # Gives +software+ the owner of the +ownerId+ param of +ctx+ when it names
          # another one than it has. Raises a 403 Error without the +assign_owner+ right
          # and a 422 when there is no such person.
          def assign_owner(ctx, software)
            return if !ctx.key?(:ownerId) || ctx[:ownerId] == software.owner_id

            ctx.authorize!(:assign_owner, :softwares, software: software)
            owner = ctx[:ownerId] && Api.config.owner_class_name&.constantize&.find_by(id: ctx[:ownerId])
            raise Error.new(422, "Validation failed", details: { ownerId: [ "is nobody" ] }) if ctx[:ownerId] && owner.nil?

            software.owner = owner
          end

          # Raises a 403 Error when the caller of +ctx+ may change assets only on their
          # own software and the +path+ param is outside the folder of +release+
          # (WarpEngine::Catalog::ReleaseLayout): it could name any file of the store.
          def check_asset_path!(ctx, release)
            return if ctx.allows?(:update, :release_assets)

            return if WarpEngine::Catalog::ReleaseLayout.inside?(release.software&.name, release.version, ctx[:path])

            raise Error.forbidden("The path of an asset must be in the folder of its release")
          end

          # The +model+ record built from +attributes+: the soft-deleted one whose
          # +keys+ match, brought back (WarpEngine::SoftDeletable.revive), or a new one.
          def revived(model, attributes, *keys)
            model.revive(attributes.slice(*keys.map(&:to_s))).tap { |record| record.assign_attributes(attributes) }
          end

          # The release asset +attributes+ of a request body with an old kind name
          # read as its new one (WarpEngine::AssetKinds.canonical).
          def asset_attributes(attributes)
            attributes.key?("kind") ? attributes.merge("kind" => AssetKinds.canonical(attributes["kind"])) : attributes
          end

          # The kept WarpEngine::Catalog::Release +id+ of a kept software. Raises ActiveRecord::RecordNotFound.
          def release(id)
            WarpEngine::Catalog::ReleaseRepository.find_kept_of_kept_software(id)
          end

          # The kept WarpEngine::Catalog::ReleaseAsset +id+ whose release is reachable. Raises ActiveRecord::RecordNotFound.
          def asset(id)
            asset = WarpEngine::Catalog::ReleaseAssetRepository.find_kept(id)
            release(asset.release_id)
            asset
          end

          # Raises a 422 Error when +kind+ is +html+ and the platform of +release+ is download only.
          def check_web_playable!(release, kind)
            software = release.software
            platform = software && Platform.find(software.platform, app: software.app)
            return if kind.to_s != "html" || platform.nil? || platform.expected_kinds.include?("html")

            raise Error.new(422, "Validation failed",
                            details: { kind: [ "#{platform.label} releases cannot be web playable (download only)" ] })
          end

          # Returns the named tag filter of the +tag+ list filter
          # (<tt>origin:adaptation,content:none</tt>): tag key to value keys.
          def tag_filter(value)
            pairs = value.to_s.split(",").filter_map { |pair| pair.strip.split(":", 2) if pair.include?(":") }
            WarpEngine::Catalog::Tags.filter(pairs.group_by(&:first).transform_values { |list| list.map(&:last) })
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
