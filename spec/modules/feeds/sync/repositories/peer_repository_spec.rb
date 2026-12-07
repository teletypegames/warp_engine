require "rails_helper"
require_relative "../../../../support/sync_helpers"

RSpec.describe WarpEngine::Feeds::Sync::PeerRepository do
  include SyncHelpers

  let!(:beta) { sync_peer(label: "Beta") }
  let!(:alpha) { sync_peer(label: "Alpha", outbound_enabled: false, inbound_enabled: true) }
  let!(:gone) { sync_peer(label: "Gone").tap(&:soft_delete!) }

  it "reads the kept peers, by label, and tells whether there are any" do
    expect(described_class.kept).to contain_exactly(alpha, beta)
    expect(described_class.by_label.to_a).to eq([ alpha, beta ])
    expect(described_class.any_kept?).to be(true)
    expect(described_class.new(WarpEngine::Feeds::Sync::Peer.none).any_kept?).to be(false)
  end

  it "finds a kept peer, raising or answering nil for a deleted one" do
    expect(described_class.find_kept(beta.id)).to eq(beta)
    expect { described_class.find_kept(gone.id) }.to raise_error(ActiveRecord::RecordNotFound)
    expect(described_class.find_kept_by_id(alpha.id)).to eq(alpha)
    expect(described_class.find_kept_by_id(gone.id)).to be_nil
  end

  it "reads the outbound peers, narrowed to ids when given" do
    other = sync_peer(label: "Another")
    expect(described_class.outbound).to contain_exactly(beta, other)
    expect(described_class.outbound(ids: [ other.id, alpha.id ]).to_a).to eq([ other ])
    expect(described_class.outbound(ids: []).count).to eq(2)
    expect(described_class.outbound_by_label.to_a).to eq([ other, beta ])
  end

  it "reads the inbound peers an owner paired" do
    owner = create(:test_owner, name: "pairer")
    mine = described_class.create!(label: "Mine", inbound_enabled: true, outbound_enabled: false, created_by: owner)
    described_class.create!(label: "Off", inbound_enabled: false, outbound_enabled: false, created_by: owner)
    expect(described_class.paired_inbound(owner).to_a).to eq([ mine ])
  end
end
