require "rails_helper"
require_relative "../../../../support/activity_pub_helpers"

RSpec.describe WarpEngine::Feeds::ActivityPub::ActorRepository do
  include ActivityPubHelpers

  before { configure_activity_pub }

  let(:software) { create(:software, name: "ariadne") }
  let(:other) { create(:software, name: "maze") }

  it "finds the catalog's actor, kept only" do
    instance = ap_actor

    expect(described_class.find_instance).to eq(instance)
    expect(described_class.find_instance!).to eq(instance)
    instance.soft_delete!
    expect(described_class.find_instance).to be_nil
    expect { described_class.find_instance! }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "finds the actor of a software, kept or enabled" do
    record = ap_actor(software)

    expect(described_class.find_for_software(software.id)).to eq(record)
    expect(described_class.find_enabled_for_software(software.id)).to eq(record)
    record.update!(enabled: false)
    expect(described_class.find_enabled_for_software(software.id)).to be_nil
    expect(described_class.find_for_software(software.id)).to eq(record)
  end

  it "revives a deleted actor of a software or builds a new one" do
    record = ap_actor(software)
    record.soft_delete!

    expect(described_class.revive_for_software(software.id, "ariadne")).to have_attributes(id: record.id, deleted_at: nil)
    expect(described_class.revive_for_software(other.id, "maze")).to be_new_record
  end

  it "tells whether another actor of the domain holds a handle, the host's own too" do
    ap_actor(software)
    HailingFrequencies::Actor.create!(domain: "games.example", handle: "news")

    expect(described_class.handle_taken?("ariadne", except_software_id: other.id)).to be(true)
    expect(described_class.handle_taken?("ariadne", except_software_id: software.id)).to be(false)
    expect(described_class.handle_taken?("news", except_software_id: other.id)).to be(true)
  end

  it "finds by id, address and handle, and keeps the address it took" do
    record = ap_actor(software)

    expect(record.uri).to eq("https://games.example/ap/actors/#{record.id}")
    expect(described_class.find_kept(record.id)).to eq(record)
    expect(described_class.find_kept!(record.id)).to eq(record)
    expect(described_class.find_kept_by_uri("#{record.uri}#main-key")).to eq(record)
    expect(described_class.find_enabled_by_uri(record.uri)).to eq(record)
    expect(described_class.find_enabled_by_handle("ariadne")).to eq(record)
    record.soft_delete!
    expect(described_class.find_kept(record.id)).to be_nil
    expect { described_class.find_kept!(record.id) }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "gives a new actor a free number when an address moved in holds its id" do
    taken = HailingFrequencies::Actor.create!(domain: "games.example", handle: "old", uri: "https://games.example/ap/actors/#{HailingFrequencies::Actor.maximum(:id).to_i + 1}")
    record = ap_actor(software)

    expect(record.uri).not_to eq(taken.uri)
    expect(record.uri).to match(%r{\Ahttps://games\.example/ap/actors/\d+\z})
  end

  it "counts the enabled actors and lists with filters, without the host's own" do
    enabled = ap_actor(software)
    disabled = ap_actor(other, enabled: false)
    instance = ap_actor
    HailingFrequencies::Actor.create!(domain: "games.example", handle: "news")

    expect(described_class.enabled_count).to eq(2)
    expect(described_class.listing).to contain_exactly(enabled, disabled, instance)
    expect(described_class.listing("kind" => "software", "enabled" => false)).to contain_exactly(disabled)
    expect(described_class.listing(kind: "", enabled: true)).to contain_exactly(enabled, instance)
  end
end
