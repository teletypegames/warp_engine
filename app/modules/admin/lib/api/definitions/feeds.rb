module WarpEngine
  module Admin
    module Api
      module Definitions
        # The +feeds+ resource: every feed (WarpEngine::Feeds), the trusted sync
        # feed among them, what each of them offers (the Admin API side of
        # <tt>rake warp_engine:feeds:check</tt>), and the delivery log of the
        # pushing feeds with a retry.
        module Feeds
          # Short name of AdminApi::Schema.
          S = WarpEngine::Admin::Api::Schema
          # Short name of Definitions::Schemas.
          X = WarpEngine::Admin::Api::Definitions::Schemas

          module_function

          # Declares the +feeds+ resource on +api+: the list, the check of one
          # feed, the delivery log of a pushing feed and the retry of one delivery.
          def define(api)
            api.resource(:feeds, label: "Feeds") do |r|
              r.action :get, "/feeds", name: :list, many: true, item: WarpEngine::Admin::Api::Definitions::Feeds::X.feed,
                       summary: "The configured feeds: the catalog API first, then the host's, in their order" do |ctx|
                ctx.ok(feeds.map { |feed| feed_payload(feed) })
              end

              r.action :get, "/feeds/:key/check", name: :check, item: WarpEngine::Admin::Api::Definitions::Feeds::X.feed_check,
                       path_params: { key: -> { WarpEngine::Admin::Api::Definitions::Feeds::S.string("The feed key") } },
                       summary: "What one feed offers: every title on it and every software it leaves out" do |ctx|
                feed = feeds.find { |candidate| candidate.key == ctx[:key].to_s }
                raise WarpEngine::Admin::Api::Error.not_found if feed.nil?

                ctx.ok(check_payload(feed))
              end

              r.action :get, "/feeds/:key/deliveries", name: :deliveries, many: true, item: WarpEngine::Admin::Api::Definitions::Feeds::X.feed_delivery,
                       path_params: { key: -> { WarpEngine::Admin::Api::Definitions::Feeds::S.string("The key of a pushing feed") } },
                       summary: "The delivery log of a pushing feed, newest 100 first" do |ctx|
                ctx.ok(pushing_feed(ctx[:key]).delivery_log.recent.map(&:to_payload))
              end

              r.action :post, "/feeds/:key/deliveries/:id/retry", name: :retry_delivery, item: WarpEngine::Admin::Api::Definitions::Feeds::X.feed_delivery,
                       path_params: { key: -> { WarpEngine::Admin::Api::Definitions::Feeds::S.string("The key of a pushing feed") } },
                       summary: "Send one delivery of a pushing feed again" do |ctx|
                ctx.ok(pushing_feed(ctx[:key]).delivery_log.retry(ctx.id).to_payload)
              rescue WarpEngine::ConfigurationError => e
                raise WarpEngine::Admin::Api::Error.conflict(e.message)
              end
            end

            api.resource(:blocked_domains, label: "Blocked domains") do |r|
              r.list "/blocked_domains", summary: "The domains the public receiving feeds refuse (besides the configured ones)",
                                         item: WarpEngine::Admin::Api::Definitions::Feeds::X.ap_blocked_domain, sort: { domain: :domain, createdAt: :created_at } do |ctx|
                ctx.list(WarpEngine::ActivityPub::BlockedDomain.all, WarpEngine::ActivityPub::BlockedDomainAdminSerializer)
              end

              r.create "/blocked_domains", summary: "Block a domain on every public receiving feed: fork announcements and follows from there are refused, its followers dropped",
                                           body: WarpEngine::Admin::Api::Definitions::Feeds::X.ap_blocked_domain_body, required: %i[domain], item: WarpEngine::Admin::Api::Definitions::Feeds::X.ap_blocked_domain do |ctx|
                record = WarpEngine::ActivityPub::CatalogService.new.block_domain(domain: ctx[:domain], reason: ctx[:reason])
                ctx.created(WarpEngine::ActivityPub::BlockedDomainAdminSerializer.render_as_hash(record))
              rescue ActiveRecord::RecordInvalid => e
                raise WarpEngine::Admin::Api::Error.invalid(e.record)
              end

              r.delete "/blocked_domains/:id", summary: "Unblock a domain" do |ctx|
                WarpEngine::ActivityPub::BlockedDomain.find(ctx.id).destroy!
                ctx.no_content
              end
            end
          end

          # Every configured feed, checked (WarpEngine::Feeds.validate!). Raises a 409
          # Error with the reason when the configuration is invalid.
          def feeds
            WarpEngine::Feeds.validate!
          rescue WarpEngine::ConfigurationError => e
            raise WarpEngine::Admin::Api::Error.conflict("The feed configuration is invalid: #{e.message}")
          end

          # The pushing feed under +key+. Raises a 404 Error when there is no
          # feed under it and a 409 when it does not push.
          def pushing_feed(key)
            feed = feeds.find { |candidate| candidate.key == key.to_s }
            raise WarpEngine::Admin::Api::Error.not_found if feed.nil?
            raise WarpEngine::Admin::Api::Error.conflict("The #{feed.key} feed delivers nothing") unless feed.class.pushing?

            feed
          end

          # The +Feed+ answer for +feed+: its key, type, platforms and description,
          # its audience, capabilities and whether it is on, whether it writes
          # files or answers requests, and the rest of its descriptor.
          def feed_payload(feed)
            descriptor = feed.descriptor.except(:key, :type, :platforms, :audience, :capabilities)
            { key: feed.key, type: feed.type, platforms: feed.platforms, description: feed.describe,
              audience: feed.audience.to_s, capabilities: feed.class.capabilities, enabled: feed.enabled?,
              static: feed.class.static?, dynamic: feed.class.dynamic?,
              details: WarpEngine::Admin::Api::Definitions::Statistics.camelize(descriptor.transform_keys(&:to_s)) }
          end

          # The +FeedCheck+ answer for +feed+: the titles in its selection and the skipped
          # softwares with the reason. A feed without a selection (the catalog API)
          # has both empty and +selection+ false.
          def check_payload(feed)
            selection = feed.selection
            items, skips = selection ? selection.plan : [ [], [] ]
            { key: feed.key, type: feed.type, selection: !selection.nil?,
              items: items.map do |item|
                { softwareId: item.software.id, name: item.software.name, title: item.software.title,
                  version: item.release.version, kind: item.kind }
              end,
              skipped: skips.map { |skip| { softwareId: skip.software.id, name: skip.software.name, reason: skip.reason } } }
          end
        end
      end
    end
  end
end
