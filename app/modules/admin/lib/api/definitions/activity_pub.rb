module WarpEngine
  module Admin
    module Api
      module Definitions
        # The ActivityPub resources (WarpEngine::ActivityPub): the actors and
        # their followers, the posts, the delivery log, the blocked domains,
        # and the engines this one follows with their releases. Answered with
        # 409 while ActivityPub is off.
        module ActivityPub
          # Short name of AdminApi::Schema.
          S = WarpEngine::Admin::Api::Schema
          # Short name of Definitions::Schemas.
          X = WarpEngine::Admin::Api::Definitions::Schemas

          # The options of every resource here: available only while ActivityPub is on.
          OPTIONS = { condition: -> { WarpEngine::ActivityPub.enabled? },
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
          # and the backfill (WarpEngine::ActivityPub::CatalogService#backfill).
          def actors(api)
            api.resource(:ap_actors, label: "Fediverse actors", **WarpEngine::Admin::Api::Definitions::ActivityPub::OPTIONS) do |r|
              r.list "/ap_actors", summary: "The fediverse actors of the catalog", item: WarpEngine::Admin::Api::Definitions::ActivityPub::X.ap_actor,
                     filters: { kind: WarpEngine::Admin::Api::Definitions::ActivityPub::S.enum(WarpEngine::ActivityPub::Actor::KINDS), enabled: WarpEngine::Admin::Api::Definitions::ActivityPub::S.boolean },
                     sort: { handle: :handle, createdAt: :created_at } do |ctx|
                scope = WarpEngine::ActivityPub::Actor.kept.includes(:software)
                scope = scope.where(kind: ctx[:kind]) if ctx[:kind].present?
                scope = scope.where(enabled: ctx[:enabled]) if ctx.key?(:enabled)
                ctx.list(scope, WarpEngine::ActivityPub::ActorAdminSerializer)
              end

              r.get "/ap_actors/:id", summary: "One fediverse actor", item: WarpEngine::Admin::Api::Definitions::ActivityPub::X.ap_actor do |ctx|
                ctx.ok(WarpEngine::ActivityPub::ActorAdminSerializer.render_as_hash(WarpEngine::ActivityPub::Actor.kept.find(ctx.id)))
              end

              r.update "/ap_actors/:id", summary: "Change the handle of an actor or turn it off; its followers get an Update",
                                        body: WarpEngine::Admin::Api::Definitions::ActivityPub::X.ap_actor_body, item: WarpEngine::Admin::Api::Definitions::ActivityPub::X.ap_actor do |ctx|
                actor = WarpEngine::ActivityPub::Actor.kept.find(ctx.id)
                WarpEngine::ActivityPub::CatalogService.new.change_actor(actor, ctx.attributes)
                ctx.ok(WarpEngine::ActivityPub::ActorAdminSerializer.render_as_hash(actor))
              rescue ActiveRecord::RecordInvalid => e
                raise WarpEngine::Admin::Api::Error.invalid(e.record)
              end

              r.action :get, "/ap_actors/:id/followers", name: :followers, many: true,
                       summary: "The followers of an actor (newest 500)", item: WarpEngine::Admin::Api::Definitions::ActivityPub::X.ap_follower do |ctx|
                actor = WarpEngine::ActivityPub::Actor.kept.find(ctx.id)
                ctx.ok(WarpEngine::ActivityPub::FollowerAdminSerializer.render_as_hash(actor.followers.order(created_at: :desc).limit(500).to_a))
              end

              r.action :delete, "/ap_followers/:id", name: :remove_follower,
                       summary: "Remove a follower (it may follow again; block its domain to stop it)" do |ctx|
                WarpEngine::ActivityPub::Follower.find(ctx.id).delete
                ctx.no_content
              end

              r.action :post, "/ap_actors/backfill", name: :backfill, item: WarpEngine::Admin::Api::Definitions::ActivityPub::X.ap_backfill,
                       summary: "Give every eligible software an actor and write the posts of its releases, without sending them",
                       body: WarpEngine::Admin::Api::Definitions::ActivityPub::S.object({ dryRun: WarpEngine::Admin::Api::Definitions::ActivityPub::S.boolean("Only list what it would do") }) do |ctx|
                dry_run = ctx[:dryRun] == true
                result = WarpEngine::ActivityPub::CatalogService.new.backfill(dry_run: dry_run)
                ctx.ok({ dryRun: dry_run, actors: result.actors, notes: result.notes })
              end
            end
          end

          # Declares the read-only +ap_notes+ resource on +api+: the posts, newest first.
          def notes(api)
            api.resource(:ap_notes, label: "Fediverse posts", **WarpEngine::Admin::Api::Definitions::ActivityPub::OPTIONS) do |r|
              r.list "/ap_notes", summary: "The posts of the actors, newest first", item: WarpEngine::Admin::Api::Definitions::ActivityPub::X.ap_note,
                     filters: { actorId: WarpEngine::Admin::Api::Definitions::ActivityPub::S.integer, delivered: WarpEngine::Admin::Api::Definitions::ActivityPub::S.boolean },
                     sort: { publishedAt: :published_at, likesCount: :likes_count }, default_sort: "-publishedAt" do |ctx|
                scope = WarpEngine::ActivityPub::Note.kept.includes(release: :software)
                scope = scope.where(ap_actor_id: ctx[:actorId]) if ctx[:actorId].present?
                scope = scope.where(delivered: ctx[:delivered]) if ctx.key?(:delivered)
                ctx.list(scope, WarpEngine::ActivityPub::NoteAdminSerializer)
              end

              r.get "/ap_notes/:id", summary: "One post", item: WarpEngine::Admin::Api::Definitions::ActivityPub::X.ap_note do |ctx|
                ctx.ok(WarpEngine::ActivityPub::NoteAdminSerializer.render_as_hash(WarpEngine::ActivityPub::Note.find(ctx.id)))
              end
            end
          end

          # Declares the +ap_deliveries+ resource on +api+: the delivery log, and sending one again.
          def deliveries(api)
            api.resource(:ap_deliveries, label: "Fediverse deliveries", **WarpEngine::Admin::Api::Definitions::ActivityPub::OPTIONS) do |r|
              r.list "/ap_deliveries", summary: "The delivery log, newest first", item: WarpEngine::Admin::Api::Definitions::ActivityPub::X.ap_delivery,
                     filters: { status: WarpEngine::Admin::Api::Definitions::ActivityPub::S.enum(WarpEngine::ActivityPub::Delivery::STATUSES), actorId: WarpEngine::Admin::Api::Definitions::ActivityPub::S.integer, activityType: WarpEngine::Admin::Api::Definitions::ActivityPub::S.string },
                     sort: { createdAt: :created_at }, default_sort: "-createdAt" do |ctx|
                scope = WarpEngine::ActivityPub::Delivery.all
                scope = scope.where(status: ctx[:status]) if ctx[:status].present?
                scope = scope.where(ap_actor_id: ctx[:actorId]) if ctx[:actorId].present?
                scope = scope.where(activity_type: ctx[:activityType]) if ctx[:activityType].present?
                ctx.list(scope, WarpEngine::ActivityPub::DeliveryAdminSerializer)
              end

              r.get "/ap_deliveries/:id", summary: "One delivery", item: WarpEngine::Admin::Api::Definitions::ActivityPub::X.ap_delivery do |ctx|
                ctx.ok(WarpEngine::ActivityPub::DeliveryAdminSerializer.render_as_hash(WarpEngine::ActivityPub::Delivery.find(ctx.id)))
              end

              r.action :post, "/ap_deliveries/:id/retry", name: :retry, item: WarpEngine::Admin::Api::Definitions::ActivityPub::X.ap_delivery,
                       summary: "Send a delivery again" do |ctx|
                delivery = WarpEngine::ActivityPub::DeliveryService.new.retry(WarpEngine::ActivityPub::Delivery.find(ctx.id))
                ctx.ok(WarpEngine::ActivityPub::DeliveryAdminSerializer.render_as_hash(delivery))
              end
            end
          end

          # Declares the +ap_blocked_domains+ resource on +api+: list, block
          # (drops the followers from there), unblock.
          def blocked_domains(api)
            api.resource(:ap_blocked_domains, label: "Blocked fediverse domains", **WarpEngine::Admin::Api::Definitions::ActivityPub::OPTIONS) do |r|
              r.list "/ap_blocked_domains", summary: "The blocked domains (besides the configured ones)", item: WarpEngine::Admin::Api::Definitions::ActivityPub::X.ap_blocked_domain,
                     sort: { domain: :domain, createdAt: :created_at } do |ctx|
                ctx.list(WarpEngine::ActivityPub::BlockedDomain.all, WarpEngine::ActivityPub::BlockedDomainAdminSerializer)
              end

              r.create "/ap_blocked_domains", summary: "Block a domain: its follows are refused, its followers dropped",
                                             body: WarpEngine::Admin::Api::Definitions::ActivityPub::X.ap_blocked_domain_body, required: %i[domain], item: WarpEngine::Admin::Api::Definitions::ActivityPub::X.ap_blocked_domain do |ctx|
                record = WarpEngine::ActivityPub::CatalogService.new.block_domain(domain: ctx[:domain], reason: ctx[:reason])
                ctx.created(WarpEngine::ActivityPub::BlockedDomainAdminSerializer.render_as_hash(record))
              rescue ActiveRecord::RecordInvalid => e
                raise WarpEngine::Admin::Api::Error.invalid(e.record)
              end

              r.delete "/ap_blocked_domains/:id", summary: "Unblock a domain" do |ctx|
                WarpEngine::ActivityPub::BlockedDomain.find(ctx.id).destroy!
                ctx.no_content
              end
            end
          end

          # Declares the +ap_remote_follows+ resource on +api+: the engines this
          # one follows; follow one (WarpEngine::ActivityPub::RemoteService#follow),
          # stop following (its releases go too).
          def remote_follows(api)
            api.resource(:ap_remote_follows, label: "Followed engines", **WarpEngine::Admin::Api::Definitions::ActivityPub::OPTIONS) do |r|
              r.list "/ap_remote_follows", summary: "The engines this one follows", item: WarpEngine::Admin::Api::Definitions::ActivityPub::X.ap_remote_follow,
                     filters: { status: WarpEngine::Admin::Api::Definitions::ActivityPub::S.enum(WarpEngine::ActivityPub::RemoteFollow::STATUSES) }, sort: { createdAt: :created_at } do |ctx|
                scope = WarpEngine::ActivityPub::RemoteFollow.kept
                scope = scope.where(status: ctx[:status]) if ctx[:status].present?
                ctx.list(scope, WarpEngine::ActivityPub::RemoteFollowAdminSerializer)
              end

              r.get "/ap_remote_follows/:id", summary: "One followed engine", item: WarpEngine::Admin::Api::Definitions::ActivityPub::X.ap_remote_follow do |ctx|
                ctx.ok(WarpEngine::ActivityPub::RemoteFollowAdminSerializer.render_as_hash(WarpEngine::ActivityPub::RemoteFollow.kept.find(ctx.id)))
              end

              r.create "/ap_remote_follows", summary: "Follow another engine's catalog actor; pending until it accepts",
                                            body: WarpEngine::Admin::Api::Definitions::ActivityPub::X.ap_remote_follow_body, required: %i[target], item: WarpEngine::Admin::Api::Definitions::ActivityPub::X.ap_remote_follow do |ctx|
                follow = WarpEngine::ActivityPub::RemoteService.new.follow(ctx[:target])
                ctx.created(WarpEngine::ActivityPub::RemoteFollowAdminSerializer.render_as_hash(follow))
              rescue WarpEngine::ActivityPub::RemoteService::NotAnEngine, WarpEngine::ActivityPub::Http::Failed => e
                raise WarpEngine::Admin::Api::Error.new(422, e.message)
              end

              r.delete "/ap_remote_follows/:id", summary: "Stop following an engine; its releases go too" do |ctx|
                WarpEngine::ActivityPub::RemoteService.new.unfollow(WarpEngine::ActivityPub::RemoteFollow.kept.find(ctx.id))
                ctx.no_content
              end
            end
          end

          # Declares the +ap_remote_releases+ resource on +api+: the releases the
          # followed engines posted; hide one, delete one.
          def remote_releases(api)
            api.resource(:ap_remote_releases, label: "Releases of followed engines", **WarpEngine::Admin::Api::Definitions::ActivityPub::OPTIONS) do |r|
              r.list "/ap_remote_releases", summary: "The releases the followed engines posted, newest first", item: WarpEngine::Admin::Api::Definitions::ActivityPub::X.ap_remote_release,
                     filters: { followId: WarpEngine::Admin::Api::Definitions::ActivityPub::S.integer, hidden: WarpEngine::Admin::Api::Definitions::ActivityPub::S.boolean, software: WarpEngine::Admin::Api::Definitions::ActivityPub::S.string("Software name") },
                     sort: { publishedAt: :published_at }, default_sort: "-publishedAt" do |ctx|
                scope = WarpEngine::ActivityPub::RemoteRelease.kept
                scope = scope.where(ap_remote_follow_id: ctx[:followId]) if ctx[:followId].present?
                scope = scope.where(hidden: ctx[:hidden]) if ctx.key?(:hidden)
                scope = scope.where(software_name: ctx[:software]) if ctx[:software].present?
                ctx.list(scope, WarpEngine::ActivityPub::RemoteReleaseAdminSerializer)
              end

              r.update "/ap_remote_releases/:id", summary: "Hide a release of a followed engine, or show it again",
                                                 body: WarpEngine::Admin::Api::Definitions::ActivityPub::X.ap_remote_release_body, required: %i[hidden], item: WarpEngine::Admin::Api::Definitions::ActivityPub::X.ap_remote_release do |ctx|
                record = WarpEngine::ActivityPub::RemoteRelease.kept.find(ctx.id)
                record.assign_attributes(ctx.attributes)
                ctx.ok(WarpEngine::ActivityPub::RemoteReleaseAdminSerializer.render_as_hash(ctx.save!(record)))
              end

              r.delete "/ap_remote_releases/:id", summary: "Delete a release of a followed engine (soft); a new post brings it back" do |ctx|
                WarpEngine::ActivityPub::RemoteRelease.kept.find(ctx.id).soft_delete!
                ctx.no_content
              end
            end
          end
        end
      end
    end
  end
end
