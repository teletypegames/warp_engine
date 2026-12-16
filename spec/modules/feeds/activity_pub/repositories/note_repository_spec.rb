require "rails_helper"
require_relative "../../../../support/activity_pub_helpers"

RSpec.describe WarpEngine::Feeds::ActivityPub::NoteRepository do
  include ActivityPubHelpers

  before { configure_activity_pub }

  let(:software) { create(:software, name: "ariadne") }
  let(:actor) { ap_actor(software) }
  let(:release) { create(:release, software: software, version: "1.0.0") }
  let!(:note) { ap_note(actor, release) }

  it "finds the note of an actor for a release, deleted ones too" do
    note.soft_delete!

    expect(described_class.find_for(actor, release)).to eq(note)
    expect(described_class.posted?(actor, release)).to be(true)
    expect(described_class.posted?(actor, create(:release, software: software, version: "2.0.0"))).to be(false)
    expect(note.release).to eq(release)
  end

  it "finds a kept note by address, or with deleted a deleted one" do
    expect(note.uri).to eq("https://games.example/ap/notes/#{note.id}")
    expect(described_class.find_kept_by_uri("#{note.uri}/activity")).to eq(note)
    note.soft_delete!

    expect(described_class.find_kept_by_uri(note.uri)).to be_nil
    expect(described_class.find_by_uri(note.uri)).to be_nil
    expect(described_class.find_by_uri(note.uri, deleted: true)).to eq(note)
  end

  it "reads the notes of the enabled actors and of a release" do
    expect(described_class.of_enabled_actors).to contain_exactly(note)
    expect(described_class.kept_for_release(release)).to contain_exactly(note)
    actor.update!(enabled: false)

    expect(described_class.of_enabled_actors).to be_empty
  end

  it "leaves out the posts of the host's own actors" do
    HailingFrequencies.publish(HailingFrequencies::Actor.create!(domain: "games.example", handle: "news"), key: "warp_engine:release:#{release.id}",
                                                                                                    content: "<p>x</p>", deliver: false)

    expect(described_class.listing).to contain_exactly(note)
  end

  it "lists the kept notes with filters" do
    expect(described_class.listing("actor_id" => actor.id, "delivered" => true)).to contain_exactly(note)
    expect(described_class.listing(delivered: false)).to be_empty
  end
end
