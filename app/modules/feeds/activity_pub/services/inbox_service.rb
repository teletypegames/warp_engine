require "json"

module WarpEngine
  module Feeds
    class ActivityPub
      # Takes the activities other servers send to an inbox of this one
      # (WarpEngine::Feeds::ActivityPub): checks the HTTP signature against the
      # sender's key, then handles +Follow+ (answered with +Accept+, or +Reject+
      # for an actor that is off), +Undo+, +Like+ and +Announce+ of our posts
      # (counted only), a reply to our posts (handed to the host's
      # Configuration#on_reply by WarpEngine::Feeds::ActivityPub::ReplyJob, not
      # kept), +Delete+ of an account, and, from an engine this one
      # follows (WarpEngine::Feeds::ActivityPub::RemoteService), its posts and the
      # answer to our +Follow+. Anything else is dropped. No remote content is
      # kept beyond those.
      class InboxService
        # What #receive decided: the HTTP +status+ (a Symbol) and a +message+.
        class Result < ::Data.define(:status, :message); end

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
          return Result.new(status: :bad_request, message: "not an activity") if activity.nil?

          actor_uri = ActivityPub.id_of(activity["actor"])
          domain = ActivityPub.host_of(actor_uri)
          return Result.new(status: :bad_request, message: "no actor") if domain.nil?
          return Result.new(status: :forbidden, message: "blocked") if ActivityPub.blocked?(domain)
          return Result.new(status: :too_many_requests, message: "slow down") if over_limit?(domain)

          sender = authenticate(activity, actor_uri, body: body, headers: headers, method: method, path: path)
          case sender
          when :gone then return Result.new(status: :accepted, message: "gone")
          when String then return Result.new(status: :unauthorized, message: sender)
          end

          handle(activity, sender)
          Result.new(status: :accepted, message: "ok")
        end

        private

        def parse(body)
          json = JSON.parse(body.to_s)
          json.is_a?(Hash) && json["type"].is_a?(String) ? json : nil
        rescue JSON::ParserError
          nil
        end

        def over_limit?(domain)
          Feeds::Inbound::Guard.new.over_limit?("ap_inbox", domain, limit: ActivityPub.config.inbox_requests_per_minute,
                                                                             period: 60)
        end

        def authenticate(activity, actor_uri, body:, headers:, method:, path:)
          parsed = Signature.parse(headers["signature"])
          remote = remote_actors.for_key(parsed.key_id)
          return "the key does not belong to the actor" unless remote.uri == actor_uri

          verify(remote, parsed, body: body, headers: headers, method: method, path: path)
        rescue Signature::Invalid => e
          e.message
        rescue HailingFrequencies::Http::Failed => e
          self_delete?(activity, actor_uri) ? purge(actor_uri) && :gone : "the key could not be read: #{e.message}"
        end

        def verify(remote, parsed, body:, headers:, method:, path:)
          check(remote, parsed, body: body, headers: headers, method: method, path: path)
        rescue Signature::Invalid
          fresh = remote_actors.for_key(parsed.key_id, refresh: true)
          check(fresh, parsed, body: body, headers: headers, method: method, path: path)
        end

        def check(actor, parsed, body:, headers:, method:, path:)
          Signature.verify!(method: method, path: path, headers: headers, body: body, parsed: parsed, public_key: actor.public_key.to_s)
          actor
        end

        def self_delete?(activity, actor_uri)
          activity["type"] == "Delete" && ActivityPub.id_of(activity["object"]) == actor_uri
        end

        def handle(activity, sender)
          case activity["type"]
          when "Follow" then follow(activity, sender)
          when "Undo" then undo(activity, sender)
          when "Like" then react(activity, sender, "like")
          when "Announce" then announce(activity, sender)
          when "Delete" then delete(activity, sender)
          when "Accept", "Reject" then remote.answered(activity, sender, accepted: activity["type"] == "Accept")
          when "Create" then reply(activity["object"], sender) || remote.received(activity["object"], sender)
          when "Update" then remote.received(activity["object"], sender)
          end
        end

        def follow(activity, sender)
          target = ActorRepository.find_kept_by_uri(ActivityPub.id_of(activity["object"]))
          return if target.nil?

          unless target.enabled
            return service.deliver(target, Documents.answer(target, activity, type: "Reject"), [ sender.delivery_inbox ])
          end

          record_follower(target, sender)
          service.deliver(target, Documents.answer(target, activity), [ sender.delivery_inbox ])
        end

        def record_follower(target, sender)
          follower = FollowerRepository.find_or_initialize(actor_id: target.id, actor_uri: sender.uri)
          follower.update!(inbox: sender.inbox, shared_inbox: sender.shared_inbox, domain: ActivityPub.host_of(sender.uri))
        rescue ActiveRecord::RecordNotUnique
          nil
        end

        def undo(activity, sender)
          inner = activity["object"]
          inner_type = inner.is_a?(Hash) ? inner["type"] : nil
          case inner_type
          when "Follow"
            target = ActorRepository.find_kept_by_uri(ActivityPub.id_of(inner["object"]))
            FollowerRepository.remove(actor_id: target.id, actor_uri: sender.uri) if target
          when "Like", "Announce"
            unreact(inner, sender, inner_type.downcase)
          else
            unreact_by_uri(ActivityPub.id_of(inner), sender)
          end
        end

        def announce(activity, sender)
          object_uri = ActivityPub.id_of(activity["object"])
          return react(activity, sender, "announce") if NoteRepository.find_kept_by_uri(object_uri.to_s)

          remote.announced(object_uri, sender)
        end

        def react(activity, sender, kind)
          note = local_note(activity["object"])
          return if note.nil?

          ReactionRepository.create_for!(note, kind: kind, actor_uri: sender.uri, activity_uri: activity["id"].to_s.truncate(512))
          note.recount!
        rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
          nil
        end

        def unreact(inner, sender, kind)
          note = local_note(inner["object"])
          return unreact_by_uri(inner["id"], sender) if note.nil?

          ReactionRepository.of_note(note, kind: kind, actor_uri: sender.uri).delete_all
          note.recount!
        end

        def unreact_by_uri(uri, sender)
          return if uri.blank?

          ReactionRepository.for_activity(uri, actor_uri: sender.uri).find_each do |reaction|
            reaction.delete
            reaction.item.recount!
          end
        end

        def delete(activity, sender)
          object_uri = ActivityPub.id_of(activity["object"])
          return purge(sender.uri) if object_uri == sender.uri

          remote.deleted(object_uri, sender)
        end

        def purge(actor_uri)
          FollowerRepository.remove_actor(actor_uri)
          ReactionRepository.by_actor(actor_uri).find_each do |reaction|
            reaction.delete
            reaction.item.recount!
          end
          remote_actors.forget(actor_uri)
          true
        end

        def reply(object, sender)
          return nil unless object.is_a?(Hash) && object["type"] == "Note"

          note = local_note(object["inReplyTo"])
          return nil if note.nil?

          ReplyJob.perform_later(reply_of(object, note, sender).to_job) if ActivityPub.config.on_reply
          true
        end

        def reply_of(object, note, sender)
          release = note.release #: Catalog::Release
          software = release.software
          name = software.name #: String
          Reply.new(software: name, title: software.title.presence || name, note_url: note.uri,
                    url: (object["url"].is_a?(String) ? object["url"] : object["id"]).to_s, author: sender.handle.presence || sender.uri,
                    author_url: sender.uri, text: Reply.plain_text(object["content"]), published_at: published_of(object))
        end

        def published_of(object)
          Time.iso8601(object["published"].to_s)
        rescue ArgumentError
          nil
        end

        def local_note(reference)
          uri = ActivityPub.id_of(reference)
          uri && NoteRepository.find_kept_by_uri(uri)
        end

        def service = @service ||= CatalogService.new
        def remote = @remote ||= RemoteService.new
        def remote_actors = @remote_actors ||= HailingFrequencies::RemoteActors.new(signer: service.instance_actor)
      end
    end
  end
end
