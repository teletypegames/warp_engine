require "rails_helper"
require_relative "../../../../support/activity_pub_helpers"

RSpec.describe WarpEngine::Feeds::ActivityPub::ReactionRepository do
  include ActivityPubHelpers

  before { configure_activity_pub }

  let(:software) { create(:software, name: "ariadne") }
  let(:note) { ap_note(ap_actor(software), create(:release, software: software)) }
  let(:bob) { "https://social.example/users/bob" }
  let!(:like) { described_class.create_for!(note, kind: "like", actor_uri: bob, activity_uri: "#{bob}#likes/1") }

  it "finds the reactions of an activity" do
    expect(described_class.for_activity("#{bob}#likes/1", actor_uri: bob)).to contain_exactly(like)
    expect(described_class.for_activity("#{bob}#likes/1", actor_uri: "https://x.example/u")).to be_empty
  end

  it "finds the reactions of an actor and of a post" do
    expect(described_class.by_actor(bob)).to contain_exactly(like)
    expect(described_class.of_note(note, kind: "like", actor_uri: bob)).to contain_exactly(like)
    expect(described_class.of_note(note, kind: "announce", actor_uri: bob)).to be_empty
  end
end
