require "rails_helper"
require_relative "../../../../support/activity_pub_helpers"

RSpec.describe "ActivityPub", type: :request do
  include ActivityPubHelpers
  include ActiveJob::TestHelper

  let(:service) { WarpEngine::Feeds::ActivityPub::CatalogService.new }
  let(:software) { visible_software }
  let(:actor) { service.actor_for(software) }
  let(:accept) { { "Accept" => "application/activity+json" } }

  before { configure_activity_pub }

  def json = JSON.parse(response.body)

  it "answers 404 everywhere while off" do
    configure_activity_pub(enabled: false)

    get "/.well-known/webfinger", params: { resource: "acct:ariadne@games.example" }
    expect(response).to have_http_status(:not_found)
    post "/ap/inbox", params: "{}"
    expect(response).to have_http_status(:not_found)
  end

  describe "WebFinger" do
    it "finds the actor of a handle and the catalog's" do
      actor
      get "/.well-known/webfinger", params: { resource: "acct:ariadne@games.example" }

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("application/jrd+json")
      expect(json["links"].first).to include("rel" => "self", "href" => "https://games.example/ap/actors/#{actor.id}")

      get "/.well-known/webfinger", params: { resource: "acct:catalog@games.example" }
      expect(json["subject"]).to eq("acct:catalog@games.example")
    end

    it "is 404 for another domain or an unknown handle" do
      get "/.well-known/webfinger", params: { resource: "acct:ariadne@other.example" }
      expect(response).to have_http_status(:not_found)
      get "/.well-known/webfinger", params: { resource: "acct:nobody@games.example" }
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "documents" do
    it "serves the actor, its outbox, followers, featured and posts" do
      note = service.publish(create(:release, software: software, version: "1.0.0"))

      get "/ap/actors/#{actor.id}", headers: accept
      expect(response.media_type).to eq("application/activity+json")
      expect(json).to include("type" => "Service", "preferredUsername" => "ariadne", "inbox" => "https://games.example/ap/actors/#{actor.id}/inbox")
      expect(json.dig("publicKey", "publicKeyPem")).to start_with("-----BEGIN PUBLIC KEY-----")

      get "/ap/actors/#{actor.id}/outbox", headers: accept
      expect(json).to include("type" => "OrderedCollection", "totalItems" => 1)
      get "/ap/actors/#{actor.id}/outbox", params: { page: 1 }, headers: accept
      expect(json["orderedItems"].first).to include("type" => "Create")

      get "/ap/actors/#{service.instance_actor.id}/outbox", params: { page: 1 }, headers: accept
      expect(json["orderedItems"].first).to include("type" => "Announce", "object" => "https://games.example/ap/notes/#{note.id}")

      get "/ap/actors/#{actor.id}/followers", headers: accept
      expect(json).to include("totalItems" => 0)
      get "/ap/actors/#{actor.id}/featured", headers: accept
      expect(json["orderedItems"].map { |item| item["id"] }).to eq([ "https://games.example/ap/notes/#{note.id}" ])

      get "/ap/notes/#{note.id}", headers: accept
      expect(json).to include("type" => "Note", "we:software" => "ariadne")
      get "/ap/notes/#{note.id}/activity", headers: accept
      expect(json).to include("type" => "Create")
      get "/ap/context.jsonld"
      expect(json.dig("@context", "we")).to eq(WarpEngine::Feeds::ActivityPub::NAMESPACE)
    end

    it "redirects a browser to the software's page and answers 410 for a deleted post" do
      configure_activity_pub(software_url: "https://games.example/catalog/%{name}")
      note = service.publish(create(:release, software: software, version: "1.0.0"))

      get "/ap/actors/#{actor.id}", headers: { "Accept" => "text/html" }
      expect(response).to redirect_to("https://games.example/catalog/ariadne")

      note.soft_delete!
      get "/ap/notes/#{note.id}", headers: accept
      expect(response).to have_http_status(:gone)
      expect(json["type"]).to eq("Tombstone")
    end
  end

  describe "the inbox" do
    before { stub_remote_actor }

    let(:alice) { "https://social.example/users/alice" }

    it "takes a signed Follow, records the follower and answers with Accept" do
      signed_inbox_post("/ap/actors/#{actor.id}/inbox", { id: "#{alice}#f1", type: "Follow", actor: alice, object: "https://games.example/ap/actors/#{actor.id}" })

      expect(response).to have_http_status(:accepted)
      expect(actor.followers.pluck(:actor_uri, :shared_inbox)).to eq([ [ alice, "https://social.example/inbox" ] ])
      answer = WarpEngine::Feeds::ActivityPub::Delivery.last
      expect(answer).to have_attributes(activity_type: "Accept", inbox: "https://social.example/inbox", ap_actor_id: actor.id)
      expect(JSON.parse(answer.payload).dig("object", "id")).to eq("#{alice}#f1")
    end

    it "rejects a follow of a disabled actor" do
      actor.update!(enabled: false)
      signed_inbox_post("/ap/inbox", { id: "#{alice}#f1", type: "Follow", actor: alice, object: "https://games.example/ap/actors/#{actor.id}" })

      expect(actor.followers.count).to eq(0)
      expect(WarpEngine::Feeds::ActivityPub::Delivery.last.activity_type).to eq("Reject")
    end

    it "undoes a follow, counts likes and boosts once and takes them back" do
      note = service.publish(create(:release, software: software, version: "1.0.0"))
      note_url = "https://games.example/ap/notes/#{note.id}"
      WarpEngine::Feeds::ActivityPub::Follower.create!(ap_actor: actor, actor_uri: alice, inbox: "#{alice}/inbox", domain: "social.example")

      2.times { signed_inbox_post("/ap/inbox", { id: "#{alice}#l1", type: "Like", actor: alice, object: note_url }) }
      signed_inbox_post("/ap/inbox", { id: "#{alice}#a1", type: "Announce", actor: alice, object: note_url })
      expect(note.reload).to have_attributes(likes_count: 1, announces_count: 1)

      signed_inbox_post("/ap/inbox", { id: "#{alice}#u1", type: "Undo", actor: alice, object: { id: "#{alice}#l1", type: "Like", actor: alice, object: note_url } })
      signed_inbox_post("/ap/inbox", { id: "#{alice}#u2", type: "Undo", actor: alice,
                                       object: { id: "#{alice}#f1", type: "Follow", actor: alice, object: "https://games.example/ap/actors/#{actor.id}" } })
      expect(note.reload.likes_count).to eq(0)
      expect(actor.followers.count).to eq(0)
    end

    it "is 401 without a signature or with another key, 403 for a blocked domain, 400 for garbage" do
      post "/ap/inbox", params: { type: "Follow", actor: alice }.to_json
      expect(response).to have_http_status(:unauthorized)

      signed_inbox_post("/ap/inbox", { type: "Follow", actor: alice, object: "x" }, key: OpenSSL::PKey::RSA.generate(2048))
      expect(response).to have_http_status(:unauthorized)

      WarpEngine::Feeds::ActivityPub::BlockedDomain.create!(domain: "social.example")
      signed_inbox_post("/ap/inbox", { type: "Follow", actor: alice, object: "x" })
      expect(response).to have_http_status(:forbidden)

      post "/ap/inbox", params: "nope"
      expect(response).to have_http_status(:bad_request)
    end

    it "hands a reply to a post to the host's on_reply, and keeps nothing" do
      replies = []
      WarpEngine::Feeds::ActivityPub.config.on_reply = ->(reply) { replies << reply }
      note = service.publish(create(:release, software: software, version: "1.0.0"))
      reply = { id: "#{alice}/statuses/9", type: "Note", url: "https://social.example/@alice/9", published: "2026-12-10T12:00:00Z",
                inReplyTo: "https://games.example/ap/notes/#{note.id}", content: "<p>Great <b>game</b> &amp; fun!</p><p>More levels?</p>" }

      perform_enqueued_jobs { signed_inbox_post("/ap/inbox", { id: "#{alice}/statuses/9/activity", type: "Create", actor: alice, object: reply }) }

      expect(response).to have_http_status(:accepted)
      expect(replies.size).to eq(1)
      expect(replies.first).to have_attributes(software: software.name, note_url: "https://games.example/ap/notes/#{note.id}",
                                               url: "https://social.example/@alice/9", author: "alice@social.example", author_url: alice,
                                               text: "Great game & fun!\n\nMore levels?", published_at: Time.utc(2026, 12, 10, 12))
      expect(WarpEngine::Feeds::ActivityPub::RemoteRelease.count).to eq(0)
    ensure
      WarpEngine::Feeds::ActivityPub.config.on_reply = nil
    end

    it "drops a reply without an on_reply and a note that answers something else" do
      note = service.publish(create(:release, software: software, version: "1.0.0"))
      reply = { id: "#{alice}/statuses/9", type: "Note", inReplyTo: "https://games.example/ap/notes/#{note.id}", content: "<p>Hi</p>" }

      expect {
        signed_inbox_post("/ap/inbox", { id: "#{alice}/9/a", type: "Create", actor: alice, object: reply })
        signed_inbox_post("/ap/inbox", { id: "#{alice}/10/a", type: "Create", actor: alice,
                                         object: reply.merge(id: "#{alice}/statuses/10", inReplyTo: "https://elsewhere.example/1") })
      }.not_to have_enqueued_job(WarpEngine::Feeds::ActivityPub::ReplyJob)
      expect(response).to have_http_status(:accepted)
    end

    it "forgets an account that deleted itself, even when it is gone" do
      WarpEngine::Feeds::ActivityPub::Follower.create!(ap_actor: actor, actor_uri: "https://gone.example/users/x", inbox: "https://gone.example/inbox", domain: "gone.example")
      stub_request(:get, "https://gone.example/users/x").to_return(status: 410)

      signed_inbox_post("/ap/inbox", { id: "https://gone.example/users/x#delete", type: "Delete", actor: "https://gone.example/users/x",
                                       object: "https://gone.example/users/x" }, key_id: "https://gone.example/users/x#main-key")

      expect(response).to have_http_status(:accepted)
      expect(WarpEngine::Feeds::ActivityPub::Follower.count).to eq(0)
    end
  end

  describe "the catalog API" do
    it "gives a software its fediverse address" do
      actor
      get "/api/software"

      entry = json["items"]&.first || json["softwares"]&.first || json.values.find { |v| v.is_a?(Array) }&.first
      software_json = entry["software"] || entry
      expect(software_json["fediverse"]).to eq("handle" => "@ariadne@games.example", "url" => "https://games.example/ap/actors/#{actor.id}",
                                               "followers" => 0, "likes" => 0, "boosts" => 0)
      expect(json["api"]).to eq(WarpEngine::API_VERSION)
    end

    it "counts the followers of the actor and the likes and boosts of its posts" do
      note = service.publish(create(:release, software: software, version: "1.0.0"))
      2.times { |i| WarpEngine::Feeds::ActivityPub::Follower.create!(ap_actor: actor, actor_uri: "https://social.example/users/f#{i}", inbox: "x", domain: "social.example") }
      note.update_columns(likes_count: 3, announces_count: 1)
      get "/api/software"

      entry = json["items"]&.first || json["softwares"]&.first || json.values.find { |v| v.is_a?(Array) }&.first
      expect((entry["software"] || entry)["fediverse"]).to include("followers" => 2, "likes" => 3, "boosts" => 1)
    end
  end

  describe "NodeInfo" do
    it "links the 2.1 document and counts the actors and posts" do
      service.publish(create(:release, software: software, version: "1.0.0"))

      get "/.well-known/nodeinfo"
      expect(json["links"].first["href"]).to eq("https://games.example/ap/nodeinfo/2.1")

      get "/ap/nodeinfo/2.1"
      expect(json).to include("version" => "2.1", "protocols" => [ "activitypub" ], "openRegistrations" => false)
      expect(json.dig("software", "name")).to eq("warp-engine")
      expect(json["usage"]).to include("localPosts" => 1)
      expect(json.dig("usage", "users", "total")).to eq(2)
    end
  end

  describe "remote releases" do
    it "lists the releases of the followed engines" do
      follow = WarpEngine::Feeds::ActivityPub::RemoteFollow.create!(actor_uri: "https://other.example/ap/actors/1", engine_url: "https://other.example", status: "accepted")
      WarpEngine::Feeds::ActivityPub::RemoteRelease.create!(ap_remote_follow: follow, object_uri: "https://other.example/ap/notes/1", software_name: "maze",
                                          version: "2.0.0", published_at: Time.current)
      WarpEngine::Feeds::ActivityPub::RemoteRelease.create!(ap_remote_follow: follow, object_uri: "https://other.example/ap/notes/2", software_name: "gone",
                                          version: "1.0.0", hidden: true, published_at: Time.current)

      get "/api/remote_releases"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("maze").and include("https://other.example")
      expect(response.body).not_to include("gone")
    end
  end
end
