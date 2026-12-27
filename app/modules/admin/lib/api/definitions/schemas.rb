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
          class Named < Struct.new(:name, :schema); end

          # Short name of WarpEngine::Admin::Api::Schema.
          S = Schema

          module_function

          # A Named schema +name+ of an object with +properties+, by default all required.
          def named(name, properties, required: properties.keys)
            Named.new(name, S.object(properties, required: required))
          end

          # The nullable +createdAt+ and +updatedAt+ properties.
          def timestamps
            { createdAt: S.nullable(S.datetime), updatedAt: S.nullable(S.datetime) }
          end

          # A nullable string schema.
          def text = S.nullable(S.string)

          # The +Software+ schema, with the optional included lists of <tt>GET /softwares/:id</tt>.
          def software
            base = {
              id: S.id, name: S.string, title: S.string, author: text, desc: text, story: text,
              license: text, platform: S.enum(Platform.names),
              app: S.nullable(S.string("The platform variant (cli, gui); null for the platform's default")), status: text, category: text,
              highlighted: S.nullable(S.boolean), directoryName: text, product: text, ownerType: text, ownerId: S.nullable(S.integer),
              disabledKinds: S.array(S.string, "The asset kinds it turns off; web: the web play"),
              tags: S.object({}, description: "Named tags: tag key => value key", additional: S.string),
              forksAllowed: S.boolean, forkOfEngine: text, forkOfName: text, forkOfVersion: text, forkOfRepo: text, **timestamps
            }
            included = {
              releases:      S.array(S.ref("Release"), "With include=releases"),
              images:        S.array(S.ref("SoftwareImage"), "With include=images"),
              links:         S.array(S.ref("SoftwareLink"), "With include=links"),
              extras:        S.object({}, description: "With include=extras: one key per additional resource", additional: true)
            }
            named("Software", base.merge(included), required: base.keys)
          end

          # The body of creating or changing a software.
          def software_body
            S.object({
              name: S.string("Internal name, unique"), title: S.string, author: text, desc: text, story: text,
              license: text, platform: S.enum(Platform.names),
              app: S.nullable(S.string("The platform variant (cli, gui) of a platform that has them; null for the default")),
              status: S.nullable(S.string("A value of the status tag (see the vocabulary); unknown on a catalog without it")),
              category: S.nullable(S.string("A value of the category tag (see the vocabulary); null removes it")),
              highlighted: S.boolean,
              ownerId: S.nullable(S.integer("The person the software belongs to, by id; null for nobody. Needs the assign_owner right")),
              directoryName: S.nullable(S.string("File name on a directory (A-Z, 0-9, -); null uses the name")),
              product: S.nullable(S.string("The name of the main variant of the same program; null for the main variant or a program of its own")),
              disabledKinds: S.array(S.string, "The asset kinds it turns off: kinds the platform does not require, and web for the web play; [] turns them on"),
              tags: S.object({}, description: "Named tags to change: tag key => value key (a key of the vocabulary's tags), null removes the tag; tags not named are kept",
                                 additional: S.nullable(S.string)),
              forksAllowed: S.boolean("Whether the developer tools may offer a fork (needs a public source link)"),
              forkOfEngine: S.nullable(S.string("For a fork: the parent engine's base URL")),
              forkOfName: S.nullable(S.string("For a fork: the parent's name on its engine")),
              forkOfVersion: text, forkOfRepo: text
            })
          end

          # The +Release+ schema, with its assets.
          def release
            named("Release", { id: S.id, softwareId: S.integer, version: S.string, channel: S.enum(WarpEngine::Catalog::ReleaseChannel::ALL), commitSha: text,
                               notes: S.nullable(S.string("What changed in this version")), assets: S.array(S.ref("ReleaseAsset")), **timestamps })
          end

          # The body of a scaffold (<tt>POST /softwares/scaffold</tt>).
          def scaffold_body
            S.object({ name: S.string("Software and repository name: a-z, 0-9 and dashes"), title: S.string,
                       platform: S.enum(Platform.names),
                       app: S.nullable(S.string("The platform variant (cli, gui); the platform's default when missing")),
                       category: text, description: text, license: text,
                       forkOf: S.nullable(S.object({ engine: S.string("The parent engine's base URL"), name: S.string("The parent's name"),
                                                     version: text, repo: text }, required: %i[engine name])) })
          end

          # The +Scaffold+ schema, what a scaffold made.
          def scaffold
            named("Scaffold", { software: S.ref("Software"),
                                repository: S.object({ owner: S.string, name: S.string, htmlUrl: text, cloneUrl: text, sshUrl: text }),
                                ciRepositoryId: S.nullable(S.integer), warnings: S.array(S.string) })
          end

          # The body of creating or changing a release.
          def release_body = S.object({ version: S.string })

          # The +ReleaseAsset+ schema.
          def release_asset
            named("ReleaseAsset", { id: S.id, releaseId: S.integer, kind: S.enum(WarpEngine::Catalog::ReleaseAsset::KINDS),
                                    path: S.string, **timestamps })
          end

          # The body of creating or changing a release asset.
          def release_asset_body
            S.object({ kind: S.enum(WarpEngine::Catalog::ReleaseAsset::KINDS), path: S.string("Absolute path in the artifact store") })
          end

          # The +SoftwareLink+ schema.
          def software_link
            named("SoftwareLink", { id: S.id, softwareId: S.integer, label: S.string, url: S.string,
                                     store: S.boolean("The software's page in one of the external stores; worked out from the url"),
                                     baseUrl: S.nullable(S.string("The store's home; null for a plain link")),
                                     carriedReleaseId: S.nullable(S.integer("The release last carried to the store")),
                                     carriedAt: S.nullable(S.datetime), updated: S.boolean("The carried release is the latest stable one"),
                                     **timestamps })
          end

          # The +StoreUpdate+ schema: a store link with the latest stable release of its software and the one carried.
          def store_update
            named("StoreUpdate", { linkId: S.integer, softwareId: S.integer, software: S.string, label: S.string, baseUrl: S.string, url: S.string,
                                   latestReleaseId: S.integer, latestVersion: S.string,
                                   carriedReleaseId: S.nullable(S.integer), carriedVersion: S.nullable(S.string),
                                   carriedAt: S.nullable(S.datetime), updated: S.boolean })
          end

          # The body of ticking a store link off.
          def store_update_carry_body
            S.object({ releaseId: S.integer("The release carried to the store: the latest stable one, as seen") })
          end

          # The body of creating or changing a link.
          def software_link_body
            S.object({ label: S.string, url: S.string })
          end

          # The +SoftwareSource+ schema: the git repository a software is built from.
          def software_source
            named("SoftwareSource", { id: S.id, softwareId: S.integer, url: S.string, ref: text, public: S.nullable(S.boolean),
                                      verifiedAt: S.nullable(S.datetime), verifyError: text, **timestamps })
          end

          # The body of setting a source.
          def software_source_body
            S.object({ url: S.string("The git address: https://, ssh:// or user@host:path"),
                       ref: S.nullable(S.string("Branch or tag; null for the default branch")) })
          end

          # The +SoftwareFork+ schema: a fork another engine announced.
          def software_fork
            named("SoftwareFork", { id: S.id, softwareId: S.integer, softwareName: text, engineUrl: S.string, name: S.string,
                                    title: text, status: S.enum(WarpEngine::Feeds::Forks::SoftwareFork::STATUSES), checkedAt: S.nullable(S.datetime),
                                    lastError: text, **timestamps })
          end

          # The body of moderating a fork.
          def software_fork_body = S.object({ status: S.enum(WarpEngine::Feeds::Forks::SoftwareFork::STATUSES) })

          # The +SoftwareImage+ schema.
          def software_image
            named("SoftwareImage", { id: S.id, softwareId: S.integer, imageId: S.integer, isDefault: S.boolean,
                                     position: S.integer, origin: S.enum(WarpEngine::Catalog::SoftwareImage::ORIGINS, "Who set it: local or sync"),
                                     url: S.nullable(S.string), **timestamps })
          end

          # The body of linking a library image to a software.
          def software_image_body
            S.object({ imageId: S.integer("An image of the host's image library"), isDefault: S.boolean,
                       position: S.integer(minimum: 0) })
          end

          # The multipart body of uploading an image for a software.
          def software_image_upload_body
            S.object({ file: S.string("The image file", format: "binary"), isDefault: S.boolean,
                       position: S.integer(minimum: 0) })
          end

          # The +Image+ schema: an image of the host's library.
          def image
            named("Image", { id: S.id, name: text, contentType: text, url: text, available: S.boolean,
                             softwares: S.integer("How many softwares show it"), **timestamps })
          end

          # The body of renaming an image.
          def image_body
            S.object({ name: S.string("The new name (the file on disk keeps its own)") })
          end

          # The multipart body of uploading an image into the library.
          def image_upload_body
            S.object({ file: S.string("The image file", format: "binary"), name: S.string("Its name; default: the file's name") })
          end

          # The +PlatformLink+ schema.
          def platform_link
            named("PlatformLink", { id: S.id, platform: S.string, name: S.string, url: S.string,
                                    position: S.integer, **timestamps })
          end

          # The body of creating or changing a platform link.
          def platform_link_body
            S.object({ platform: S.enum(Platform.names), name: S.string, url: S.string,
                       position: S.integer(minimum: 0) })
          end

          # The +ClientConfig+ schema: what a host set for one of its store engines.
          def client_config
            named("ClientConfig", { id: S.id, client: S.string, softwareName: text, name: text, storeKey: text,
                                   subfolder: text,
                                   logoUrls: S.nullable(S.array(S.string)), pinnedVersion: text, **timestamps })
          end

          # The body of creating or changing a store engine record.
          def client_config_body
            S.object({ client: S.enum(Clients.keys), softwareName: text, name: text, storeKey: text,
                       subfolder: text,
                       logoUrls: S.nullable(S.array(S.string)), pinnedVersion: text })
          end

          # The +Audience+ schema: an audience and its rule, as the host's initializer sets it.
          def audience
            entries = ->(desc) { S.array(S.string, desc) }
            named("Audience", { key: S.enum(WarpEngine::Catalog::Audiences::KEYS),
                                allow: entries.call("tag:value entries a software must match"),
                                deny: entries.call("tag:value entries that keep a software out") })
          end

          # The +Download+ schema, one entry of the download log.
          def download
            named("Download", { id: S.id, filePath: S.string, releaseId: S.nullable(S.integer),
                                softwareId: S.nullable(S.integer), ipAddress: text, userAgent: text, referer: text,
                                feed: S.nullable(S.string("Key of the feed it came through; null for the catalog API")),
                                clientId: S.nullable(S.string("The caller's Client-Id header")),
                                **timestamps })
          end

          # The +DownloadSummary+ schema: downloads in total, today, this week and this month.
          def download_summary
            named("DownloadSummary", { total: S.integer, today: S.integer, week: S.integer, month: S.integer })
          end

          # The +FileDownloads+ schema: downloads of one file.
          def file_downloads
            named("FileDownloads", { filePath: S.string, downloads: S.integer, lastDownloadAt: S.nullable(S.datetime) })
          end

          # The +SoftwareDownloads+ schema: downloads of one software.
          def software_downloads
            named("SoftwareDownloads", { softwareId: S.integer, name: S.string, title: S.string, downloads: S.integer })
          end

          # The +SoftwareDownloadStats+ schema: downloads of one software by release and file.
          def software_download_stats
            named("SoftwareDownloadStats", {
              total:    S.integer,
              releases: S.array(S.object({ releaseId: S.integer, version: S.string, downloads: S.integer,
                                           files: S.array(S.ref("FileDownloads")) },
                                         required: %i[releaseId version downloads files]))
            })
          end

          # The +CiRepository+ schema, one CI repository.
          def ci_repository
            named("CiRepository", { id: S.id, repoId: S.integer, repoOwner: S.string, repoName: S.string,
                                    fullName: S.string, platform: S.string, active: S.boolean,
                                    softwareId: S.nullable(S.integer), lastPipelineStatus: text,
                                    lastPipelineAt: S.nullable(S.datetime), **timestamps })
          end

          # The body of changing a CI repository's platform or software.
          def ci_repository_body
            S.object({ platform: S.enum(Platform.names + [ Ci::Repository::UNKNOWN_PLATFORM ]),
                       softwareId: S.nullable(S.integer("One CI repository per software: taking one moves it here")) })
          end

          # The +PipelineRun+ schema, one run on the CI server.
          def pipeline_run
            named("PipelineRun", { number: S.integer, status: text, branch: text, message: text,
                                   createdAt: S.nullable(S.datetime), url: text, commit: text, event: text,
                                   ref: text })
          end

          # The +CiRepositorySync+ schema: the CI repositories a sync created, updated and deactivated.
          def ci_repository_sync
            named("CiRepositorySync", { created: S.array(S.ref("CiRepository")), updated: S.array(S.ref("CiRepository")),
                                        deactivated: S.array(S.ref("CiRepository")) })
          end

          # The +RuntimeVersion+ schema, one installed version of a runtime.
          def runtime_version
            named("RuntimeVersion", { id: S.id, name: S.string, version: S.string, source: S.enum(Platform::RuntimeVersion::SOURCES),
                                      path: S.string("Relative to the artifact store"), sizeBytes: S.integer,
                                      components: S.array(S.object({ kind: S.string, key: S.string })),
                                      releases: S.integer("Releases bound to it"), **timestamps })
          end

          # The body of installing a runtime.
          def runtime_install_body
            S.object({ name: S.string("A downloaded runtime"), version: S.nullable(S.string("Default: the chosen one")),
                       dryRun: S.boolean("Only report what would be fetched") }, required: [ :name ])
          end

          # The +RuntimeInstall+ schema: what an install did.
          def runtime_install
            named("RuntimeInstall", { name: S.string, version: S.string, fetched: S.array(S.string), kept: S.array(S.string),
                                      components: S.object({}, additional: true), dryRun: S.boolean })
          end

          # The +FileEntry+ schema, one file or directory of the artifact store.
          def file_entry
            named("FileEntry", { name: S.string, path: S.string, type: S.enum(%w[file directory]),
                                 size: S.nullable(S.integer), modifiedAt: S.nullable(S.datetime),
                                 downloads: S.nullable(S.integer) })
          end

          # The +FilePath+ schema: a path in the artifact store.
          def file_path
            named("FilePath", { path: S.string("Relative to the artifact store") })
          end

          # The +ApplicationToken+ schema; the plain token and CI sync only when issued.
          def application_token
            named("ApplicationToken", {
              id: S.id, name: S.string, tokenPrefix: S.string, ownerType: S.string, ownerId: S.integer,
              scopes: S.array(S.string), unrestricted: S.boolean, expiresAt: S.nullable(S.datetime),
              lastUsedAt: S.nullable(S.datetime), **timestamps,
              plainToken: S.string("Only in the answer that created it; never shown again"),
              sync: S.nullable(S.object({ synced: S.integer, failed: S.integer }, required: %i[synced failed]))
            }, required: %i[id name tokenPrefix ownerType ownerId scopes unrestricted expiresAt lastUsedAt createdAt updatedAt])
          end

          # The +SyncPeer+ schema, an engine (or place) this one syncs with.
          def sync_peer
            named("SyncPeer", { id: S.id, label: S.string, transport: S.enum(WarpEngine::Feeds::Sync::Transports.keys),
                                transportOptions: S.object({}, additional: true, description: "The transport's settings, e.g. host"),
                                secretPrefix: S.nullable(S.string("The first characters of the secret")),
                                outboundEnabled: S.boolean, inboundEnabled: S.boolean,
                                allowedChannels: S.array(S.enum(WarpEngine::Catalog::ReleaseChannel::ALL), "Narrows the outbound allowed_channels; empty: the global list"),
                                createdBy: S.nullable(S.object({ type: S.string, id: S.integer }, description: "Who paired it (sync_pairings)")),
                                inboundTokenPrefix: S.nullable(S.string("The token it pushes here with")),
                                lastSyncedAt: S.nullable(S.datetime), lastError: text, **timestamps })
          end

          # The body of adding or changing a sync peer.
          def sync_peer_body
            S.object({ label: S.string, transport: S.enum(WarpEngine::Feeds::Sync::Transports.keys, "Default: http"),
                       transportOptions: S.object({}, additional: true, description: "The transport's settings (http: host)"),
                       secret: S.string("The transport's secret (http: the token the other engine issued); write-only, empty keeps the stored one"),
                       outboundEnabled: S.boolean("Push our releases to it"), inboundEnabled: S.boolean("Accept its pushes"),
                       allowedChannels: S.array(S.enum(WarpEngine::Catalog::ReleaseChannel::ALL), "The channels pushed to it, within the outbound allowed_channels; empty: all of those") })
          end

          # The +LocalProvider+ schema: a provider (git server, CI) a local engine can run.
          def local_provider
            named("LocalProvider", { key: S.string, label: S.string, role: S.string, requires: S.array(S.string),
                                      description: S.string, state: S.enum(WarpEngine::Local::ProviderState::STATES + %w[unavailable]),
                                      message: text })
          end

          # The +LocalTask+ schema: a long task on the local providers.
          def local_task
            named("LocalTask", { id: S.id, kind: S.enum(WarpEngine::Local::Task::KINDS), target: S.string,
                                      state: S.enum(WarpEngine::Local::Task::STATES),
                                      steps: S.array(S.object({ at: S.string, text: S.string })),
                                      result: S.nullable(S.object({}, additional: true, description: "local_ci: pushUrl, remoteName, repoUrl, ciRepositoryId, warnings")),
                                      error: text, **timestamps })
          end

          # The +LocalCredentials+ schema: a provider's generated sign-in.
          def local_credentials
            named("LocalCredentials", { url: S.string, user: S.string, password: S.string })
          end

          # The +SyncPairing+ schema: a peer the caller paired, and its inbound
          # token when this answer issued one.
          def sync_pairing
            named("SyncPairing", { id: S.id, label: S.string, inboundTokenPrefix: S.nullable(S.string),
                                   plainToken: S.nullable(S.string("The new inbound token, in the answer that issued it only")),
                                   lastInboundAt: S.nullable(S.datetime), **timestamps })
          end

          # The +SyncInboundToken+ schema: a new inbound token, shown once.
          def sync_inbound_token
            named("SyncInboundToken", { tokenPrefix: S.string, plainToken: S.string("Shown in this answer only") })
          end

          # The +SyncStatus+ schema: one peer and direction of a software's sync state.
          def sync_status
            named("SyncStatus", { peerId: S.integer, peer: S.string, direction: S.enum(WarpEngine::Feeds::Sync::Event::DIRECTIONS),
                                  reason: S.nullable(S.string("Why the newest release would not go (outbound)")),
                                  event: { anyOf: [ S.ref("SyncEvent"), { type: "null" } ] } })
          end

          # The +SyncCheck+ schema: whether the other engine accepts the token.
          def sync_check
            named("SyncCheck", { ok: S.boolean, status: S.nullable(S.integer), version: text, message: S.string })
          end

          # The +SyncPush+ schema: the releases a run sends, to which servers, how
          # many pushes were queued (none on a dry run) and which releases were skipped.
          def sync_push
            named("SyncPush", { dryRun: S.boolean, queued: S.integer, peers: S.array(S.integer),
                                releases: S.array(S.object({ software: S.string, version: S.string }, required: %i[software version])),
                                skipped: S.array(S.string) })
          end

          # The body of a sync run (WarpEngine::Feeds::Sync::Criteria).
          def sync_run_body
            list = ->(description) { S.array(S.string, description) }
            S.object({
              all: S.boolean("Every allowed release, oldest first (a full sync); default: the newest of each software"),
              filtered: S.boolean("Apply the configured filters (default true); without them every software and kind goes"),
              channels: S.array(S.enum(WarpEngine::Catalog::ReleaseChannel::ALL), "Default: the configured allowed_channels"),
              softwares: list.call("Software names, * as a wildcard"), software: S.string("One software, by name"),
              platforms: list.call("Platform names"), categories: list.call("Category keys"), statuses: list.call("Status keys"),
              skipExisting: S.boolean("Leave out what the peer already has, asked when each push runs (default true)"),
              dryRun: S.boolean("Only answer what would go")
            })
          end

          # The +SyncEvent+ schema, one line of the sync log.
          def sync_event
            named("SyncEvent", {
              id: S.id, syncPeerId: S.nullable(S.integer), softwareId: S.nullable(S.integer), direction: S.enum(WarpEngine::Feeds::Sync::Event::DIRECTIONS),
              status: S.enum(WarpEngine::Feeds::Sync::Event::STATUSES), softwareName: text, platform: text, version: text,
              releaseId: S.nullable(S.integer), step: text, httpStatus: S.nullable(S.integer), message: text,
              filesCount: S.nullable(S.integer), bytes: S.nullable(S.integer), durationMs: S.nullable(S.integer),
              attempt: S.nullable(S.integer), tokenPrefix: text, **timestamps
            })
          end

          # The body of issuing or changing an application token.
          def application_token_body
            S.object({
              name: S.string, ownerId: S.integer("Defaults to the caller's owner"),
              scopes: S.array(S.string, "Admin scopes no wider than the caller's own"),
              unrestricted: S.boolean("Only an unrestricted caller may ask"),
              expiresAt: S.nullable(S.datetime("Not later than the caller's own expiry"))
            })
          end

          # The +DeviceGrant+ schema, one device sign-in.
          def device_grant
            named("DeviceGrant", {
              id: S.id, userCode: S.string, clientName: text, state: S.enum(%w[pending approved denied expired]),
              subjectType: text, subjectId: S.nullable(S.integer), applicationTokenId: S.nullable(S.integer),
              approvedAt: S.nullable(S.datetime), deniedAt: S.nullable(S.datetime), expiresAt: S.datetime, **timestamps
            })
          end

          # The +Principal+ schema answered by <tt>GET /me</tt>.
          def principal
            named("Principal", {
              label: text, ownerType: text, ownerId: S.nullable(S.integer), scopes: S.array(S.string),
              unrestricted: S.boolean, tokenPrefix: text, expiresAt: S.nullable(S.datetime),
              resources: S.array(S.string, "The resources this caller may use here"),
              roles: S.nullable(S.array(S.string, "The caller's roles; null when the engine has no access control")),
              permissions: S.nullable(S.object({}, description: "What the roles allow: resource => action => all or own (only the caller's own software)",
                                                   additional: S.object({}, additional: S.enum(%w[all own])))),
              readOnly: S.boolean, mcp: S.boolean
            })
          end

          # The +Extra+ schema: what a host-defined additional resource holds for a software.
          def extra
            named("Extra", { association: S.string, multiple: S.boolean,
                             value: { description: "An object, or an array of objects when multiple" } })
          end

          # The +Feed+ schema: one configured feed.
          def feed
            named("Feed", { key: S.string, type: S.string, platforms: S.array(S.string, "Empty for every platform"),
                              description: S.string, audience: S.enum(%w[public trusted]),
                              capabilities: S.array(S.enum(WarpEngine::Feeds::CAPABILITIES), "In this order"),
                              enabled: S.boolean("Whether it is on"), static: S.boolean("It writes files"),
                              dynamic: S.boolean("It answers requests"),
                              details: { type: "object", description: "The rest of the descriptor GET /api/service lists" } })
          end

          # The +FeedDelivery+ schema: one line of a pushing feed's delivery log (WarpEngine::Feeds::Delivery).
          def feed_delivery
            named("FeedDelivery", { id: S.id, feed: S.string, direction: S.enum(%w[outbound inbound]),
                                    recipient: S.nullable(S.string), subject: S.nullable(S.string),
                                    status: S.enum(WarpEngine::Feeds::Delivery::STATUSES), code: S.nullable(S.integer),
                                    message: S.nullable(S.string), attempts: S.integer, createdAt: S.nullable(S.datetime) })
          end

          # The +FeedPublishRow+ schema: one title of a publishing feed and its state.
          def feed_publish_row
            named("FeedPublishRow", { softwareId: S.integer, name: S.string, title: S.nullable(S.string),
                                      version: S.nullable(S.string("The newest stable release, what a publish sends")),
                                      publishedVersion: S.nullable(S.string("What is up at the partner")),
                                      remoteUrl: S.nullable(S.string), remoteStatus: S.nullable(S.string),
                                      publishedAt: S.nullable(S.datetime), pendingId: S.nullable(S.integer("A pending line waiting for the admin")),
                                      pendingEvent: S.nullable(S.string), state: S.enum(WarpEngine::Feeds::PublishingService::STATES),
                                      reason: S.nullable(S.string("Why it cannot go out")) })
          end

          # The +FeedPublishOutcome+ schema: whether one title was queued.
          def feed_publish_outcome
            named("FeedPublishOutcome", { name: S.string, queued: S.boolean, reason: S.nullable(S.string) })
          end

          # The body of a manual publish.
          def feed_publish_body = S.object({ names: S.array(S.string, "Software names") })

          # The +FeedMetadata+ schema: a feed's metadata of one software.
          def feed_metadata
            any = { type: "object", additionalProperties: true }
            named("FeedMetadata", { feed: S.string, name: S.string, schema: any.merge(description: "The fields and the mapped ones"),
                                    own: any.merge(description: "The feed's own values"), mapped: any.merge(description: "From the catalog"),
                                    data: any.merge(description: "What a send carries"), problems: S.array(S.string) })
          end

          # The body of setting a feed's own metadata of a software.
          def feed_metadata_body = S.object({ data: { type: "object", additionalProperties: true, description: "The own values, replacing the saved ones" } })

          # The +FeedCheck+ schema: what one feed offers and leaves out.
          def feed_check
            named("FeedCheck", {
              key: S.string, type: S.string, selection: S.boolean("False for the catalog API, which decides per caller"),
              items: S.array(S.object({ softwareId: S.integer, name: S.string, title: S.string, version: S.string, kind: S.string },
                                      required: %i[softwareId name title version kind])),
              skipped: S.array(S.object({ softwareId: S.integer, name: S.string, reason: S.string },
                                        required: %i[softwareId name reason]))
            })
          end

          # The +ApActor+ schema: a fediverse actor of this engine.
          def ap_actor
            named("ApActor", { id: S.id, kind: S.enum(WarpEngine::Feeds::ActivityPub::Actor::KINDS), softwareId: S.nullable(S.integer),
                               softwareName: text, handle: S.string("The name of @name@domain"), address: S.string("@name@domain"),
                               url: S.string("The actor's ActivityPub address"), enabled: S.boolean,
                               followersCount: S.integer, notesCount: S.integer, **timestamps })
          end

          # The body of changing an actor.
          def ap_actor_body
            S.object({ handle: S.string("A new handle; followers are told with an Update"), enabled: S.boolean("Off: no posts, follows are rejected") })
          end

          # The +ApFollower+ schema: a remote account following an actor.
          def ap_follower
            named("ApFollower", { id: S.id, actorId: S.integer, actorUri: S.string, inbox: S.string, sharedInbox: text,
                                  domain: S.string, **timestamps })
          end

          # The +ApNote+ schema: the post of a release.
          def ap_note
            named("ApNote", { id: S.id, actorId: S.integer, releaseId: S.integer, softwareName: text, version: text,
                              url: S.string, publishedAt: S.datetime, delivered: S.boolean("False for a backfilled post"),
                              likesCount: S.integer, announcesCount: S.integer, deletedAt: S.nullable(S.datetime), **timestamps })
          end

          # The +ApDelivery+ schema: one activity sent to one inbox.
          def ap_delivery
            named("ApDelivery", { id: S.id, actorId: S.nullable(S.integer), activityType: S.string, activityUri: text,
                                  inbox: S.string, status: S.enum(WarpEngine::Feeds::ActivityPub::DeliveryStatus::STATUSES), httpStatus: S.nullable(S.integer),
                                  message: text, attempts: S.integer, deliveredAt: S.nullable(S.datetime), **timestamps })
          end

          # The +ApBlockedDomain+ schema.
          def ap_blocked_domain
            named("ApBlockedDomain", { id: S.id, domain: S.string, reason: text, **timestamps })
          end

          # The body of blocking a domain.
          def ap_blocked_domain_body = S.object({ domain: S.string("e.g. spam.example; its subdomains too"), reason: S.string })

          # The +ApBackfill+ schema: what a backfill did or would do.
          def ap_backfill
            named("ApBackfill", { dryRun: S.boolean, actors: S.array(S.string, "Softwares that got an actor"),
                                  notes: S.array(S.string, "\"name version\" of every post written, not sent") })
          end

          # The +ApRemoteFollow+ schema: another engine this one follows.
          def ap_remote_follow
            named("ApRemoteFollow", { id: S.id, actorUri: S.string, handle: text, engineUrl: text,
                                      status: S.enum(WarpEngine::Feeds::ActivityPub::RemoteFollow::STATUSES), lastError: text,
                                      releasesCount: S.integer, **timestamps })
          end

          # The body of following another engine.
          def ap_remote_follow_body
            S.object({ target: S.string("The other engine's catalog actor: a handle (catalog@games.example) or its address") })
          end

          # The +ApRemoteRelease+ schema: a release another engine posted.
          def ap_remote_release
            named("ApRemoteRelease", { id: S.id, followId: S.integer, objectUri: S.string, softwareName: S.string, title: text,
                                       version: S.string, channel: text, platform: text, pageUrl: text, playUrl: text,
                                       imageUrl: text, notes: text, assets: S.object({}, additional: true),
                                       publishedAt: S.nullable(S.datetime), hidden: S.boolean, **timestamps })
          end

          # The body of moderating a remote release.
          def ap_remote_release_body = S.object({ hidden: S.boolean("Hidden: left out of /api/remote_releases") })

          # Every Named component schema.
          def all
            [ software, release, release_asset, software_link, store_update, software_source, software_fork, software_image, image, platform_link, client_config, audience,
              download, download_summary, file_downloads, software_downloads,
              software_download_stats, feed, feed_check, feed_delivery, feed_publish_row, feed_publish_outcome, feed_metadata, ci_repository, pipeline_run, ci_repository_sync, file_entry, file_path,
              runtime_version, runtime_install, application_token, device_grant, principal, extra, scaffold,
              local_provider, local_task, local_credentials, sync_peer, sync_pairing, sync_inbound_token, sync_status, sync_check, sync_push, sync_event,
              ap_actor, ap_follower, ap_note, ap_delivery, ap_blocked_domain, ap_backfill, ap_remote_follow, ap_remote_release ]
          end
        end
      end
    end
  end
end
