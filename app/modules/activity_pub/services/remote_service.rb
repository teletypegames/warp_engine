require "securerandom"

module WarpEngine
  module ActivityPub
    # Following other engines over ActivityPub: the catalog's actor follows
    # the catalog actor of another WarpEngine (WarpEngine::ActivityPub::RemoteFollow), and
    # the posts that engine sends, read by their <tt>we:</tt> terms, become
    # WarpEngine::ActivityPub::RemoteRelease records. Nothing is copied: the files stay
    # on the other engine. Taken only while
    # WarpEngine::ActivityPub::Configuration#follow_engines holds.
    class RemoteService
      # Raised when the address to follow is not another WarpEngine's catalog actor.
      class NotAnEngine < WarpEngine::Error; end

      # An inbox to send to: the +delivery_inbox+ the delivery takes.
      Recipient = ::Data.define(:delivery_inbox)

      # Starts following the catalog actor +target+ of another engine: a
      # handle (<tt>catalog@games.example</tt>) or the actor's address. Sends
      # a +Follow+ and returns the WarpEngine::ActivityPub::RemoteFollow, +pending+ until
      # the other side accepts. Raises NotAnEngine when +target+ is not a
      # WarpEngine catalog actor or is this server,
      # WarpEngine::ActivityPub::Http::Failed when it cannot be read.
      def follow(target)
        actor_uri = resolve(target)
        raise WarpEngine::ActivityPub::RemoteService::NotAnEngine, "#{target} is this server" if WarpEngine::ActivityPub.host_of(actor_uri) == WarpEngine::ActivityPub.host_of(WarpEngine::ActivityPub.base_url)

        remote = remote_actors.find(actor_uri, refresh: true)
        engine_url = engine_of!(actor_uri)
        instance = service.instance_actor
        record = WarpEngine::ActivityPub::RemoteFollow.kept.find_by(actor_uri: remote.uri) || WarpEngine::ActivityPub::RemoteFollow.revive(actor_uri: remote.uri)
        record.assign_attributes(handle: remote.handle, inbox: remote.inbox, engine_url: engine_url, status: "pending",
                                 follow_uri: "#{WarpEngine::ActivityPub.actor_url(instance.id)}#follows/#{SecureRandom.hex(8)}", last_error: nil)
        record.save!
        service.deliver(instance, WarpEngine::ActivityPub::Documents.follow(instance, remote.uri, id: record.follow_uri), [ WarpEngine::ActivityPub::RemoteService::Recipient.new(remote.inbox) ])
        record
      end

      # Stops following: sends the +Undo+ of the +Follow+, soft-deletes +follow+
      # and its releases. Returns the follow.
      def unfollow(follow)
        instance = service.instance_actor
        if follow.follow_uri.present? && follow.inbox.present?
          service.deliver(instance, WarpEngine::ActivityPub::Documents.unfollow(instance, follow.actor_uri, id: follow.follow_uri),
                          [ WarpEngine::ActivityPub::RemoteService::Recipient.new(follow.inbox) ])
        end
        follow.remote_releases.each(&:soft_delete!)
        follow.soft_delete!
        follow
      end

      # Records the +Accept+ or +Reject+ (+accepted+) of our +Follow+ sent by
      # +sender+ (a WarpEngine::ActivityPub::RemoteActor); an accept queues the reading of
      # its outbox (WarpEngine::ActivityPub::RemoteBackfillJob). Returns the
      # follow, or +nil+ when it answers none of ours.
      def answered(activity, sender, accepted:)
        follow = WarpEngine::ActivityPub::RemoteFollow.kept.find_by(actor_uri: sender.uri)
        return nil if follow.nil?

        inner = WarpEngine::ActivityPub.id_of(activity["object"])
        return nil if inner.present? && follow.follow_uri.present? && inner != follow.follow_uri

        follow.update!(status: accepted ? "accepted" : "rejected", last_error: accepted ? nil : "the engine rejected the follow")
        WarpEngine::ActivityPub::RemoteBackfillJob.perform_later(follow.id) if accepted
        follow
      end

      # Takes the post +object+ (an embedded Hash, or its address to read)
      # that +sender+ sent with a +Create+ or +Update+. Returns the
      # WarpEngine::ActivityPub::RemoteRelease, or +nil+ when it is not from an engine
      # this one follows or not a release post.
      def received(object, sender)
        follow = following(sender.uri)
        return nil if follow.nil?

        object = fetch_object(WarpEngine::ActivityPub.id_of(object)) unless object.is_a?(Hash)
        ingest(follow, object)
      end

      # Takes the boost +object_uri+ of the catalog actor +sender+ of an engine
      # this one follows: reads the post and takes it (#ingest). Returns the
      # WarpEngine::ActivityPub::RemoteRelease or +nil+.
      def announced(object_uri, sender)
        follow = following(sender.uri)
        return nil if follow.nil? || object_uri.blank?

        ingest(follow, fetch_object(object_uri))
      end

      # Soft-deletes the release of the post +object_uri+ when +sender+ is of
      # the engine that posted it. Returns how many went.
      def deleted(object_uri, sender)
        return 0 if object_uri.blank?

        host = WarpEngine::ActivityPub.host_of(sender.uri)
        WarpEngine::ActivityPub::RemoteRelease.kept.where(object_uri: object_uri).select { |release| WarpEngine::ActivityPub.host_of(release.object_uri) == host }
                                   .each(&:soft_delete!).size
      end

      # Reads the first outbox page of the followed engine of +follow+ and
      # takes the release posts in it. Returns how many it took.
      def backfill(follow)
        outbox = remote_json(follow.actor_uri)["outbox"]
        return 0 if outbox.blank?

        collection = remote_json(outbox)
        page = collection["orderedItems"] ? collection : remote_json(WarpEngine::ActivityPub.id_of(collection["first"]))
        Array(page["orderedItems"]).first(WarpEngine::ActivityPub::PAGE_SIZE).count do |item|
          object = item.is_a?(Hash) && %w[Create Announce].include?(item["type"]) ? item["object"] : item
          object = fetch_object(WarpEngine::ActivityPub.id_of(object)) unless object.is_a?(Hash)
          ingest(follow, object)
        rescue WarpEngine::ActivityPub::Http::Failed => e
          Rails.logger.warn("[WarpEngine::ActivityPub] backfill of #{follow.actor_uri}: #{e.message}")
          false
        end
      end

      # Writes the WarpEngine::ActivityPub::RemoteRelease of the post +object+ under
      # +follow+: only a post of that engine's host with the <tt>we:</tt>
      # terms of a release. Returns it, or +nil+ for anything else.
      def ingest(follow, object)
        return nil unless object.is_a?(Hash) && object["type"] == "Note" && object["id"].present?
        return nil unless WarpEngine::ActivityPub.host_of(object["id"]) == WarpEngine::ActivityPub.host_of(follow.actor_uri)

        terms = we_terms(object)
        return nil if terms["software"].blank? || terms["version"].blank?

        record = WarpEngine::ActivityPub::RemoteRelease.find_or_initialize_by(object_uri: object["id"])
        record.assign_attributes(release_attributes(follow, object, terms).merge(deleted_at: nil))
        record.save!
        record
      rescue ActiveRecord::RecordNotUnique
        WarpEngine::ActivityPub::RemoteRelease.find_by(object_uri: object["id"])
      end

      # Returns the listed WarpEngine::ActivityPub::RemoteRelease records (of accepted
      # follows, not hidden), newest first, at most +limit+, as the Hashes of
      # <tt>GET /api/remote_releases</tt>.
      def listed(limit:)
        WarpEngine::ActivityPub::RemoteRelease.listed.includes(:ap_remote_follow).newest_first.limit(limit).map do |release|
          { engine: release.ap_remote_follow.engine_url, software: release.software_name, title: release.title,
            version: release.version, channel: release.channel, platform: release.platform, pageUrl: release.page_url,
            playUrl: release.play_url, imageUrl: release.image_url, notes: release.notes, assets: release.assets || {},
            publishedAt: release.published_at&.utc&.iso8601 }
        end
      end

      private

      def following(actor_uri)
        return nil unless WarpEngine::ActivityPub.config.follow_engines

        host = WarpEngine::ActivityPub.host_of(actor_uri)
        WarpEngine::ActivityPub::RemoteFollow.accepted.to_a.find { |follow| WarpEngine::ActivityPub.host_of(follow.actor_uri) == host }
      end

      def resolve(target)
        text = target.to_s.strip
        return text if text.match?(%r{\Ahttps?://}i)

        user, domain = WarpEngine::ActivityPub::Handle.parse_resource(text)
        raise WarpEngine::ActivityPub::RemoteService::NotAnEngine, "#{target} is neither a handle nor an address" if user.nil?

        WarpEngine::ActivityPub::Http.webfinger(user, domain)
      end

      def engine_of!(actor_uri)
        uri = URI.parse(actor_uri)
        base = "#{uri.scheme}://#{uri.host}#{":#{uri.port}" unless uri.port == uri.default_port}"
        about = WarpEngine::ActivityPub::Http.get_json("#{base}/.well-known/warp-engine")
        raise WarpEngine::ActivityPub::RemoteService::NotAnEngine, "#{base} is not a WarpEngine" unless about["engine"] == "warp-engine"

        base
      rescue WarpEngine::ActivityPub::Http::Failed, URI::InvalidURIError
        raise WarpEngine::ActivityPub::RemoteService::NotAnEngine, "#{actor_uri} is not on a WarpEngine"
      end

      def fetch_object(uri)
        raise WarpEngine::ActivityPub::Http::Failed, "no object" if uri.blank?

        remote_json(uri)
      end

      def remote_json(uri) = WarpEngine::ActivityPub::Http.get_json(uri.to_s, signer: service.instance_actor)

      def we_terms(object)
        object.each_with_object({}) do |(key, value), terms|
          name = key.delete_prefix("we:").delete_prefix(WarpEngine::ActivityPub::NAMESPACE)
          terms[name] = value if name != key
        end
      end

      def release_attributes(follow, object, terms)
        {
          ap_remote_follow_id: follow.id, actor_uri: WarpEngine::ActivityPub.id_of(object["attributedTo"]),
          software_name: terms["software"].to_s.truncate(128), title: terms["title"].to_s.truncate(255).presence,
          version: terms["version"].to_s.truncate(64), channel: terms["channel"].to_s.truncate(16).presence,
          platform: terms["platform"].to_s.truncate(128).presence, page_url: url(object["url"]), play_url: url(terms["playUrl"]),
          image_url: url(terms["imageUrl"]), notes: terms["notes"].to_s.truncate(WarpEngine::Catalog::Release::NOTES_LENGTH).presence,
          assets: terms["assets"].is_a?(Hash) ? terms["assets"].select { |kind, path| kind.is_a?(String) && url(path) } : {},
          published_at: time(object["published"])
        }
      end

      def url(value)
        text = WarpEngine::ActivityPub.id_of(value).to_s
        text.match?(%r{\Ahttps?://}i) && text.length <= 512 ? text : nil
      end

      def time(value)
        Time.zone.parse(value.to_s) || Time.current
      rescue ArgumentError
        Time.current
      end

      def service = @service ||= WarpEngine::ActivityPub::CatalogService.new
      def remote_actors = @remote_actors ||= WarpEngine::ActivityPub::RemoteActorService.new
    end
  end
end
