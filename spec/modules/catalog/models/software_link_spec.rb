require "rails_helper"

RSpec.describe WarpEngine::Catalog::SoftwareLink do
  let(:software) { create(:software) }

  it "is a labelled page of a software" do
    link = described_class.create!(software: software, label: "Site", url: "https://example.org")

    expect(software.reload.links).to eq([ link ])
  end

  it "needs a label and a URL" do
    expect(described_class.new(software: software, url: "https://example.org")).not_to be_valid
    expect(described_class.new(software: software, label: "Site")).not_to be_valid
  end

  it "is a store page when its URL is under an external store, and the catalog says so" do
    WarpEngine.config.external_stores = [ "https://csdb.dk" ]
    store = described_class.create!(software: software, label: "CSDb", url: "https://csdb.dk/release/?id=1")
    plain = described_class.create!(software: software, label: "Site", url: "https://example.org")

    expect([ store.store?, store.store_base_url, plain.store?, plain.store_base_url ]).to eq([ true, "https://csdb.dk", false, nil ])
    links = WarpEngine::Catalog::SoftwareLinkSerializer.render_as_hash(software.links.reload)
    expect(links.map { |link| link.slice(:store, :baseUrl) }).to eq([ { store: true, baseUrl: "https://csdb.dk" }, { store: false, baseUrl: nil } ])
  ensure
    WarpEngine.config.external_stores = []
  end

  it "leaves the soft-deleted links out of the software's" do
    described_class.create!(software: software, label: "Site", url: "https://example.org").soft_delete!

    expect(software.reload.links).to be_empty
  end
end
