require "rails_helper"

RSpec.describe WarpEngine::Catalog::StoreUpdateService do
  subject(:service) { described_class.new }

  before do
    WarpEngine.config.storefront(:csdb, label: "CSDb", url: "https://csdb.dk", track_updates: true)
    WarpEngine.config.storefront(:tic80, label: "TIC-80.com", url: "https://tic80.com")
  end

  after { WarpEngine.config.storefronts.clear }

  let(:software) { create(:software, name: "hexium") }
  let!(:old) { create(:release, software: software, version: "1.0", created_at: 2.days.ago) }
  let!(:latest) { create(:release, software: software, version: "1.2", created_at: 1.day.ago) }
  let!(:link) { WarpEngine::Catalog::SoftwareLink.create!(software: software, label: "CSDb", url: "https://csdb.dk/release/?id=1", kind: "store", storefront: "csdb") }

  it "takes track_updates from the storefront unless it is given" do
    plain = WarpEngine::Catalog::SoftwareLink.create!(software: software, label: "TIC", url: "https://tic80.com/x", kind: "store", storefront: "tic80")
    given = WarpEngine::Catalog::SoftwareLink.create!(software: software, label: "TIC2", url: "https://tic80.com/y", kind: "store", storefront: "tic80", track_updates: true)
    other = WarpEngine::Catalog::SoftwareLink.create!(software: software, label: "Home", url: "https://example.org")

    expect([ link.track_updates, plain.track_updates, given.track_updates, other.track_updates ]).to eq([ true, false, true, false ])
    expect(other.tap { |l| l.track_updates = true }).not_to be_valid
  end

  it "lists a link as due until the latest stable release is carried, and again after a new one" do
    expect(service.rows.map { |row| [ row.link.id, row.latest.version, row.carried ] }).to eq([ [ link.id, "1.2", nil ] ])

    service.carry!(link_id: link.id, release_id: latest.id)
    expect(service.rows).to be_empty
    expect(service.rows(all: true).map(&:updated)).to eq([ true ])
    expect(link.reload).to be_updated

    create(:release, software: software, version: "1.3-beta.1", created_at: 1.hour.ago)
    expect(service.rows).to be_empty

    create(:release, software: software, version: "1.3", created_at: 1.minute.ago)
    expect(service.rows.map { |row| [ row.latest.version, row.carried.version ] }).to eq([ [ "1.3", "1.2" ] ])
  end

  it "refuses a release that is not the latest, keeps the link of another software apart, and takes a tick back" do
    expect { service.carry!(link_id: link.id, release_id: old.id) }.to raise_error(described_class::NotLatest)

    stranger = create(:release, software: create(:software), version: "9.0")
    link.carried_release = stranger
    expect(link).not_to be_valid

    service.carry!(link_id: link.id, release_id: latest.id)
    row = service.uncarry!(link_id: link.id)
    expect([ row.carried, row.updated, link.reload.carried_at ]).to eq([ nil, false, nil ])
  end

  it "leaves out a software without a stable release and filters by storefront" do
    lonely = create(:software, name: "lonely")
    create(:release, software: lonely, version: "dev-abc123")
    WarpEngine::Catalog::SoftwareLink.create!(software: lonely, label: "CSDb", url: "https://csdb.dk/x", kind: "store", storefront: "csdb")

    expect(service.rows(all: true).map { |row| row.link.software.name }).to eq([ "hexium" ])
    expect(service.rows(storefront: "tic80")).to be_empty
  end

  it "lists a link as due again when the carried release is deleted" do
    service.carry!(link_id: link.id, release_id: latest.id)
    latest.soft_delete!

    expect(service.rows.map { |row| [ row.latest.version, row.carried&.version ] }).to eq([ [ "1.0", "1.2" ] ])
  end
end
