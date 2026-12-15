module WarpEngine
  module Admin
    module Api
      module Definitions
        # The +feeds+ resource: every feed (WarpEngine::Feeds), the trusted sync
        # feed among them, what each of them offers (the Admin API side of
        # <tt>rake warp_engine:feeds:check</tt>), and the delivery log of the
        # pushing feeds with a retry.
        module Feeds
          # Short name of WarpEngine::Admin::Api::Schema.
          S = Schema
          # Short name of Definitions::Schemas.
          X = Schemas

          module_function

          # Declares the +feeds+ resource on +api+: the list, the check of one
          # feed, the delivery log of a pushing feed and the retry of one delivery.
          def define(api)
            api.resource(:feeds, label: "Feeds") do |r|
              r.action :get, "/feeds", name: :list, many: true, item: X.feed,
                       summary: "The configured feeds: the catalog API first, then the host's, in their order" do |ctx|
                ctx.ok(feeds.map { |feed| feed_payload(feed) })
              end

              r.action :get, "/feeds/:key/check", name: :check, item: X.feed_check,
                       path_params: { key: -> { S.string("The feed key") } },
                       summary: "What one feed offers: every title on it and every software it leaves out" do |ctx|
                feed = feeds.find { |candidate| candidate.key == ctx[:key].to_s }
                raise Error.not_found if feed.nil?

                ctx.ok(check_payload(feed))
              end

              r.action :get, "/feeds/:key/deliveries", name: :deliveries, many: true, item: X.feed_delivery,
                       path_params: { key: -> { S.string("The key of a pushing feed") } },
                       summary: "The delivery log of a pushing feed, newest 100 first" do |ctx|
                ctx.ok(pushing_feed(ctx[:key]).delivery_log.recent.map(&:to_payload))
              end

              publishing(r)
              metadata_actions(r)

              r.action :post, "/feeds/:key/deliveries/:id/retry", name: :retry_delivery, item: X.feed_delivery,
                       path_params: { key: -> { S.string("The key of a pushing feed") } },
                       summary: "Send one delivery of a pushing feed again" do |ctx|
                ctx.ok(pushing_feed(ctx[:key]).delivery_log.retry(ctx.id).to_payload)
              rescue WarpEngine::ConfigurationError => e
                raise Error.conflict(e.message)
              end
            end

            api.resource(:blocked_domains, label: "Blocked domains") do |r|
              r.list "/blocked_domains", summary: "The domains the public receiving feeds refuse (besides the configured ones)",
                                         item: X.ap_blocked_domain, sort: { domain: :domain, createdAt: :created_at } do |ctx|
                ctx.list(WarpEngine::Feeds::ActivityPub::BlockedDomainRepository.listing, WarpEngine::Feeds::ActivityPub::BlockedDomainAdminSerializer)
              end

              r.create "/blocked_domains", summary: "Block a domain on every public receiving feed: fork announcements and follows from there are refused, its followers dropped",
                                           body: X.ap_blocked_domain_body, required: %i[domain], item: X.ap_blocked_domain do |ctx|
                record = WarpEngine::Feeds::ActivityPub::CatalogService.new.block_domain(domain: ctx[:domain], reason: ctx[:reason])
                ctx.created(WarpEngine::Feeds::ActivityPub::BlockedDomainAdminSerializer.render_as_hash(record))
              rescue ActiveRecord::RecordInvalid => e
                raise Error.invalid(e.record)
              end

              r.delete "/blocked_domains/:id", summary: "Unblock a domain" do |ctx|
                WarpEngine::Feeds::ActivityPub::BlockedDomainRepository.find(ctx.id).destroy!
                ctx.no_content
              end
            end
          end

          # Declares the actions of the publishing feeds on the resource +r+:
          # the title states, a manual publish and the publish mode.
          def publishing(r)
            key = { key: -> { S.string("The key of a publishing feed") } }
            r.action :get, "/feeds/:key/publish", name: :publish_status, many: true, item: X.feed_publish_row, path_params: key,
                     summary: "Every title a publishing feed lets through, with what is up and why it cannot go out" do |ctx|
              ctx.ok(WarpEngine::Feeds::PublishingService.new.status(feed: publishing_feed(ctx[:key])).map(&:to_payload))
            end

            r.action :post, "/feeds/:key/publish", name: :publish, many: true, item: X.feed_publish_outcome, path_params: key,
                     body: X.feed_publish_body, required: %i[names],
                     summary: "Send the newest stable release of the named titles now, whatever the publish mode" do |ctx|
              ctx.ok(WarpEngine::Feeds::PublishingService.new.publish(feed: publishing_feed(ctx[:key]), names: ctx[:names]).map(&:to_payload))
            end

            r.action :get, "/feeds/:key/settings", name: :settings, item: X.feed_settings, path_params: key,
                     summary: "The publish mode of a publishing feed" do |ctx|
              ctx.ok(settings_payload(publishing_feed(ctx[:key])))
            end

            r.action :put, "/feeds/:key/settings", name: :update_settings, item: X.feed_settings, path_params: key,
                     body: X.feed_settings_body, summary: "Set the publish mode (auto, manual, or null for the configured one)" do |ctx|
              feed = publishing_feed(ctx[:key])
              WarpEngine::Feeds::PublishingService.new.set_mode(feed: feed, mode: ctx[:publish])
              ctx.ok(settings_payload(feed))
            rescue ActiveRecord::RecordInvalid => e
              raise Error.invalid(e.record)
            end
          end

          # Declares the metadata actions of the feeds with a metadata schema
          # (a publishing feed's +schema+, Assembly64, ActivityPub) on +r+.
          def metadata_actions(r)
            params = { key: -> { S.string("The key of a feed with a metadata schema") }, name: -> { S.string("The software name") } }
            r.action :get, "/feeds/:key/softwares/:name/metadata", name: :metadata, item: X.feed_metadata, path_params: params,
                     summary: "What a feed sends or serves for a software: its own values, the mapped ones and the problems" do |ctx|
              feed, software = metadata_target(ctx)
              ctx.ok(metadata_payload(feed, software))
            end

            r.action :put, "/feeds/:key/softwares/:name/metadata", name: :update_metadata, item: X.feed_metadata, path_params: params,
                     body: X.feed_metadata_body, required: %i[data], summary: "Replace a feed's own metadata of a software" do |ctx|
              feed, software = metadata_target(ctx)
              WarpEngine::Feeds::SoftwareMetadataService.new.save(feed: feed, software: software, data: ctx[:data].to_h)
              ctx.ok(metadata_payload(feed, software))
            rescue WarpEngine::Feeds::SoftwareMetadataService::NoSchema => e
              raise Error.conflict(e.message)
            end
          end

          # The publishing feed under +key+. Raises a 404 Error when there is
          # none.
          def publishing_feed(key)
            feed = feeds.find { |candidate| candidate.key == key.to_s }
            raise Error.not_found if feed.nil? || !feed.class.publishing?

            feed
          end

          # The feed and the kept software of +ctx+. Raises a 404 Error when
          # either is missing, a 409 when the feed has no metadata schema.
          def metadata_target(ctx)
            feed = feeds.find { |candidate| candidate.key == ctx[:key].to_s }
            raise Error.not_found if feed.nil?
            raise Error.conflict("The #{feed.key} feed has no metadata schema") if feed.metadata_schema.nil?

            software = WarpEngine::Catalog::SoftwareRepository.find_kept_by_name(ctx[:name].to_s)
            raise Error.not_found if software.nil?

            [ feed, software ]
          end

          # The +FeedSettings+ answer for +feed+.
          def settings_payload(feed)
            { key: feed.key, publish: feed.publish_mode, configured: feed.configured_publish_mode,
              override: WarpEngine::Feeds::FeedSettingRepository.find_for(feed.key)&.publish_mode }
          end

          # The +FeedMetadata+ answer for +feed+ and +software+.
          def metadata_payload(feed, software)
            result = WarpEngine::Feeds::SoftwareMetadataService.new.preview(feed: feed, software: software)
            { feed: feed.key, name: software.name, schema: feed.metadata_schema.to_payload, own: result.own,
              mapped: result.mapped, data: result.data, problems: result.problems }
          end

          # Every configured feed, checked (WarpEngine::Feeds.validate!). Raises a 409
          # Error with the reason when the configuration is invalid.
          def feeds
            WarpEngine::Feeds.validate!
          rescue WarpEngine::ConfigurationError => e
            raise Error.conflict("The feed configuration is invalid: #{e.message}")
          end

          # The pushing feed under +key+. Raises a 404 Error when there is no
          # feed under it and a 409 when it does not push.
          def pushing_feed(key)
            feed = feeds.find { |candidate| candidate.key == key.to_s }
            raise Error.not_found if feed.nil?
            raise Error.conflict("The #{feed.key} feed delivers nothing") unless feed.class.pushing?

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
              details: Statistics.camelize(descriptor.transform_keys(&:to_s)) }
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
