require "rails_helper"

RSpec.describe WarpEngine::Catalog::Storefronts do
  before { WarpEngine.config.storefront(:tic80, label: "TIC-80.com", url: "https://tic80.com") }
  after { WarpEngine.config.storefronts.clear }

  it "lists the declared storefronts" do
    expect(described_class.all.map(&:to_payload)).to eq([ { key: "tic80", label: "TIC-80.com", url: "https://tic80.com", position: 1 } ])
  end

  it "lets a store link name only a declared storefront" do
    software = create(:software)
    link = WarpEngine::Catalog::SoftwareLink.new(software: software, label: "TIC-80", url: "https://tic80.com/play?cart=1", kind: "store", storefront: "tic80")

    expect(link).to be_valid
    expect(link.tap { |l| l.storefront = "steam" }).not_to be_valid
    expect(link.tap { |l| l.assign_attributes(kind: "link", storefront: "tic80") }).not_to be_valid
  end

  it "serves the storefronts in the vocabulary and the link kinds in the catalog" do
    software = create(:software, status: "released")
    WarpEngine::Catalog::SoftwareLink.create!(software: software, label: "TIC-80", url: "https://tic80.com/x", kind: "store", storefront: "tic80")

    vocabulary = WarpEngine::Catalog::SoftwareService.new.vocabulary
    links = WarpEngine::Catalog::SoftwareLinkSerializer.render_as_hash(software.links.reload)

    expect(vocabulary[:storefronts]).to eq([ { key: "tic80", label: "TIC-80.com", url: "https://tic80.com", position: 1 } ])
    expect(links.first).to include(kind: "store", storefront: "tic80")
  end
end
