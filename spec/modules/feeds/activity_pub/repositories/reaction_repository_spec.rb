require "rails_helper"

RSpec.describe WarpEngine::Feeds::ActivityPub::ReactionRepository do
  let(:software) { create(:software, name: "ariadne") }
  let(:actor) { WarpEngine::Feeds::ActivityPub::Actor.create!(kind: "software", software: software, handle: "ariadne", public_key: "pub", private_key: "priv") }
  let(:note) { WarpEngine::Feeds::ActivityPub::Note.create!(ap_actor: actor, release: create(:release, software: software), published_at: Time.current) }
  let(:bob) { "https://social.example/users/bob" }
  let!(:like) { described_class.create!(ap_note: note, kind: "like", actor_uri: bob, activity_uri: "#{bob}#likes/1") }

  it "finds the reactions of an activity" do
    expect(described_class.for_activity("#{bob}#likes/1", actor_uri: bob)).to contain_exactly(like)
    expect(described_class.for_activity("#{bob}#likes/1", actor_uri: "https://x.example/u")).to be_empty
  end

  it "finds the reactions of an actor" do
    expect(described_class.by_actor(bob)).to contain_exactly(like)
  end
end
