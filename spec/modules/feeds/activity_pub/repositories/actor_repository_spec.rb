require "rails_helper"

RSpec.describe WarpEngine::Feeds::ActivityPub::ActorRepository do
  let(:software) { create(:software, name: "ariadne") }
  let(:other) { create(:software, name: "maze") }

  def actor(**attributes)
    WarpEngine::Feeds::ActivityPub::Actor.create!(public_key: "pub", private_key: "priv", **attributes)
  end

  it "finds the catalog's actor, kept only" do
    instance = actor(kind: "instance", handle: "catalog")

    expect(described_class.find_instance).to eq(instance)
    expect(described_class.find_instance!).to eq(instance)
    instance.soft_delete!
    expect(described_class.find_instance).to be_nil
    expect { described_class.find_instance! }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "finds the actor of a software, kept or enabled" do
    record = actor(kind: "software", software: software, handle: "ariadne")

    expect(described_class.find_for_software(software.id)).to eq(record)
    expect(described_class.find_enabled_for_software(software.id)).to eq(record)
    record.update!(enabled: false)
    expect(described_class.find_enabled_for_software(software.id)).to be_nil
    expect(described_class.find_for_software(software.id)).to eq(record)
  end

  it "revives a deleted actor of a software or builds a new one" do
    record = actor(kind: "software", software: software, handle: "ariadne")
    record.soft_delete!

    expect(described_class.revive_for_software(software.id)).to have_attributes(id: record.id, deleted_at: nil)
    expect(described_class.revive_for_software(other.id)).to be_new_record
  end

  it "tells whether another software's actor holds a handle" do
    actor(kind: "software", software: software, handle: "ariadne")

    expect(described_class.handle_taken?("ariadne", except_software_id: other.id)).to be(true)
    expect(described_class.handle_taken?("ariadne", except_software_id: software.id)).to be(false)
  end

  it "finds by id and handle" do
    record = actor(kind: "software", software: software, handle: "ariadne")

    expect(described_class.find_kept(record.id)).to eq(record)
    expect(described_class.find_kept!(record.id)).to eq(record)
    expect(described_class.find_enabled(record.id)).to eq(record)
    expect(described_class.find_enabled_by_handle("ariadne")).to eq(record)
    record.soft_delete!
    expect(described_class.find_kept(record.id)).to be_nil
    expect { described_class.find_kept!(record.id) }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "counts the enabled actors and lists with filters" do
    enabled = actor(kind: "software", software: software, handle: "ariadne")
    disabled = actor(kind: "software", software: other, handle: "maze", enabled: false)
    instance = actor(kind: "instance", handle: "catalog")

    expect(described_class.enabled_count).to eq(2)
    expect(described_class.listing).to contain_exactly(enabled, disabled, instance)
    expect(described_class.listing("kind" => "software", "enabled" => false)).to contain_exactly(disabled)
    expect(described_class.listing(kind: "", enabled: true)).to contain_exactly(enabled, instance)
  end
end
