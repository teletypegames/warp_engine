require "securerandom"

module WarpEngine
  module Feeds
    class ActivityPub
      # Following other engines over ActivityPub: the catalog's actor follows
      # the catalog actor of another WarpEngine (WarpEngine::Feeds::ActivityPub::RemoteFollow), and
      # the posts that engine sends, read by their <tt>we:</tt> terms, become
      # WarpEngine::Feeds::ActivityPub::RemoteRelease records. Nothing is copied: the files stay
      # on the other engine. Taken only while
      # WarpEngine::Feeds::ActivityPub::Configuration#follow_engines holds.
      class RemoteService
        # Raised when the address to follow is not another WarpEngine's catalog actor.
        class NotAnEngine < Error; end

        # Starts following the catalog actor +target+ of another engine: a
        # handle (<tt>catalog@games.example</tt>) or the actor's address. Sends
        # a +Follow+ and returns the WarpEngine::Feeds::ActivityPub::RemoteFollow, +pending+ until
        # the other side accepts. Raises NotAnEngine when +target+ is not a
        # WarpEngine catalog actor or is this server,
        # WarpEngine::Feeds::ActivityPub::Http::Failed when it cannot be read.
        def follow(target)
          actor_uri = resolve(target)
          raise NotAnEngine, "#{target} is this server" if ActivityPub.host_of(actor_uri) == ActivityPub.host_of(ActivityPub.base_url)

          remote = remote_actor(actor_uri)
          engine_of!(actor_uri)
          instance = service.instance_actor
          record = RemoteFollowRepository.find_or_initialize_for(instance, remote.uri)
          record.assign_attributes(handle: remote.handle, inbox: remote.inbox, state: "pending", last_error: nil, token: SecureRandom.hex(12))
          record.save!
          service.deliver(instance, Documents.follow(instance, remote.uri, id: record.follow_uri), [ remote.inbox ])
          record
        end

        # Stops following: sends the +Undo+ of the +Follow+, deletes +follow+
        # and soft-deletes its releases. Returns the follow.
        def unfollow(follow)
          instance = service.instance_actor
          service.deliver(instance, Documents.unfollow(instance, follow.actor_uri, id: follow.follow_uri), [ follow.inbox ]) if follow.inbox.present?
          follow.remote_releases.each(&:soft_delete!)
          follow.destroy!
          follow
        end

        # Records the +Accept+ or +Reject+ (+accepted+) of our +Follow+ sent by
        # +sender+ (a WarpEngine::Feeds::ActivityPub::RemoteActor); an accept queues the reading of
        # its outbox (WarpEngine::Feeds::ActivityPub::RemoteBackfillJob). Returns the
        # follow, or +nil+ when it answers none of ours.
        def answered(activity, sender, accepted:)
          follow = RemoteFollowRepository.find_by_actor(sender.uri)
          return nil if follow.nil?

          inner = ActivityPub.id_of(activity["object"])
          return nil if inner.present? && inner != follow.follow_uri && follow.state != "pending"

          follow.update!(state: accepted ? "accepted" : "rejected", last_error: accepted ? nil : "the engine rejected the follow")
          RemoteBackfillJob.perform_later(follow.id) if accepted
          follow
        end

        # Takes the post +object+ (an embedded Hash, or its address to read)
        # that +sender+ sent with a +Create+ or +Update+. Returns the
        # WarpEngine::Feeds::ActivityPub::RemoteRelease, or +nil+ when it is not from an engine
        # this one follows or not a release post.
        def received(object, sender)
          follow = following(sender.uri)
          return nil if follow.nil?

          object = fetch_object(ActivityPub.id_of(object)) unless object.is_a?(Hash)
          ingest(follow, object)
        end

        # Takes the boost +object_uri+ of the catalog actor +sender+ of an engine
        # this one follows: reads the post and takes it (#ingest). Returns the
        # WarpEngine::Feeds::ActivityPub::RemoteRelease or +nil+.
        def announced(object_uri, sender)
          follow = following(sender.uri)
          return nil if follow.nil? || object_uri.blank?

          ingest(follow, fetch_object(object_uri))
        end

        # Soft-deletes the release of the post +object_uri+ when +sender+ is of
        # the engine that posted it. Returns how many went.
        def deleted(object_uri, sender)
          return 0 if object_uri.blank?

          host = ActivityPub.host_of(sender.uri)
          RemoteReleaseRepository.kept_by_object_uri(object_uri).select { |release| ActivityPub.host_of(release.object_uri) == host }
                                 .each(&:soft_delete!).size
        end

        # Reads the first outbox page of the followed engine of +follow+ and
        # takes the release posts in it. Returns how many it took.
        def backfill(follow)
          outbox = remote_json(follow.actor_uri)["outbox"]
          return 0 if outbox.blank?

          collection = remote_json(outbox)
          page = collection["orderedItems"] ? collection : remote_json(ActivityPub.id_of(collection["first"]))
          items = Array(page["orderedItems"]) #: Array[untyped]
          items.first(PAGE_SIZE).count do |item|
            object = item.is_a?(Hash) && %w[Create Announce].include?(item["type"]) ? item["object"] : item
            object = fetch_object(ActivityPub.id_of(object)) unless object.is_a?(Hash)
            ingest(follow, object)
          rescue Http::Failed => e
            Rails.logger.warn("[WarpEngine::Feeds::ActivityPub] backfill of #{follow.actor_uri}: #{e.message}")
            false
          end
        end

        # Writes the WarpEngine::Feeds::ActivityPub::RemoteRelease of the post +object+ under
        # +follow+: only a post of that engine's host with the <tt>we:</tt>
        # terms of a release. Returns it, or +nil+ for anything else.
        def ingest(follow, object)
          return nil unless object.is_a?(Hash) && object["type"] == "Note" && object["id"].present?
          return nil unless ActivityPub.host_of(object["id"]) == ActivityPub.host_of(follow.actor_uri)

          terms = we_terms(object)
          return nil if terms["software"].blank? || terms["version"].blank?

          record = RemoteReleaseRepository.find_or_initialize_for(follow.actor, object["id"])
          record.assign_attributes(release_attributes(follow, object, terms).merge(deleted_at: nil))
          record.save!
          record
        rescue ActiveRecord::RecordNotUnique
          RemoteReleaseRepository.find_by_object_uri(object["id"])
        end

        # Returns the listed WarpEngine::Feeds::ActivityPub::RemoteRelease records (of accepted
        # follows, not hidden), newest first, at most +limit+, as the Hashes of
        # <tt>GET /api/remote_releases</tt>.
        def listed(limit:)
          follows = RemoteFollowRepository.accepted.to_a
          RemoteReleaseRepository.listed(follows, limit: limit).map do |release|
            { engine: follows.find { |follow| release.actor_uri.to_s.start_with?("#{follow.engine_url}/") }&.engine_url, software: release.software_name, title: release.title,
              version: release.version, channel: release.channel, platform: release.platform, pageUrl: release.page_url,
              playUrl: release.play_url, imageUrl: release.image_url, notes: release.notes, assets: release.assets || {},
              publishedAt: release.published_at&.utc&.iso8601 }
          end
        end

        private

        def following(actor_uri)
          return nil unless ActivityPub.config.follow_engines

          host = ActivityPub.host_of(actor_uri)
          RemoteFollowRepository.accepted.to_a.find { |follow| ActivityPub.host_of(follow.actor_uri) == host }
        end

        def resolve(target)
          text = target.to_s.strip
          return text if text.match?(%r{\Ahttps?://}i)

          parsed = Handle.parse_resource(text)
          raise NotAnEngine, "#{target} is neither a handle nor an address" if parsed.nil?

          user, domain = parsed

          Http.webfinger(user, domain)
        end

        def engine_of!(actor_uri)
          uri = URI.parse(actor_uri)
          base = "#{uri.scheme}://#{uri.host}#{":#{uri.port}" unless uri.port == uri.default_port}"
          about = Http.get_json("#{base}/.well-known/warp-engine")
          raise NotAnEngine, "#{base} is not a WarpEngine" unless about["engine"] == "warp-engine"

          base
        rescue Http::Failed, URI::InvalidURIError
          raise NotAnEngine, "#{actor_uri} is not on a WarpEngine"
        end

        def fetch_object(uri)
          raise Http::Failed, "no object" if uri.blank?

          remote_json(uri)
        end

        def remote_json(uri) = Http.get_json(uri.to_s, signer: service.instance_actor)

        def we_terms(object)
          found = {} #: Hash[String, untyped]
          object.each_with_object(found) do |(key, value), terms|
            name = key.delete_prefix("we:").delete_prefix(NAMESPACE)
            terms[name] = value if name != key
          end
        end

        def release_attributes(follow, object, terms)
          {
            actor_uri: ActivityPub.id_of(object["attributedTo"]).presence || follow.actor_uri, visibility: "public",
            software_name: terms["software"].to_s.truncate(128), title: terms["title"].to_s.truncate(255).presence,
            version: terms["version"].to_s.truncate(64), channel: terms["channel"].to_s.truncate(16).presence,
            platform: terms["platform"].to_s.truncate(128).presence, page_url: url(object["url"]), play_url: url(terms["playUrl"]),
            image_url: url(terms["imageUrl"]), notes: terms["notes"].to_s.truncate(Catalog::Release::NOTES_LENGTH).presence,
            assets: terms["assets"].is_a?(Hash) ? terms["assets"].select { |kind, path| kind.is_a?(String) && url(path) } : {},
            published_at: time(object["published"])
          }
        end

        def url(value)
          text = ActivityPub.id_of(value).to_s
          text.match?(%r{\Ahttps?://}i) && text.length <= 512 ? text : nil
        end

        def time(value)
          Time.zone.parse(value.to_s) || Time.current
        rescue ArgumentError
          Time.current
        end

        def remote_actor(uri)
          HailingFrequencies::RemoteActors.new(signer: service.instance_actor).find(uri, refresh: true)
        rescue HailingFrequencies::Http::Failed => e
          raise Http::Failed, e.message
        end

        def service = @service ||= CatalogService.new
      end
    end
  end
end
