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

  it "takes the store's base URL from the page unless it is given, and keeps none on a plain link" do
    page = "https://csdb.dk/release/?id=1"
    store = described_class.create!(software: software, label: "CSDb", url: page, store: true)
    given = described_class.create!(software: software, label: "itch.io", url: "https://studio.itch.io/game", store: true, base_url: " https://itch.io/ ")
    plain = described_class.create!(software: software, label: "Site", url: page, base_url: "https://csdb.dk")

    expect([ store.base_url, given.base_url, plain.base_url ]).to eq([ "https://csdb.dk", "https://itch.io", nil ])
    expect(described_class.new(software: software, label: "CSDb", url: page, store: true, base_url: "csdb.dk")).not_to be_valid
    expect(store.tap { |link| link.update!(store: false) }.base_url).to be_nil
  end

  it "says in the catalog which link is a store page" do
    described_class.create!(software: software, label: "CSDb", url: "https://csdb.dk/x", store: true)

    links = WarpEngine::Catalog::SoftwareLinkSerializer.render_as_hash(software.links.reload)
    expect(links.first).to include(store: true, baseUrl: "https://csdb.dk")
  end

  it "leaves the soft-deleted links out of the software's" do
    described_class.create!(software: software, label: "Site", url: "https://example.org").soft_delete!

    expect(software.reload.links).to be_empty
  end
end
