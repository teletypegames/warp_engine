require "rails_helper"
require_relative "../../../../support/activity_pub_helpers"

RSpec.describe WarpEngine::Feeds::ActivityPub::RemoteService do
  include ActivityPubHelpers
  include ActiveJob::TestHelper

  let(:service) { described_class.new }
  let(:engine_actor) { "https://other.example/ap/actors/1" }

  before do
    configure_activity_pub
    stub_request(:get, "https://other.example/.well-known/webfinger?resource=acct:catalog@other.example")
      .to_return(status: 200, body: { links: [ { rel: "self", type: "application/activity+json", href: engine_actor } ] }.to_json,
                 headers: { "Content-Type" => "application/jrd+json" })
    stub_request(:get, engine_actor).to_return(status: 200, body: remote_actor_document(engine_actor, inbox: "https://other.example/ap/inbox").to_json,
                                               headers: { "Content-Type" => "application/activity+json" })
    stub_request(:get, "https://other.example/.well-known/warp-engine").to_return(status: 200, body: { engine: "warp-engine" }.to_json,
                                                                                    headers: { "Content-Type" => "application/json" })
  end

  def note(id, **terms)
    { "id" => "https://other.example/ap/notes/#{id}", "type" => "Note", "attributedTo" => "https://other.example/ap/actors/2",
      "url" => "https://other.example/catalog/maze", "published" => "2026-12-01T10:00:00Z",
      "we:software" => "maze", "we:version" => "2.0.0", "we:channel" => "stable", "we:title" => "Maze",
      "we:assets" => { "package" => "https://other.example/file/maze.zip", "bad" => "ftp://x" } }.merge(terms)
  end

  it "follows the catalog of another engine by handle and waits for its answer" do
    follow = service.follow("catalog@other.example")

    expect(follow).to have_attributes(actor_uri: engine_actor, engine_url: "https://other.example", status: "pending")
    delivery = HailingFrequencies::Delivery.last
    expect(delivery).to have_attributes(activity_type: "Follow", inbox: "https://other.example/ap/inbox")
    expect(JSON.parse(delivery.body)["id"]).to eq(follow.follow_uri)
  end

  it "refuses a server that is not a WarpEngine" do
    stub_request(:get, "https://other.example/.well-known/warp-engine").to_return(status: 404)

    expect { service.follow(engine_actor) }.to raise_error(described_class::NotAnEngine)
  end

  it "takes the accept, then the release posts of that engine only" do
    follow = service.follow(engine_actor)
    sender = HailingFrequencies::RemoteActor.find_by!(uri: engine_actor)

    expect { service.answered({ "type" => "Accept", "object" => follow.follow_uri }, sender, accepted: true) }
      .to have_enqueued_job(WarpEngine::Feeds::ActivityPub::RemoteBackfillJob)
    expect(follow.reload.status).to eq("accepted")

    release = service.received(note(5), sender)
    expect(release).to have_attributes(software_name: "maze", version: "2.0.0", page_url: "https://other.example/catalog/maze",
                                       assets: { "package" => "https://other.example/file/maze.zip" })
    expect(service.received(note(6, "id" => "https://evil.example/notes/6"), sender)).to be_nil
    expect(service.received(note(7, "we:version" => nil), sender)).to be_nil
    expect(service.listed(limit: 10).map { |item| item[:software] }).to eq([ "maze" ])

    expect(service.deleted("https://other.example/ap/notes/5", sender)).to eq(1)
    expect(service.listed(limit: 10)).to be_empty
  end

  it "lists nothing from a pending follow and drops the releases on unfollow" do
    follow = service.follow(engine_actor)
    sender = HailingFrequencies::RemoteActor.find_by!(uri: engine_actor)
    expect(service.received(note(5), sender)).to be_nil

    follow.update!(status: "accepted")
    service.received(note(5), sender)
    service.unfollow(follow)

    expect(WarpEngine::Feeds::ActivityPub::RemoteRelease.kept.count).to eq(0)
    expect(WarpEngine::Feeds::ActivityPub::RemoteFollowRepository.find_by_actor(engine_actor)).to be_nil
    expect(HailingFrequencies::Delivery.last.activity_type).to eq("Undo")
  end
end
