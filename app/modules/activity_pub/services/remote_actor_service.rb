module WarpEngine
  module ActivityPub
    # Reads remote actors and keeps what this server needs of them
    # (WarpEngine::ActivityPub::RemoteActor): the public key their requests are checked
    # with and the inboxes posts go to. Fetches are signed by the catalog's
    # actor, so servers that ask for signed fetches answer too.
    class RemoteActorService
      # How long a fetched actor is trusted before it is read again.
      TTL = 1.day

      # Returns the WarpEngine::ActivityPub::RemoteActor the key +key_id+ belongs to,
      # fetching its actor when it is unknown, older than TTL, or +refresh+.
      # Raises WarpEngine::ActivityPub::Http::Failed when it cannot be read.
      def for_key(key_id, refresh: false)
        known = WarpEngine::ActivityPub::RemoteActor.find_by(key_id: key_id)
        return known if known && !refresh && known.fetched_at && known.fetched_at > WarpEngine::ActivityPub::RemoteActorService::TTL.ago

        fetch(known&.uri || key_id.to_s.sub(/#.*\z/, ""))
      end

      # Returns the WarpEngine::ActivityPub::RemoteActor at +uri+, read now (or from the
      # store when it is fresh and not +refresh+). Raises
      # WarpEngine::ActivityPub::Http::Failed when it cannot be read or is not an actor.
      def find(uri, refresh: false)
        known = WarpEngine::ActivityPub::RemoteActor.find_by(uri: uri)
        return known if known && !refresh && known.fetched_at && known.fetched_at > WarpEngine::ActivityPub::RemoteActorService::TTL.ago

        fetch(uri)
      end

      # Forgets the actor +uri+. Returns how many records went.
      def forget(uri) = WarpEngine::ActivityPub::RemoteActor.where(uri: uri).delete_all

      private

      def fetch(uri)
        json = WarpEngine::ActivityPub::Http.get_json(uri, signer: WarpEngine::ActivityPub::CatalogService.new.instance_actor)
        json = WarpEngine::ActivityPub::Http.get_json(json["owner"].to_s, signer: WarpEngine::ActivityPub::CatalogService.new.instance_actor) if json["inbox"].blank? && json["owner"].present?
        key = json["publicKey"].is_a?(Array) ? json["publicKey"].first : json["publicKey"]
        raise WarpEngine::ActivityPub::Http::Failed, "#{uri} is not an actor" if json["id"].blank? || json["inbox"].blank?

        store(json, key.is_a?(Hash) ? key : {})
      end

      def store(json, key)
        record = WarpEngine::ActivityPub::RemoteActor.find_or_initialize_by(uri: json["id"])
        record.update!(key_id: key["id"].presence || record.key_id, public_key: key["publicKeyPem"].presence || record.public_key,
                       inbox: json["inbox"], shared_inbox: json.dig("endpoints", "sharedInbox").presence,
                       handle: handle_of(json), fetched_at: Time.current)
        record
      rescue ActiveRecord::RecordNotUnique
        WarpEngine::ActivityPub::RemoteActor.find_by!(uri: json["id"])
      end

      def handle_of(json)
        user = json["preferredUsername"].presence
        host = WarpEngine::ActivityPub.host_of(json["id"])
        user && host ? "#{user}@#{host}" : nil
      end
    end
  end
end
