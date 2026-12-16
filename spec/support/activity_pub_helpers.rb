require "webmock/rspec"
module ActivityPubHelpers
  def self.included(base)
    base.after do
      WarpEngine.config.activity_pub = nil
      HailingFrequencies.reset_config!
    end
  end

  def configure_activity_pub(**settings)
    WarpEngine.config.activity_pub = WarpEngine::Feeds::ActivityPub::Configuration.new.tap do |config|
      config.enabled = true
      config.base_url = "https://games.example"
      config.allow_private_hosts = true
      settings.each { |name, value| config.public_send(:"#{name}=", value) }
    end
    HailingFrequencies.reset_config!
    HailingFrequencies.configure { |hf| hf.allow_private_hosts = true }
    WarpEngine::Feeds::ActivityPub.register_domain
  end

  def remote_key
    @remote_key ||= OpenSSL::PKey::RSA.generate(2048)
  end

  def remote_actor_document(uri = "https://social.example/users/alice", inbox: "https://social.example/users/alice/inbox")
    { "id" => uri, "type" => "Person", "preferredUsername" => "alice", "inbox" => inbox,
      "endpoints" => { "sharedInbox" => "https://social.example/inbox" },
      "publicKey" => { "id" => "#{uri}#main-key", "owner" => uri, "publicKeyPem" => remote_key.public_key.to_pem } }
  end

  def stub_remote_actor(uri = "https://social.example/users/alice")
    stub_request(:get, uri).to_return(status: 200, body: remote_actor_document(uri).to_json,
                                      headers: { "Content-Type" => "application/activity+json" })
  end

  def signed_inbox_post(path, activity, key_id: "https://social.example/users/alice#main-key", key: remote_key)
    body = activity.to_json
    headers = WarpEngine::Feeds::ActivityPub::Signature.sign(method: "POST", url: "http://www.example.com#{path}", body: body,
                                                      key_id: key_id, private_key: key.to_pem)
    post path, params: body, headers: headers.except("Host")
  end

  def ap_actor(software = nil, handle: software&.name || "catalog", enabled: true)
    actor = software ? WarpEngine::Feeds::ActivityPub::Actor.for_software_id(software.id, handle) : WarpEngine::Feeds::ActivityPub::Actor.new_instance(handle)
    actor.enabled = enabled
    actor.save!
    actor
  end

  def ap_follower(actor, uri, shared_inbox: nil)
    HailingFrequencies::Follower.create!(actor_id: actor.id, uri: uri, inbox: "#{uri}/inbox", shared_inbox: shared_inbox, domain: URI.parse(uri).host)
  end

  def ap_note(actor, release, published_at: Time.current, delivered: true)
    WarpEngine::Feeds::ActivityPub::NoteRepository.create_for!(actor, release, published_at: published_at, delivered: delivered)
  end

  def visible_software(name: "ariadne", **attributes)
    create(:software, name: name, title: name.capitalize, status: "released", desc: "A maze game.", **attributes)
  end
end
