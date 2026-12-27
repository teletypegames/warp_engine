module WarpEngine
  module Admin
    module Api
      module Definitions
        # The ActivityPub resources (WarpEngine::Feeds::ActivityPub): the actors and
        # their followers, the posts, the delivery log, the blocked domains,
        # and the engines this one follows with their releases. Answered with
        # 409 while ActivityPub is off.
        module ActivityPub
          # Short name of WarpEngine::Admin::Api::Schema.
          S = Schema
          # Short name of Definitions::Schemas.
          X = Schemas

          # The options of every resource here: available only while ActivityPub is on.
          OPTIONS = { condition: -> { WarpEngine::Feeds::ActivityPub.enabled? },
                      unavailable: { status: 409, message: "ActivityPub is off here" } }.freeze

          module_function

          # Declares the ActivityPub resources on +api+.
          def define(api)
            actors(api)
            notes(api)
            deliveries(api)
            blocked_domains(api)
            remote_follows(api)
            remote_releases(api)
          end

          # Declares the +ap_actors+ resource on +api+: list, get, change (handle,
          # on/off; followers get an +Update+), its followers (list, remove one)
          # and the backfill (WarpEngine::Feeds::ActivityPub::CatalogService#backfill).
          def actors(api)
            api.resource(:ap_actors, label: "Fediverse actors", **OPTIONS) do |r|
              r.list "/ap_actors", summary: "The fediverse actors of the catalog", item: X.ap_actor,
                     filters: { kind: S.enum(WarpEngine::Feeds::ActivityPub::Actor::KINDS), enabled: S.boolean },
                     sort: { handle: :handle, createdAt: :created_at } do |ctx|
                ctx.list(WarpEngine::Feeds::ActivityPub::ActorRepository.listing(ctx.attributes(:kind, :enabled)),
                         WarpEngine::Feeds::ActivityPub::ActorAdminSerializer)
              end

              r.get "/ap_actors/:id", summary: "One fediverse actor", item: X.ap_actor do |ctx|
                ctx.ok(WarpEngine::Feeds::ActivityPub::ActorAdminSerializer.render_as_hash(WarpEngine::Feeds::ActivityPub::ActorRepository.find_kept!(ctx.id)))
              end

              r.update "/ap_actors/:id", summary: "Change the handle of an actor or turn it off; its followers get an Update",
                                        body: X.ap_actor_body, item: X.ap_actor do |ctx|
                actor = WarpEngine::Feeds::ActivityPub::ActorRepository.find_kept!(ctx.id)
                WarpEngine::Feeds::ActivityPub::CatalogService.new.change_actor(actor, ctx.attributes)
                ctx.ok(WarpEngine::Feeds::ActivityPub::ActorAdminSerializer.render_as_hash(actor))
              rescue ActiveRecord::RecordInvalid => e
                raise Error.invalid(e.record)
              end

              r.action :get, "/ap_actors/:id/followers", name: :followers, many: true,
                       summary: "The followers of an actor (newest 500)", item: X.ap_follower do |ctx|
                actor = WarpEngine::Feeds::ActivityPub::ActorRepository.find_kept!(ctx.id)
                ctx.ok(WarpEngine::Feeds::ActivityPub::FollowerAdminSerializer.render_as_hash(WarpEngine::Feeds::ActivityPub::FollowerRepository.newest_of(actor, limit: 500)))
              end

              r.action :delete, "/ap_followers/:id", name: :remove_follower, permission: :update,
                       summary: "Remove a follower (it may follow again; block its domain to stop it)" do |ctx|
                WarpEngine::Feeds::ActivityPub::FollowerRepository.find(ctx.id).delete
                ctx.no_content
              end

              r.action :post, "/ap_actors/backfill", name: :backfill, permission: :update, item: X.ap_backfill,
                       summary: "Give every eligible software an actor and write the posts of its releases, without sending them",
                       body: S.object({ dryRun: S.boolean("Only list what it would do") }) do |ctx|
                dry_run = ctx[:dryRun] == true
                result = WarpEngine::Feeds::ActivityPub::CatalogService.new.backfill(dry_run: dry_run)
                ctx.ok({ dryRun: dry_run, actors: result.actors, notes: result.notes })
              end
            end
          end

          # Declares the read-only +ap_notes+ resource on +api+: the posts, newest first.
          def notes(api)
            api.resource(:ap_notes, label: "Fediverse posts", **OPTIONS) do |r|
              r.list "/ap_notes", summary: "The posts of the actors, newest first", item: X.ap_note,
                     filters: { actorId: S.integer, delivered: S.boolean },
                     sort: { publishedAt: :published_at, likesCount: :likes_count }, default_sort: "-publishedAt" do |ctx|
                ctx.list(WarpEngine::Feeds::ActivityPub::NoteRepository.listing(ctx.attributes(:actorId, :delivered)),
                         WarpEngine::Feeds::ActivityPub::NoteAdminSerializer)
              end

              r.get "/ap_notes/:id", summary: "One post", item: X.ap_note do |ctx|
                ctx.ok(WarpEngine::Feeds::ActivityPub::NoteAdminSerializer.render_as_hash(WarpEngine::Feeds::ActivityPub::NoteRepository.find(ctx.id)))
              end
            end
          end

          # Declares the +ap_deliveries+ resource on +api+: the delivery log, and sending one again.
          def deliveries(api)
            api.resource(:ap_deliveries, label: "Fediverse deliveries", **OPTIONS) do |r|
              r.list "/ap_deliveries", summary: "The delivery log, newest first", item: X.ap_delivery,
                     filters: { status: S.enum(WarpEngine::Feeds::ActivityPub::DeliveryStatus::STATUSES), actorId: S.integer, activityType: S.string },
                     sort: { createdAt: :created_at }, default_sort: "-createdAt" do |ctx|
                ctx.list(WarpEngine::Feeds::ActivityPub::DeliveryRepository.listing(ctx.attributes(:status, :actorId, :activityType)),
                         WarpEngine::Feeds::ActivityPub::DeliveryAdminSerializer)
              end

              r.get "/ap_deliveries/:id", summary: "One delivery", item: X.ap_delivery do |ctx|
                ctx.ok(WarpEngine::Feeds::ActivityPub::DeliveryAdminSerializer.render_as_hash(WarpEngine::Feeds::ActivityPub::DeliveryRepository.find(ctx.id)))
              end

              r.action :post, "/ap_deliveries/:id/retry", name: :retry, permission: :retry, item: X.ap_delivery,
                       summary: "Send a delivery again" do |ctx|
                delivery = WarpEngine::Feeds::ActivityPub::CatalogService.new.retry_delivery(WarpEngine::Feeds::ActivityPub::DeliveryRepository.find(ctx.id))
                ctx.ok(WarpEngine::Feeds::ActivityPub::DeliveryAdminSerializer.render_as_hash(delivery))
              end
            end
          end

          # Declares the +ap_blocked_domains+ resource on +api+: list, block
          # (drops the followers from there), unblock.
          def blocked_domains(api)
            api.resource(:ap_blocked_domains, label: "Blocked fediverse domains", **OPTIONS) do |r|
              r.list "/ap_blocked_domains", summary: "The blocked domains (besides the configured ones)", item: X.ap_blocked_domain,
                     sort: { domain: :value, createdAt: :created_at } do |ctx|
                ctx.list(WarpEngine::Feeds::ActivityPub::BlockedDomainRepository.listing, WarpEngine::Feeds::ActivityPub::BlockedDomainAdminSerializer)
              end

              r.create "/ap_blocked_domains", summary: "Block a domain: its follows are refused, its followers dropped",
                                             body: X.ap_blocked_domain_body, required: %i[domain], item: X.ap_blocked_domain do |ctx|
                record = WarpEngine::Feeds::ActivityPub::CatalogService.new.block_domain(domain: ctx[:domain], reason: ctx[:reason])
                ctx.created(WarpEngine::Feeds::ActivityPub::BlockedDomainAdminSerializer.render_as_hash(record))
              rescue ActiveRecord::RecordInvalid => e
                raise Error.invalid(e.record)
              end

              r.delete "/ap_blocked_domains/:id", summary: "Unblock a domain" do |ctx|
                WarpEngine::Feeds::ActivityPub::BlockedDomainRepository.find(ctx.id).destroy!
                ctx.no_content
              end
            end
          end

          # Declares the +ap_remote_follows+ resource on +api+: the engines this
          # one follows; follow one (WarpEngine::Feeds::ActivityPub::RemoteService#follow),
          # stop following (its releases go too).
          def remote_follows(api)
            api.resource(:ap_remote_follows, label: "Followed engines", **OPTIONS) do |r|
              r.list "/ap_remote_follows", summary: "The engines this one follows", item: X.ap_remote_follow,
                     filters: { status: S.enum(WarpEngine::Feeds::ActivityPub::RemoteFollow::STATUSES) }, sort: { createdAt: :created_at } do |ctx|
                ctx.list(WarpEngine::Feeds::ActivityPub::RemoteFollowRepository.listing(ctx.attributes(:status)),
                         WarpEngine::Feeds::ActivityPub::RemoteFollowAdminSerializer)
              end

              r.get "/ap_remote_follows/:id", summary: "One followed engine", item: X.ap_remote_follow do |ctx|
                ctx.ok(WarpEngine::Feeds::ActivityPub::RemoteFollowAdminSerializer.render_as_hash(WarpEngine::Feeds::ActivityPub::RemoteFollowRepository.find_kept!(ctx.id)))
              end

              r.create "/ap_remote_follows", summary: "Follow another engine's catalog actor; pending until it accepts",
                                            body: X.ap_remote_follow_body, required: %i[target], item: X.ap_remote_follow do |ctx|
                follow = WarpEngine::Feeds::ActivityPub::RemoteService.new.follow(ctx[:target])
                ctx.created(WarpEngine::Feeds::ActivityPub::RemoteFollowAdminSerializer.render_as_hash(follow))
              rescue WarpEngine::Feeds::ActivityPub::RemoteService::NotAnEngine, WarpEngine::Feeds::ActivityPub::Http::Failed => e
                raise Error.new(422, e.message)
              end

              r.delete "/ap_remote_follows/:id", summary: "Stop following an engine; its releases go too" do |ctx|
                WarpEngine::Feeds::ActivityPub::RemoteService.new.unfollow(WarpEngine::Feeds::ActivityPub::RemoteFollowRepository.find_kept!(ctx.id))
                ctx.no_content
              end
            end
          end

          # Declares the +ap_remote_releases+ resource on +api+: the releases the
          # followed engines posted; hide one, delete one.
          def remote_releases(api)
            api.resource(:ap_remote_releases, label: "Releases of followed engines", **OPTIONS) do |r|
              r.list "/ap_remote_releases", summary: "The releases the followed engines posted, newest first", item: X.ap_remote_release,
                     filters: { followId: S.integer, hidden: S.boolean, software: S.string("Software name") },
                     sort: { publishedAt: :published_at }, default_sort: "-publishedAt" do |ctx|
                ctx.list(WarpEngine::Feeds::ActivityPub::RemoteReleaseRepository.listing(ctx.attributes(:followId, :hidden, :software)),
                         WarpEngine::Feeds::ActivityPub::RemoteReleaseAdminSerializer)
              end

              r.update "/ap_remote_releases/:id", summary: "Hide a release of a followed engine, or show it again",
                                                 body: X.ap_remote_release_body, required: %i[hidden], item: X.ap_remote_release do |ctx|
                record = WarpEngine::Feeds::ActivityPub::RemoteReleaseRepository.find_kept!(ctx.id)
                record.assign_attributes(ctx.attributes)
                ctx.ok(WarpEngine::Feeds::ActivityPub::RemoteReleaseAdminSerializer.render_as_hash(ctx.save!(record)))
              end

              r.delete "/ap_remote_releases/:id", summary: "Delete a release of a followed engine (soft); a new post brings it back" do |ctx|
                WarpEngine::Feeds::ActivityPub::RemoteReleaseRepository.find_kept!(ctx.id).soft_delete!
                ctx.no_content
              end
            end
          end
        end
      end
    end
  end
end
