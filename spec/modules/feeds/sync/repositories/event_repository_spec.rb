require "rails_helper"
require_relative "../../../../support/sync_helpers"

RSpec.describe WarpEngine::Feeds::Sync::EventRepository do
  include SyncHelpers

  let(:peer) { sync_peer }
  let(:release) { create(:release) }

  it "logs a line only while the events are on" do
    sync_config(events: true)
    event = described_class.log(direction: "inbound", status: "skipped", sync_peer: peer)
    expect(event).to be_persisted.and have_attributes(direction: "inbound", status: "skipped")

    sync_config(events: false)
    expect(described_class.log(direction: "inbound", status: "skipped")).to be_nil
  end

  it "logs a line about a release with its columns filled in" do
    sync_config
    event = described_class.log_release(release, direction: "outbound", status: "queued", sync_peer: peer)
    expect(event).to have_attributes(release_id: release.id, software_id: release.software_id, software_name: release.software.name,
                                     platform: release.software.platform, version: release.version)
  end

  it "reads the failed lines since a time, the queued images and the newest line" do
    software = release.software
    old = described_class.create!(direction: "outbound", status: "failed", sync_peer: peer, software: software, created_at: 2.days.ago)
    fresh = described_class.create!(direction: "outbound", status: "failed", sync_peer: peer, software: software)
    expect(described_class.failed_since(1.day.ago).to_a).to eq([ fresh ])
    expect(described_class.newest(software, peer, "outbound")).to eq(fresh)
    expect(described_class.newest(software, peer, "inbound")).to be_nil
    expect(described_class.all).to include(old, fresh)

    expect(described_class.images_queued?(software, peer)).to be(false)
    described_class.create!(direction: "outbound", status: "queued", step: "images", sync_peer: peer, software: software)
    expect(described_class.images_queued?(software, peer)).to be(true)
  end

  it "prunes the lines older than a time" do
    old = described_class.create!(direction: "outbound", status: "succeeded", created_at: 10.days.ago)
    fresh = described_class.create!(direction: "outbound", status: "succeeded")
    expect(described_class.prune_older_than(5.days.ago)).to eq(1)
    expect(described_class.all.to_a).to eq([ fresh ])
    expect(described_class.find_by(id: old.id)).to be_nil
  end
end
