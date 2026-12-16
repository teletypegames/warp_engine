require "rails_helper"
require_relative "../../../../support/activity_pub_helpers"

RSpec.describe WarpEngine::Feeds::ActivityPub::FollowerRepository do
  include ActivityPubHelpers

  before { configure_activity_pub }

  let(:actor) { ap_actor }

  it "finds a follower or builds a new one" do
    record = ap_follower(actor, "https://social.example/users/bob")

    expect(described_class.find_or_initialize(actor_id: actor.id, actor_uri: record.uri)).to eq(record)
    expect(described_class.find_or_initialize(actor_id: actor.id, actor_uri: "https://x.example/u")).to be_new_record
  end

  it "removes one follow and every follow of an actor" do
    ap_follower(actor, "https://social.example/users/bob")

    expect(described_class.remove(actor_id: actor.id, actor_uri: "https://social.example/users/bob")).to eq(1)
    ap_follower(actor, "https://social.example/users/bob")
    expect(described_class.remove_actor("https://social.example/users/bob")).to eq(1)
  end

  it "removes the followers of a domain and its subdomains" do
    ap_follower(actor, "https://social.example/users/a")
    ap_follower(actor, "https://eu.social.example/users/b")
    kept = ap_follower(actor, "https://notsocial.example/users/c")

    expect(described_class.remove_domain("social.example")).to eq(2)
    expect(HailingFrequencies::Follower.all).to contain_exactly(kept)
  end

  it "counts the followers of the engine's actors" do
    ap_follower(actor, "https://social.example/users/a")
    news = HailingFrequencies::Actor.create!(domain: "games.example", handle: "news")
    ap_follower(news, "https://social.example/users/b")

    expect(described_class.counts_by_actor).to eq(actor.id => 1)
  end
end
