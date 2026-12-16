require "rails_helper"
require_relative "../../../support/activity_pub_helpers"
require_relative "../../../support/admin_api_helpers"

RSpec.describe "Admin API feed deliveries", type: :request do
  include AdminApiHelpers
  include ActiveJob::TestHelper
  include ActivityPubHelpers

  let(:software) { create(:software, name: "child", status: "released", fork_of_engine: "https://parent.example", fork_of_name: "parent") }

  before { allow(WarpEngine.config).to receive_messages(feeds: [], singleton_feeds: {}) }

  it "lists every feed with its audience, capabilities and whether it is on" do
    api_get "/feeds"

    sync = json["data"].find { |feed| feed["key"] == "sync" }
    expect(sync).to include("audience" => "trusted", "capabilities" => %w[pushing receiving], "enabled" => false)
    expect(json["data"].find { |feed| feed["key"] == "forks" }).to include("audience" => "public",
                                                                           "capabilities" => %w[dynamic pushing receiving])
  end

  it "reads the general log of the forks feed and sends a line again" do
    line = WarpEngine::Feeds::FeedDelivery.create!(feed_key: "forks", recipient: "https://parent.example", software: software,
                                            subject: "child 1.0", status: "failed", http_status: 502, attempts: 3)

    api_get "/feeds/forks/deliveries"
    expect(json["data"]).to eq([ { "id" => line.id, "feed" => "forks", "direction" => "outbound",
                                   "recipient" => "https://parent.example", "subject" => "child 1.0", "status" => "failed",
                                   "code" => 502, "message" => nil, "attempts" => 3,
                                   "createdAt" => line.created_at.iso8601(3) } ])

    api_post "/feeds/forks/deliveries/#{line.id}/retry"
    expect(json["data"]).to include("status" => "queued", "code" => nil)
    expect(WarpEngine::Feeds::Forks::AnnounceJob).to have_been_enqueued.with(software.id, line.id)
  end

  it "reads the sync log and the fediverse deliveries through their own adapters" do
    peer = WarpEngine::Feeds::Sync::Peer.create!(label: "Mirror", outbound_enabled: false)
    WarpEngine::Feeds::Sync::Event.create!(direction: "outbound", status: "running", sync_peer: peer, software_name: "child",
                                  version: "1.0", attempt: 1)
    configure_activity_pub
    HailingFrequencies::Delivery.create!(actor: WarpEngine::Feeds::ActivityPub::CatalogService.new.instance_actor, activity_type: "Create",
                                         inbox: "https://social.example/inbox", body: "{}", status: "sent", http_status: 202, attempts: 1)

    api_get "/feeds/sync/deliveries"
    expect(json["data"].first).to include("recipient" => "Mirror", "subject" => "child 1.0", "status" => "queued")

    api_get "/feeds/activity_pub/deliveries"
    expect(json["data"].first).to include("recipient" => "https://social.example/inbox", "status" => "succeeded", "code" => 202)
  end

  it "refuses the log of a feed that delivers nothing and of a feed that is not there" do
    api_get "/feeds/wecp/deliveries"
    expect(response).to have_http_status(:conflict)

    api_get "/feeds/nope/deliveries"
    expect(response).to have_http_status(:not_found)
  end

  it "prunes every pushing feed's log by its retention" do
    old = WarpEngine::Feeds::FeedDelivery.create!(feed_key: "forks", status: "succeeded", created_at: 40.days.ago)
    fresh = WarpEngine::Feeds::FeedDelivery.create!(feed_key: "forks", status: "succeeded")

    counts = WarpEngine::Feeds::DeliveryPruneJob.perform_now

    expect(counts).to include("forks" => 1, "sync" => 0, "activity_pub" => 0)
    expect(WarpEngine::Feeds::FeedDelivery.where(id: [ old.id, fresh.id ]).pluck(:id)).to eq([ fresh.id ])
  end

  it "writes a queued line when a fork is announced and finishes it in the job" do
    allow(WarpEngine::Feeds::Forks).to receive(:announce?).and_return(true)
    release = create(:release, software: software, version: "1.0")

    expect(WarpEngine::Feeds::Forks::ForkService.new.announce_later(software, release: release)).to be(true)
    line = WarpEngine::Feeds::FeedDelivery.last
    expect(line).to have_attributes(feed_key: "forks", status: "queued", recipient: "https://parent.example", subject: "child 1.0")

    allow_any_instance_of(WarpEngine::Feeds::Forks::ForkService).to receive(:announce).and_return(201) # rubocop:disable RSpec/AnyInstance
    WarpEngine::Feeds::Forks::AnnounceJob.perform_now(software.id, line.id)
    expect(line.reload).to have_attributes(status: "succeeded", http_status: 201, attempts: 1)
  end
end
