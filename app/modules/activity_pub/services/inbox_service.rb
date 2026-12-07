require "json"

module WarpEngine
  module ActivityPub
    # Takes the activities other servers send to an inbox of this one
    # (WarpEngine::ActivityPub): checks the HTTP signature against the
    # sender's key, then handles +Follow+ (answered with +Accept+, or +Reject+
    # for an actor that is off), +Undo+, +Like+ and +Announce+ of our posts
    # (counted only), +Delete+ of an account, and, from an engine this one
    # follows (WarpEngine::ActivityPub::RemoteService), its posts and the
    # answer to our +Follow+. Anything else is dropped. No remote content is
    # kept beyond those.
    class InboxService
      # What #receive decided: the HTTP +status+ (a Symbol) and a +message+.
      Result = ::Data.define(:status, :message)

      # Handles one inbox request.
      #
      # [body]    the raw request body
      # [headers] the request headers, lowercase names
      # [method]  the HTTP method
      # [path]    the request path with its query
      #
      # Returns a Result: +:accepted+ when taken (or knowingly dropped),
      # +:bad_request+ for a body that is not an activity, +:unauthorized+ for
      # a missing or wrong signature, +:forbidden+ for a blocked domain,
      # +:too_many_requests+ over the domain's limit.
      def receive(body:, headers:, method:, path:)
        activity = parse(body)
        return WarpEngine::ActivityPub::InboxService::Result.new(status: :bad_request, message: "not an activity") if activity.nil?

        actor_uri = WarpEngine::ActivityPub.id_of(activity["actor"])
        domain = WarpEngine::ActivityPub.host_of(actor_uri)
        return WarpEngine::ActivityPub::InboxService::Result.new(status: :bad_request, message: "no actor") if domain.nil?
        return WarpEngine::ActivityPub::InboxService::Result.new(status: :forbidden, message: "blocked") if WarpEngine::ActivityPub.blocked?(domain)
        return WarpEngine::ActivityPub::InboxService::Result.new(status: :too_many_requests, message: "slow down") if over_limit?(domain)

        sender = authenticate(activity, actor_uri, body: body, headers: headers, method: method, path: path)
        return WarpEngine::ActivityPub::InboxService::Result.new(status: :accepted, message: "gone") if sender == :gone
        return WarpEngine::ActivityPub::InboxService::Result.new(status: :unauthorized, message: sender) if sender.is_a?(String)

        handle(activity, sender)
        WarpEngine::ActivityPub::InboxService::Result.new(status: :accepted, message: "ok")
      end

      private

      def parse(body)
        json = JSON.parse(body.to_s)
        json.is_a?(Hash) && json["type"].is_a?(String) ? json : nil
      rescue JSON::ParserError
        nil
      end

      def over_limit?(domain)
        WarpEngine::Feeds::Inbound::Guard.new.over_limit?("ap_inbox", domain, limit: WarpEngine::ActivityPub.config.inbox_requests_per_minute,
                                                                           period: 60)
      end

      def authenticate(activity, actor_uri, body:, headers:, method:, path:)
        parsed = WarpEngine::ActivityPub::Signature.parse(headers["signature"])
        remote = remote_actors.for_key(parsed.key_id)
        return "the key does not belong to the actor" unless remote.uri == actor_uri

        verify(remote, parsed, body: body, headers: headers, method: method, path: path)
      rescue WarpEngine::ActivityPub::Signature::Invalid => e
        e.message
      rescue WarpEngine::ActivityPub::Http::Failed => e
        self_delete?(activity, actor_uri) ? purge(actor_uri) && :gone : "the key could not be read: #{e.message}"
      end

      def verify(remote, parsed, body:, headers:, method:, path:)
        check = ->(actor) { WarpEngine::ActivityPub::Signature.verify!(method: method, path: path, headers: headers, body: body, parsed: parsed, public_key: actor.public_key.to_s) }
        check.call(remote)
        remote
      rescue WarpEngine::ActivityPub::Signature::Invalid
        fresh = remote_actors.for_key(parsed.key_id, refresh: true)
        check.call(fresh)
        fresh
      end

      def self_delete?(activity, actor_uri)
        activity["type"] == "Delete" && WarpEngine::ActivityPub.id_of(activity["object"]) == actor_uri
      end

      def handle(activity, sender)
        case activity["type"]
        when "Follow" then follow(activity, sender)
        when "Undo" then undo(activity, sender)
        when "Like" then react(activity, sender, "like")
        when "Announce" then announce(activity, sender)
        when "Delete" then delete(activity, sender)
        when "Accept", "Reject" then remote.answered(activity, sender, accepted: activity["type"] == "Accept")
        when "Create", "Update" then remote.received(activity["object"], sender)
        end
      end

      def follow(activity, sender)
        actor_id = WarpEngine::ActivityPub.local_id(WarpEngine::ActivityPub.id_of(activity["object"]), :actors)
        target = actor_id && WarpEngine::ActivityPub::Actor.kept.find_by(id: actor_id)
        return if target.nil?

        unless target.enabled
          return service.deliver(target, WarpEngine::ActivityPub::Documents.answer(target, activity, type: "Reject"), [ sender ])
        end

        record_follower(target, sender)
        service.deliver(target, WarpEngine::ActivityPub::Documents.answer(target, activity), [ sender ])
      end

      def record_follower(target, sender)
        follower = WarpEngine::ActivityPub::Follower.find_or_initialize_by(ap_actor_id: target.id, actor_uri: sender.uri)
        follower.update!(inbox: sender.inbox, shared_inbox: sender.shared_inbox, domain: WarpEngine::ActivityPub.host_of(sender.uri))
      rescue ActiveRecord::RecordNotUnique
        nil
      end

      def undo(activity, sender)
        inner = activity["object"]
        inner_type = inner.is_a?(Hash) ? inner["type"] : nil
        case inner_type
        when "Follow"
          actor_id = WarpEngine::ActivityPub.local_id(WarpEngine::ActivityPub.id_of(inner["object"]), :actors)
          WarpEngine::ActivityPub::Follower.where(ap_actor_id: actor_id, actor_uri: sender.uri).delete_all if actor_id
        when "Like", "Announce"
          unreact(inner, sender, inner_type.downcase)
        else
          unreact_by_uri(WarpEngine::ActivityPub.id_of(inner), sender)
        end
      end

      def announce(activity, sender)
        object_uri = WarpEngine::ActivityPub.id_of(activity["object"])
        return react(activity, sender, "announce") if WarpEngine::ActivityPub.local_id(object_uri, :notes)

        remote.announced(object_uri, sender)
      end

      def react(activity, sender, kind)
        note = local_note(activity["object"])
        return if note.nil?

        WarpEngine::ActivityPub::Reaction.create!(ap_note: note, kind: kind, actor_uri: sender.uri, activity_uri: activity["id"].to_s.truncate(512))
        note.recount!
      rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
        nil
      end

      def unreact(inner, sender, kind)
        note = local_note(inner["object"])
        return unreact_by_uri(inner["id"], sender) if note.nil?

        note.reactions.where(kind: kind, actor_uri: sender.uri).delete_all
        note.recount!
      end

      def unreact_by_uri(uri, sender)
        return if uri.blank?

        WarpEngine::ActivityPub::Reaction.where(activity_uri: uri, actor_uri: sender.uri).includes(:ap_note).find_each do |reaction|
          reaction.delete
          reaction.ap_note.recount!
        end
      end

      def delete(activity, sender)
        object_uri = WarpEngine::ActivityPub.id_of(activity["object"])
        return purge(sender.uri) if object_uri == sender.uri

        remote.deleted(object_uri, sender)
      end

      def purge(actor_uri)
        WarpEngine::ActivityPub::Follower.where(actor_uri: actor_uri).delete_all
        WarpEngine::ActivityPub::Reaction.where(actor_uri: actor_uri).includes(:ap_note).find_each do |reaction|
          reaction.delete
          reaction.ap_note.recount!
        end
        remote_actors.forget(actor_uri)
        true
      end

      def local_note(reference)
        note_id = WarpEngine::ActivityPub.local_id(WarpEngine::ActivityPub.id_of(reference), :notes)
        note_id && WarpEngine::ActivityPub::Note.kept.find_by(id: note_id)
      end

      def service = @service ||= WarpEngine::ActivityPub::CatalogService.new
      def remote = @remote ||= WarpEngine::ActivityPub::RemoteService.new
      def remote_actors = @remote_actors ||= WarpEngine::ActivityPub::RemoteActorService.new
    end
  end
end
