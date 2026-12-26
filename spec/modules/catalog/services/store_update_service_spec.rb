require "rails_helper"

RSpec.describe WarpEngine::Catalog::StoreUpdateService do
  subject(:service) { described_class.new }

  before { WarpEngine.config.external_stores = [ "https://csdb.dk", "https://tic80.com" ] }
  after { WarpEngine.config.external_stores = [] }

  let(:software) { create(:software, name: "hexium") }
  let!(:old) { create(:release, software: software, version: "1.0", created_at: 2.days.ago) }
  let!(:latest) { create(:release, software: software, version: "1.2", created_at: 1.day.ago) }
  let!(:link) { WarpEngine::Catalog::SoftwareLink.create!(software: software, label: "CSDb", url: "https://csdb.dk/release/?id=1") }

  it "leaves plain links out and refuses to tick one off" do
    plain = WarpEngine::Catalog::SoftwareLink.create!(software: software, label: "Home", url: "https://example.org")

    expect(service.rows(all: true).map(&:link)).to eq([ link ])
    expect { service.carry!(link_id: plain.id, release_id: latest.id) }.to raise_error(ActiveRecord::RecordNotFound)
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

  it "leaves out a software without a stable release and filters by the store" do
    lonely = create(:software, name: "lonely")
    create(:release, software: lonely, version: "dev-abc123")
    WarpEngine::Catalog::SoftwareLink.create!(software: lonely, label: "CSDb", url: "https://csdb.dk/x")

    expect(service.rows(all: true).map { |row| row.link.software.name }).to eq([ "hexium" ])
    expect(service.rows(base_url: "https://csdb.dk").size).to eq(1)
    expect(service.rows(base_url: "https://tic80.com")).to be_empty
    expect(service.store_base_urls).to eq([ "https://csdb.dk", "https://tic80.com" ])
  end

  it "lists a link as due again when the carried release is deleted" do
    service.carry!(link_id: link.id, release_id: latest.id)
    latest.soft_delete!

    expect(service.rows.map { |row| [ row.latest.version, row.carried&.version ] }).to eq([ [ "1.0", "1.2" ] ])
  end
end
