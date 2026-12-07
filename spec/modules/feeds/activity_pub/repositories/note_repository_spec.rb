require "rails_helper"

RSpec.describe WarpEngine::Feeds::ActivityPub::NoteRepository do
  let(:software) { create(:software, name: "ariadne") }
  let(:actor) { WarpEngine::Feeds::ActivityPub::Actor.create!(kind: "software", software: software, handle: "ariadne", public_key: "pub", private_key: "priv") }
  let(:release) { create(:release, software: software, version: "1.0.0") }
  let!(:note) { WarpEngine::Feeds::ActivityPub::Note.create!(ap_actor: actor, release: release, published_at: Time.current, delivered: true) }

  it "finds the note of an actor for a release, deleted ones too" do
    note.soft_delete!

    expect(described_class.find_for(actor, release)).to eq(note)
    expect(described_class.posted?(actor, release)).to be(true)
    expect(described_class.posted?(actor, create(:release, software: software, version: "2.0.0"))).to be(false)
  end

  it "finds a kept note, or with deleted a deleted one" do
    expect(described_class.find_kept(note.id)).to eq(note)
    note.soft_delete!

    expect(described_class.find_kept(note.id)).to be_nil
    expect(described_class.find_with_release(note.id)).to be_nil
    expect(described_class.find_with_release(note.id, deleted: true)).to eq(note)
  end

  it "reads the notes of the enabled actors and of a release" do
    expect(described_class.of_enabled_actors).to contain_exactly(note)
    expect(described_class.kept_for_release(release)).to contain_exactly(note)
    actor.update!(enabled: false)

    expect(described_class.of_enabled_actors).to be_empty
  end

  it "lists the kept notes with filters" do
    expect(described_class.listing("actor_id" => actor.id, "delivered" => true)).to contain_exactly(note)
    expect(described_class.listing(delivered: false)).to be_empty
  end
end
