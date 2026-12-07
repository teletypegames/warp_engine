module WarpEngine
  module Admin
    module Api
      # The declarations of the Admin API resources. Each module's +define+ takes a
      # Registry::Builder and declares its resources and operations; Registry lists
      # the modules.
      module Definitions
        # The named component schemas of the Admin API answers and the request body
        # schemas. Each method builds a fresh schema; the named ones are listed by #all
        # and land in the OpenAPI components.
        module Schemas
          # A component schema: its +name+ and the +schema+ hash.
          Named = Struct.new(:name, :schema)

          # Short name of AdminApi::Schema.
          S = WarpEngine::Admin::Api::Schema

          module_function

          # A Named schema +name+ of an object with +properties+, by default all required.
          def named(name, properties, required: properties.keys)
            WarpEngine::Admin::Api::Definitions::Schemas::Named.new(name, WarpEngine::Admin::Api::Definitions::Schemas::S.object(properties, required: required))
          end

          # The nullable +createdAt+ and +updatedAt+ properties.
          def timestamps
            { createdAt: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.datetime), updatedAt: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.datetime) }
          end

          # A nullable string schema.
          def text = WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string)

          # The +Software+ schema, with the optional included lists of <tt>GET /softwares/:id</tt>.
          def software
            base = {
              id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, name: WarpEngine::Admin::Api::Definitions::Schemas::S.string, title: WarpEngine::Admin::Api::Definitions::Schemas::S.string, author: text, desc: text, story: text,
              license: text, platform: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Platform.names),
              app: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string("The platform variant (cli, gui); null for the platform's default")), status: text, category: text,
              highlighted: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.boolean), directoryName: text, ownerType: text, ownerId: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer),
              disabledKinds: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.string, "The asset kinds it turns off; web: the web play"),
              forksAllowed: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean, forkOfEngine: text, forkOfName: text, forkOfVersion: text, forkOfRepo: text, **timestamps
            }
            included = {
              releases:      WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.ref("Release"), "With include=releases"),
              images:        WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.ref("SoftwareImage"), "With include=images"),
              links:         WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.ref("SoftwareLink"), "With include=links"),
              extras:        WarpEngine::Admin::Api::Definitions::Schemas::S.object({}, description: "With include=extras: one key per additional resource", additional: true)
            }
            named("Software", base.merge(included), required: base.keys)
          end

          # The body of creating or changing a software.
          def software_body
            WarpEngine::Admin::Api::Definitions::Schemas::S.object({
              name: WarpEngine::Admin::Api::Definitions::Schemas::S.string("Internal name, unique"), title: WarpEngine::Admin::Api::Definitions::Schemas::S.string, author: text, desc: text, story: text,
              license: text, platform: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Platform.names),
              app: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string("The platform variant (cli, gui) of a platform that has them; null for the default")),
              status: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string("A key from software_statuses")),
              category: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string("A key from software_categories; a new word is registered for review")),
              highlighted: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean,
              directoryName: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string("File name on a directory (A-Z, 0-9, -); null uses the name")),
              disabledKinds: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.string, "The asset kinds it turns off: kinds the platform does not require, and web for the web play; [] turns them on"),
              forksAllowed: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean("Whether the developer tools may offer a fork (needs a public source link)"),
              forkOfEngine: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string("For a fork: the parent engine's base URL")),
              forkOfName: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string("For a fork: the parent's name on its engine")),
              forkOfVersion: text, forkOfRepo: text
            })
          end

          # The +Release+ schema, with its assets.
          def release
            named("Release", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, softwareId: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, version: WarpEngine::Admin::Api::Definitions::Schemas::S.string, channel: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Catalog::ReleaseChannel::ALL), commitSha: text,
                               notes: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string("What changed in this version")), assets: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.ref("ReleaseAsset")), **timestamps })
          end

          # The body of a scaffold (<tt>POST /softwares/scaffold</tt>).
          def scaffold_body
            WarpEngine::Admin::Api::Definitions::Schemas::S.object({ name: WarpEngine::Admin::Api::Definitions::Schemas::S.string("Software and repository name: a-z, 0-9 and dashes"), title: WarpEngine::Admin::Api::Definitions::Schemas::S.string,
                       platform: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Platform.names),
                       app: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string("The platform variant (cli, gui); the platform's default when missing")),
                       category: text, description: text, license: text,
                       forkOf: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.object({ engine: WarpEngine::Admin::Api::Definitions::Schemas::S.string("The parent engine's base URL"), name: WarpEngine::Admin::Api::Definitions::Schemas::S.string("The parent's name"),
                                                     version: text, repo: text }, required: %i[engine name])) })
          end

          # The +Scaffold+ schema, what a scaffold made.
          def scaffold
            named("Scaffold", { software: WarpEngine::Admin::Api::Definitions::Schemas::S.ref("Software"),
                                repository: WarpEngine::Admin::Api::Definitions::Schemas::S.object({ owner: WarpEngine::Admin::Api::Definitions::Schemas::S.string, name: WarpEngine::Admin::Api::Definitions::Schemas::S.string, htmlUrl: text, cloneUrl: text, sshUrl: text }),
                                ciRepositoryId: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer), warnings: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.string) })
          end

          # The body of creating or changing a release.
          def release_body = WarpEngine::Admin::Api::Definitions::Schemas::S.object({ version: WarpEngine::Admin::Api::Definitions::Schemas::S.string })

          # The +ReleaseAsset+ schema.
          def release_asset
            named("ReleaseAsset", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, releaseId: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, kind: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Catalog::ReleaseAsset::KINDS),
                                    path: WarpEngine::Admin::Api::Definitions::Schemas::S.string, **timestamps })
          end

          # The body of creating or changing a release asset.
          def release_asset_body
            WarpEngine::Admin::Api::Definitions::Schemas::S.object({ kind: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Catalog::ReleaseAsset::KINDS), path: WarpEngine::Admin::Api::Definitions::Schemas::S.string("Absolute path in the artifact store") })
          end

          # The +SoftwareLink+ schema.
          def software_link
            named("SoftwareLink", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, softwareId: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, label: WarpEngine::Admin::Api::Definitions::Schemas::S.string, url: WarpEngine::Admin::Api::Definitions::Schemas::S.string, **timestamps })
          end

          # The body of creating or changing a link.
          def software_link_body = WarpEngine::Admin::Api::Definitions::Schemas::S.object({ label: WarpEngine::Admin::Api::Definitions::Schemas::S.string, url: WarpEngine::Admin::Api::Definitions::Schemas::S.string })

          # The +SoftwareSource+ schema: the git repository a software is built from.
          def software_source
            named("SoftwareSource", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, softwareId: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, url: WarpEngine::Admin::Api::Definitions::Schemas::S.string, ref: text, public: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.boolean),
                                      verifiedAt: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.datetime), verifyError: text, **timestamps })
          end

          # The body of setting a source.
          def software_source_body
            WarpEngine::Admin::Api::Definitions::Schemas::S.object({ url: WarpEngine::Admin::Api::Definitions::Schemas::S.string("The git address: https://, ssh:// or user@host:path"),
                       ref: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string("Branch or tag; null for the default branch")) })
          end

          # The +SoftwareFork+ schema: a fork another engine announced.
          def software_fork
            named("SoftwareFork", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, softwareId: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, softwareName: text, engineUrl: WarpEngine::Admin::Api::Definitions::Schemas::S.string, name: WarpEngine::Admin::Api::Definitions::Schemas::S.string,
                                    title: text, status: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Forks::SoftwareFork::STATUSES), checkedAt: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.datetime),
                                    lastError: text, **timestamps })
          end

          # The body of moderating a fork.
          def software_fork_body = WarpEngine::Admin::Api::Definitions::Schemas::S.object({ status: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Forks::SoftwareFork::STATUSES) })

          # The +SoftwareImage+ schema.
          def software_image
            named("SoftwareImage", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, softwareId: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, imageId: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, isDefault: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean,
                                     position: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, origin: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Catalog::SoftwareImage::ORIGINS, "Who set it: local or sync"),
                                     url: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string), **timestamps })
          end

          # The body of linking a library image to a software.
          def software_image_body
            WarpEngine::Admin::Api::Definitions::Schemas::S.object({ imageId: WarpEngine::Admin::Api::Definitions::Schemas::S.integer("An image of the host's image library"), isDefault: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean,
                       position: WarpEngine::Admin::Api::Definitions::Schemas::S.integer(minimum: 0) })
          end

          # The multipart body of uploading an image for a software.
          def software_image_upload_body
            WarpEngine::Admin::Api::Definitions::Schemas::S.object({ file: WarpEngine::Admin::Api::Definitions::Schemas::S.string("The image file", format: "binary"), isDefault: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean,
                       position: WarpEngine::Admin::Api::Definitions::Schemas::S.integer(minimum: 0) })
          end

          # The +PlatformLink+ schema.
          def platform_link
            named("PlatformLink", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, platform: WarpEngine::Admin::Api::Definitions::Schemas::S.string, name: WarpEngine::Admin::Api::Definitions::Schemas::S.string, url: WarpEngine::Admin::Api::Definitions::Schemas::S.string,
                                    position: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, **timestamps })
          end

          # The body of creating or changing a platform link.
          def platform_link_body
            WarpEngine::Admin::Api::Definitions::Schemas::S.object({ platform: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Platform.names), name: WarpEngine::Admin::Api::Definitions::Schemas::S.string, url: WarpEngine::Admin::Api::Definitions::Schemas::S.string,
                       position: WarpEngine::Admin::Api::Definitions::Schemas::S.integer(minimum: 0) })
          end

          # The +ClientConfig+ schema: what a host set for one of its store engines.
          def client_config
            named("ClientConfig", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, client: WarpEngine::Admin::Api::Definitions::Schemas::S.string, softwareName: text, name: text, storeKey: text,
                                   subfolder: text, statuses: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.string)),
                                   logoUrls: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.string)), pinnedVersion: text, **timestamps })
          end

          # The body of creating or changing a store engine record.
          def client_config_body
            WarpEngine::Admin::Api::Definitions::Schemas::S.object({ client: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Clients.keys), softwareName: text, name: text, storeKey: text,
                       subfolder: text, statuses: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.string)),
                       logoUrls: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.string)), pinnedVersion: text })
          end

          # The +SoftwareStatus+ schema.
          def software_status
            named("SoftwareStatus", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, key: WarpEngine::Admin::Api::Definitions::Schemas::S.string, label: WarpEngine::Admin::Api::Definitions::Schemas::S.string, position: WarpEngine::Admin::Api::Definitions::Schemas::S.integer,
                                      defaultVisible: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean, badge: text, softwareCount: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, **timestamps })
          end

          # The body of creating or changing a software status.
          def software_status_body
            WarpEngine::Admin::Api::Definitions::Schemas::S.object({ key: WarpEngine::Admin::Api::Definitions::Schemas::S.string(pattern: "^[a-z0-9_-]+$"), label: WarpEngine::Admin::Api::Definitions::Schemas::S.string, position: WarpEngine::Admin::Api::Definitions::Schemas::S.integer,
                       defaultVisible: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean, badge: text })
          end

          # The +SoftwareCategory+ schema.
          def software_category
            named("SoftwareCategory", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, key: WarpEngine::Admin::Api::Definitions::Schemas::S.string, label: WarpEngine::Admin::Api::Definitions::Schemas::S.string, position: WarpEngine::Admin::Api::Definitions::Schemas::S.integer,
                                        needsReview: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean, softwareCount: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, **timestamps })
          end

          # The body of creating or changing a software category.
          def software_category_body
            WarpEngine::Admin::Api::Definitions::Schemas::S.object({ key: WarpEngine::Admin::Api::Definitions::Schemas::S.string, label: WarpEngine::Admin::Api::Definitions::Schemas::S.string, position: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, needsReview: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean })
          end

          # The +Download+ schema, one entry of the download log.
          def download
            named("Download", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, filePath: WarpEngine::Admin::Api::Definitions::Schemas::S.string, releaseId: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer),
                                softwareId: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer), ipAddress: text, userAgent: text, referer: text,
                                feed: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string("Key of the feed it came through; null for the catalog API")),
                                clientId: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string("The caller's Client-Id header")),
                                **timestamps })
          end

          # The +DownloadSummary+ schema: downloads in total, today, this week and this month.
          def download_summary
            named("DownloadSummary", { total: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, today: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, week: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, month: WarpEngine::Admin::Api::Definitions::Schemas::S.integer })
          end

          # The +FileDownloads+ schema: downloads of one file.
          def file_downloads
            named("FileDownloads", { filePath: WarpEngine::Admin::Api::Definitions::Schemas::S.string, downloads: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, lastDownloadAt: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.datetime) })
          end

          # The +SoftwareDownloads+ schema: downloads of one software.
          def software_downloads
            named("SoftwareDownloads", { softwareId: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, name: WarpEngine::Admin::Api::Definitions::Schemas::S.string, title: WarpEngine::Admin::Api::Definitions::Schemas::S.string, downloads: WarpEngine::Admin::Api::Definitions::Schemas::S.integer })
          end

          # The +SoftwareDownloadStats+ schema: downloads of one software by release and file.
          def software_download_stats
            named("SoftwareDownloadStats", {
              total:    WarpEngine::Admin::Api::Definitions::Schemas::S.integer,
              releases: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.object({ releaseId: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, version: WarpEngine::Admin::Api::Definitions::Schemas::S.string, downloads: WarpEngine::Admin::Api::Definitions::Schemas::S.integer,
                                           files: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.ref("FileDownloads")) },
                                         required: %i[releaseId version downloads files]))
            })
          end

          # The +CiRepository+ schema, one CI repository.
          def ci_repository
            named("CiRepository", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, repoId: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, repoOwner: WarpEngine::Admin::Api::Definitions::Schemas::S.string, repoName: WarpEngine::Admin::Api::Definitions::Schemas::S.string,
                                    fullName: WarpEngine::Admin::Api::Definitions::Schemas::S.string, platform: WarpEngine::Admin::Api::Definitions::Schemas::S.string, active: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean,
                                    softwareId: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer), lastPipelineStatus: text,
                                    lastPipelineAt: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.datetime), **timestamps })
          end

          # The body of changing a CI repository's platform or software.
          def ci_repository_body
            WarpEngine::Admin::Api::Definitions::Schemas::S.object({ platform: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Platform.names + [ WarpEngine::Ci::Repository::UNKNOWN_PLATFORM ]),
                       softwareId: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer("One CI repository per software: taking one moves it here")) })
          end

          # The +PipelineRun+ schema, one run on the CI server.
          def pipeline_run
            named("PipelineRun", { number: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, status: text, branch: text, message: text,
                                   createdAt: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.datetime), url: text, commit: text, event: text,
                                   ref: text })
          end

          # The +CiRepositorySync+ schema: the CI repositories a sync created, updated and deactivated.
          def ci_repository_sync
            named("CiRepositorySync", { created: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.ref("CiRepository")), updated: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.ref("CiRepository")),
                                        deactivated: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.ref("CiRepository")) })
          end

          # The +RuntimeVersion+ schema, one installed version of a runtime.
          def runtime_version
            named("RuntimeVersion", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, name: WarpEngine::Admin::Api::Definitions::Schemas::S.string, version: WarpEngine::Admin::Api::Definitions::Schemas::S.string, source: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Platform::RuntimeVersion::SOURCES),
                                      path: WarpEngine::Admin::Api::Definitions::Schemas::S.string("Relative to the artifact store"), sizeBytes: WarpEngine::Admin::Api::Definitions::Schemas::S.integer,
                                      components: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.object({ kind: WarpEngine::Admin::Api::Definitions::Schemas::S.string, key: WarpEngine::Admin::Api::Definitions::Schemas::S.string })),
                                      releases: WarpEngine::Admin::Api::Definitions::Schemas::S.integer("Releases bound to it"), **timestamps })
          end

          # The body of installing a runtime.
          def runtime_install_body
            WarpEngine::Admin::Api::Definitions::Schemas::S.object({ name: WarpEngine::Admin::Api::Definitions::Schemas::S.string("A downloaded runtime"), version: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string("Default: the chosen one")),
                       dryRun: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean("Only report what would be fetched") }, required: [ :name ])
          end

          # The +RuntimeInstall+ schema: what an install did.
          def runtime_install
            named("RuntimeInstall", { name: WarpEngine::Admin::Api::Definitions::Schemas::S.string, version: WarpEngine::Admin::Api::Definitions::Schemas::S.string, fetched: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.string), kept: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.string),
                                      components: WarpEngine::Admin::Api::Definitions::Schemas::S.object({}, additional: true), dryRun: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean })
          end

          # The +FileEntry+ schema, one file or directory of the artifact store.
          def file_entry
            named("FileEntry", { name: WarpEngine::Admin::Api::Definitions::Schemas::S.string, path: WarpEngine::Admin::Api::Definitions::Schemas::S.string, type: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(%w[file directory]),
                                 size: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer), modifiedAt: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.datetime),
                                 downloads: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer) })
          end

          # The +FilePath+ schema: a path in the artifact store.
          def file_path
            named("FilePath", { path: WarpEngine::Admin::Api::Definitions::Schemas::S.string("Relative to the artifact store") })
          end

          # The +ApplicationToken+ schema; the plain token and CI sync only when issued.
          def application_token
            named("ApplicationToken", {
              id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, name: WarpEngine::Admin::Api::Definitions::Schemas::S.string, tokenPrefix: WarpEngine::Admin::Api::Definitions::Schemas::S.string, ownerType: WarpEngine::Admin::Api::Definitions::Schemas::S.string, ownerId: WarpEngine::Admin::Api::Definitions::Schemas::S.integer,
              scopes: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.string), unrestricted: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean, expiresAt: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.datetime),
              lastUsedAt: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.datetime), **timestamps,
              plainToken: WarpEngine::Admin::Api::Definitions::Schemas::S.string("Only in the answer that created it; never shown again"),
              sync: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.object({ synced: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, failed: WarpEngine::Admin::Api::Definitions::Schemas::S.integer }, required: %i[synced failed]))
            }, required: %i[id name tokenPrefix ownerType ownerId scopes unrestricted expiresAt lastUsedAt createdAt updatedAt])
          end

          # The +SyncPeer+ schema, an engine (or place) this one syncs with.
          def sync_peer
            named("SyncPeer", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, label: WarpEngine::Admin::Api::Definitions::Schemas::S.string, transport: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Sync::Transports.keys),
                                transportOptions: WarpEngine::Admin::Api::Definitions::Schemas::S.object({}, additional: true, description: "The transport's settings, e.g. host"),
                                secretPrefix: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string("The first characters of the secret")),
                                outboundEnabled: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean, inboundEnabled: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean,
                                allowedChannels: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Catalog::ReleaseChannel::ALL), "Narrows the outbound allowed_channels; empty: the global list"),
                                createdBy: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.object({ type: WarpEngine::Admin::Api::Definitions::Schemas::S.string, id: WarpEngine::Admin::Api::Definitions::Schemas::S.integer }, description: "Who paired it (sync_pairings)")),
                                inboundTokenPrefix: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string("The token it pushes here with")),
                                lastSyncedAt: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.datetime), lastError: text, **timestamps })
          end

          # The body of adding or changing a sync peer.
          def sync_peer_body
            WarpEngine::Admin::Api::Definitions::Schemas::S.object({ label: WarpEngine::Admin::Api::Definitions::Schemas::S.string, transport: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Sync::Transports.keys, "Default: http"),
                       transportOptions: WarpEngine::Admin::Api::Definitions::Schemas::S.object({}, additional: true, description: "The transport's settings (http: host)"),
                       secret: WarpEngine::Admin::Api::Definitions::Schemas::S.string("The transport's secret (http: the token the other engine issued); write-only, empty keeps the stored one"),
                       outboundEnabled: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean("Push our releases to it"), inboundEnabled: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean("Accept its pushes"),
                       allowedChannels: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Catalog::ReleaseChannel::ALL), "The channels pushed to it, within the outbound allowed_channels; empty: all of those") })
          end

          # The +LocalProvider+ schema: a provider (git server, CI) a local engine can run.
          def local_provider
            named("LocalProvider", { key: WarpEngine::Admin::Api::Definitions::Schemas::S.string, label: WarpEngine::Admin::Api::Definitions::Schemas::S.string, role: WarpEngine::Admin::Api::Definitions::Schemas::S.string, requires: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.string),
                                      description: WarpEngine::Admin::Api::Definitions::Schemas::S.string, state: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Local::ProviderState::STATES + %w[unavailable]),
                                      message: text })
          end

          # The +LocalTask+ schema: a long task on the local providers.
          def local_task
            named("LocalTask", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, kind: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Local::Task::KINDS), target: WarpEngine::Admin::Api::Definitions::Schemas::S.string,
                                      state: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Local::Task::STATES),
                                      steps: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.object({ at: WarpEngine::Admin::Api::Definitions::Schemas::S.string, text: WarpEngine::Admin::Api::Definitions::Schemas::S.string })),
                                      result: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.object({}, additional: true, description: "local_ci: pushUrl, remoteName, repoUrl, ciRepositoryId, warnings")),
                                      error: text, **timestamps })
          end

          # The +LocalCredentials+ schema: a provider's generated sign-in.
          def local_credentials
            named("LocalCredentials", { url: WarpEngine::Admin::Api::Definitions::Schemas::S.string, user: WarpEngine::Admin::Api::Definitions::Schemas::S.string, password: WarpEngine::Admin::Api::Definitions::Schemas::S.string })
          end

          # The +SyncPairing+ schema: a peer the caller paired, and its inbound
          # token when this answer issued one.
          def sync_pairing
            named("SyncPairing", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, label: WarpEngine::Admin::Api::Definitions::Schemas::S.string, inboundTokenPrefix: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string),
                                   plainToken: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string("The new inbound token, in the answer that issued it only")),
                                   lastInboundAt: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.datetime), **timestamps })
          end

          # The +SyncInboundToken+ schema: a new inbound token, shown once.
          def sync_inbound_token
            named("SyncInboundToken", { tokenPrefix: WarpEngine::Admin::Api::Definitions::Schemas::S.string, plainToken: WarpEngine::Admin::Api::Definitions::Schemas::S.string("Shown in this answer only") })
          end

          # The +SyncStatus+ schema: one peer and direction of a software's sync state.
          def sync_status
            named("SyncStatus", { peerId: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, peer: WarpEngine::Admin::Api::Definitions::Schemas::S.string, direction: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Sync::Event::DIRECTIONS),
                                  reason: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string("Why the newest release would not go (outbound)")),
                                  event: { anyOf: [ WarpEngine::Admin::Api::Definitions::Schemas::S.ref("SyncEvent"), { type: "null" } ] } })
          end

          # The +SyncCheck+ schema: whether the other engine accepts the token.
          def sync_check
            named("SyncCheck", { ok: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean, status: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer), version: text, message: WarpEngine::Admin::Api::Definitions::Schemas::S.string })
          end

          # The +SyncPush+ schema: the releases a run sends, to which servers, how
          # many pushes were queued (none on a dry run) and which releases were skipped.
          def sync_push
            named("SyncPush", { dryRun: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean, queued: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, peers: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.integer),
                                releases: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.object({ software: WarpEngine::Admin::Api::Definitions::Schemas::S.string, version: WarpEngine::Admin::Api::Definitions::Schemas::S.string }, required: %i[software version])),
                                skipped: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.string) })
          end

          # The body of a sync run (WarpEngine::Sync::Criteria).
          def sync_run_body
            list = ->(description) { WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.string, description) }
            WarpEngine::Admin::Api::Definitions::Schemas::S.object({
              all: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean("Every allowed release, oldest first (a full sync); default: the newest of each software"),
              filtered: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean("Apply the configured filters (default true); without them every software and kind goes"),
              channels: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Catalog::ReleaseChannel::ALL), "Default: the configured allowed_channels"),
              softwares: list.call("Software names, * as a wildcard"), software: WarpEngine::Admin::Api::Definitions::Schemas::S.string("One software, by name"),
              platforms: list.call("Platform names"), categories: list.call("Category keys"), statuses: list.call("Status keys"),
              skipExisting: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean("Leave out what the peer already has, asked when each push runs (default true)"),
              dryRun: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean("Only answer what would go")
            })
          end

          # The +SyncEvent+ schema, one line of the sync log.
          def sync_event
            named("SyncEvent", {
              id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, syncPeerId: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer), softwareId: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer), direction: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Sync::Event::DIRECTIONS),
              status: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Sync::Event::STATUSES), softwareName: text, platform: text, version: text,
              releaseId: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer), step: text, httpStatus: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer), message: text,
              filesCount: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer), bytes: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer), durationMs: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer),
              attempt: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer), tokenPrefix: text, **timestamps
            })
          end

          # The body of issuing or changing an application token.
          def application_token_body
            WarpEngine::Admin::Api::Definitions::Schemas::S.object({
              name: WarpEngine::Admin::Api::Definitions::Schemas::S.string, ownerId: WarpEngine::Admin::Api::Definitions::Schemas::S.integer("Defaults to the caller's owner"),
              scopes: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.string, "Admin scopes no wider than the caller's own"),
              unrestricted: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean("Only an unrestricted caller may ask"),
              expiresAt: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.datetime("Not later than the caller's own expiry"))
            })
          end

          # The +DeviceGrant+ schema, one device sign-in.
          def device_grant
            named("DeviceGrant", {
              id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, userCode: WarpEngine::Admin::Api::Definitions::Schemas::S.string, clientName: text, state: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(%w[pending approved denied expired]),
              subjectType: text, subjectId: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer), applicationTokenId: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer),
              approvedAt: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.datetime), deniedAt: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.datetime), expiresAt: WarpEngine::Admin::Api::Definitions::Schemas::S.datetime, **timestamps
            })
          end

          # The +Principal+ schema answered by <tt>GET /me</tt>.
          def principal
            named("Principal", {
              label: text, ownerType: text, ownerId: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer), scopes: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.string),
              unrestricted: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean, tokenPrefix: text, expiresAt: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.datetime),
              resources: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.string, "The resources this caller may use here"),
              readOnly: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean, mcp: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean
            })
          end

          # The +Extra+ schema: what a host-defined additional resource holds for a software.
          def extra
            named("Extra", { association: WarpEngine::Admin::Api::Definitions::Schemas::S.string, multiple: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean,
                             value: { description: "An object, or an array of objects when multiple" } })
          end

          # The +Feed+ schema: one configured feed.
          def feed
            named("Feed", { key: WarpEngine::Admin::Api::Definitions::Schemas::S.string, type: WarpEngine::Admin::Api::Definitions::Schemas::S.string, platforms: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.string, "Empty for every platform"),
                              description: WarpEngine::Admin::Api::Definitions::Schemas::S.string, audience: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(%w[public trusted]),
                              capabilities: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Feeds::CAPABILITIES), "In this order"),
                              enabled: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean("Whether it is on"), static: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean("It writes files"),
                              dynamic: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean("It answers requests"),
                              details: { type: "object", description: "The rest of the descriptor GET /api/service lists" } })
          end

          # The +FeedDelivery+ schema: one line of a pushing feed's delivery log (WarpEngine::Feeds::Delivery).
          def feed_delivery
            named("FeedDelivery", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, feed: WarpEngine::Admin::Api::Definitions::Schemas::S.string, direction: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(%w[outbound inbound]),
                                    recipient: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string), subject: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string),
                                    status: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::Feeds::Delivery::STATUSES), code: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer),
                                    message: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.string), attempts: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, createdAt: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.datetime) })
          end

          # The +FeedCheck+ schema: what one feed offers and leaves out.
          def feed_check
            named("FeedCheck", {
              key: WarpEngine::Admin::Api::Definitions::Schemas::S.string, type: WarpEngine::Admin::Api::Definitions::Schemas::S.string, selection: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean("False for the catalog API, which decides per caller"),
              items: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.object({ softwareId: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, name: WarpEngine::Admin::Api::Definitions::Schemas::S.string, title: WarpEngine::Admin::Api::Definitions::Schemas::S.string, version: WarpEngine::Admin::Api::Definitions::Schemas::S.string, kind: WarpEngine::Admin::Api::Definitions::Schemas::S.string },
                                      required: %i[softwareId name title version kind])),
              skipped: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.object({ softwareId: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, name: WarpEngine::Admin::Api::Definitions::Schemas::S.string, reason: WarpEngine::Admin::Api::Definitions::Schemas::S.string },
                                        required: %i[softwareId name reason]))
            })
          end

          # The +ApActor+ schema: a fediverse actor of this engine.
          def ap_actor
            named("ApActor", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, kind: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::ActivityPub::Actor::KINDS), softwareId: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer),
                               softwareName: text, handle: WarpEngine::Admin::Api::Definitions::Schemas::S.string("The name of @name@domain"), address: WarpEngine::Admin::Api::Definitions::Schemas::S.string("@name@domain"),
                               url: WarpEngine::Admin::Api::Definitions::Schemas::S.string("The actor's ActivityPub address"), enabled: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean,
                               followersCount: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, notesCount: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, **timestamps })
          end

          # The body of changing an actor.
          def ap_actor_body
            WarpEngine::Admin::Api::Definitions::Schemas::S.object({ handle: WarpEngine::Admin::Api::Definitions::Schemas::S.string("A new handle; followers are told with an Update"), enabled: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean("Off: no posts, follows are rejected") })
          end

          # The +ApFollower+ schema: a remote account following an actor.
          def ap_follower
            named("ApFollower", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, actorId: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, actorUri: WarpEngine::Admin::Api::Definitions::Schemas::S.string, inbox: WarpEngine::Admin::Api::Definitions::Schemas::S.string, sharedInbox: text,
                                  domain: WarpEngine::Admin::Api::Definitions::Schemas::S.string, **timestamps })
          end

          # The +ApNote+ schema: the post of a release.
          def ap_note
            named("ApNote", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, actorId: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, releaseId: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, softwareName: text, version: text,
                              url: WarpEngine::Admin::Api::Definitions::Schemas::S.string, publishedAt: WarpEngine::Admin::Api::Definitions::Schemas::S.datetime, delivered: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean("False for a backfilled post"),
                              likesCount: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, announcesCount: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, deletedAt: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.datetime), **timestamps })
          end

          # The +ApDelivery+ schema: one activity sent to one inbox.
          def ap_delivery
            named("ApDelivery", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, actorId: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer), activityType: WarpEngine::Admin::Api::Definitions::Schemas::S.string, activityUri: text,
                                  inbox: WarpEngine::Admin::Api::Definitions::Schemas::S.string, status: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::ActivityPub::Delivery::STATUSES), httpStatus: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.integer),
                                  message: text, attempts: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, deliveredAt: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.datetime), **timestamps })
          end

          # The +ApBlockedDomain+ schema.
          def ap_blocked_domain
            named("ApBlockedDomain", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, domain: WarpEngine::Admin::Api::Definitions::Schemas::S.string, reason: text, **timestamps })
          end

          # The body of blocking a domain.
          def ap_blocked_domain_body = WarpEngine::Admin::Api::Definitions::Schemas::S.object({ domain: WarpEngine::Admin::Api::Definitions::Schemas::S.string("e.g. spam.example; its subdomains too"), reason: WarpEngine::Admin::Api::Definitions::Schemas::S.string })

          # The +ApBackfill+ schema: what a backfill did or would do.
          def ap_backfill
            named("ApBackfill", { dryRun: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean, actors: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.string, "Softwares that got an actor"),
                                  notes: WarpEngine::Admin::Api::Definitions::Schemas::S.array(WarpEngine::Admin::Api::Definitions::Schemas::S.string, "\"name version\" of every post written, not sent") })
          end

          # The +ApRemoteFollow+ schema: another engine this one follows.
          def ap_remote_follow
            named("ApRemoteFollow", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, actorUri: WarpEngine::Admin::Api::Definitions::Schemas::S.string, handle: text, engineUrl: text,
                                      status: WarpEngine::Admin::Api::Definitions::Schemas::S.enum(WarpEngine::ActivityPub::RemoteFollow::STATUSES), lastError: text,
                                      releasesCount: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, **timestamps })
          end

          # The body of following another engine.
          def ap_remote_follow_body
            WarpEngine::Admin::Api::Definitions::Schemas::S.object({ target: WarpEngine::Admin::Api::Definitions::Schemas::S.string("The other engine's catalog actor: a handle (catalog@games.example) or its address") })
          end

          # The +ApRemoteRelease+ schema: a release another engine posted.
          def ap_remote_release
            named("ApRemoteRelease", { id: WarpEngine::Admin::Api::Definitions::Schemas::S.id, followId: WarpEngine::Admin::Api::Definitions::Schemas::S.integer, objectUri: WarpEngine::Admin::Api::Definitions::Schemas::S.string, softwareName: WarpEngine::Admin::Api::Definitions::Schemas::S.string, title: text,
                                       version: WarpEngine::Admin::Api::Definitions::Schemas::S.string, channel: text, platform: text, pageUrl: text, playUrl: text,
                                       imageUrl: text, notes: text, assets: WarpEngine::Admin::Api::Definitions::Schemas::S.object({}, additional: true),
                                       publishedAt: WarpEngine::Admin::Api::Definitions::Schemas::S.nullable(WarpEngine::Admin::Api::Definitions::Schemas::S.datetime), hidden: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean, **timestamps })
          end

          # The body of moderating a remote release.
          def ap_remote_release_body = WarpEngine::Admin::Api::Definitions::Schemas::S.object({ hidden: WarpEngine::Admin::Api::Definitions::Schemas::S.boolean("Hidden: left out of /api/remote_releases") })

          # Every Named component schema.
          def all
            [ software, release, release_asset, software_link, software_source, software_fork, software_image, platform_link, client_config, software_status,
              software_category, download, download_summary, file_downloads, software_downloads,
              software_download_stats, feed, feed_check, feed_delivery, ci_repository, pipeline_run, ci_repository_sync, file_entry, file_path,
              runtime_version, runtime_install, application_token, device_grant, principal, extra, scaffold,
              local_provider, local_task, local_credentials, sync_peer, sync_pairing, sync_inbound_token, sync_status, sync_check, sync_push, sync_event,
              ap_actor, ap_follower, ap_note, ap_delivery, ap_blocked_domain, ap_backfill, ap_remote_follow, ap_remote_release ]
          end
        end
      end
    end
  end
end
