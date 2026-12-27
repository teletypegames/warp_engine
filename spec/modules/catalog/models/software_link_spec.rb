require "rails_helper"

RSpec.describe WarpEngine::Catalog::SoftwareLink do
  let(:software) { create(:software) }

  it "is a labelled page of a software" do
    link = described_class.create!(software: software, label: "Site", url: "https://example.org")

    expect(software.reload.links).to eq([ link ])
  end

  it "needs a URL, and a label only when the URL gives none" do
    expect(described_class.new(software: software, label: "Site")).not_to be_valid
    expect(described_class.new(software: software, url: "not an address")).not_to be_valid
  end

  it "fills an empty label in from the URL, follows a changed URL with it, and keeps a given one" do
    WarpEngine.config.external_stores = [ "https://itch.io", { "https://plus4world.com" => "Plus4World" } ]
    urls = %w[https://www.plus4world.com/software/1 https://studio.itch.io/game https://www.example.org/x]
    links = urls.map { |url| described_class.create!(software: software, label: "", url: url) }
    expect(links.map(&:label)).to eq(%w[Plus4World itch.io example.org])

    links.last.update!(url: "https://plus4world.com/software/2")
    expect(links.last.label).to eq("Plus4World")

    links.first.update!(label: "Our page")
    links.first.update!(url: "https://itch.io/x")
    expect(links.first.label).to eq("Our page")
  ensure
    WarpEngine.config.external_stores = []
  end

  it "stamps the time when the carried release changes" do
    link = described_class.create!(software: software, url: "https://example.org")
    link.update!(carried_release_id: create(:release, software: software).id)
    expect(link.carried_at).to be_present

    link.update!(carried_release_id: "")
    expect(link.carried_at).to be_nil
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
