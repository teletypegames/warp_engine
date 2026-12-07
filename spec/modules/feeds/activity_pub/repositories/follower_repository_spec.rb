require "rails_helper"

RSpec.describe WarpEngine::Feeds::ActivityPub::FollowerRepository do
  let(:actor) { WarpEngine::Feeds::ActivityPub::Actor.create!(kind: "instance", handle: "catalog", public_key: "pub", private_key: "priv") }

  def follower(uri, domain)
    WarpEngine::Feeds::ActivityPub::Follower.create!(ap_actor: actor, actor_uri: uri, inbox: "#{uri}/inbox", domain: domain)
  end

  it "finds a follower or builds a new one" do
    record = follower("https://social.example/users/bob", "social.example")

    expect(described_class.find_or_initialize(actor_id: actor.id, actor_uri: record.actor_uri)).to eq(record)
    expect(described_class.find_or_initialize(actor_id: actor.id, actor_uri: "https://x.example/u")).to be_new_record
  end

  it "removes one follow and every follow of an actor" do
    follower("https://social.example/users/bob", "social.example")

    expect(described_class.remove(actor_id: actor.id, actor_uri: "https://social.example/users/bob")).to eq(1)
    follower("https://social.example/users/bob", "social.example")
    expect(described_class.remove_actor("https://social.example/users/bob")).to eq(1)
  end

  it "removes the followers of a domain and its subdomains" do
    follower("https://social.example/users/a", "social.example")
    follower("https://eu.social.example/users/b", "eu.social.example")
    kept = follower("https://notsocial.example/users/c", "notsocial.example")

    expect(described_class.remove_domain("social.example")).to eq(2)
    expect(WarpEngine::Feeds::ActivityPub::Follower.all).to contain_exactly(kept)
  end
end
