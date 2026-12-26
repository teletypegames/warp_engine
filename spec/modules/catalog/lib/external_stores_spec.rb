require "rails_helper"

RSpec.describe WarpEngine::Catalog::ExternalStores do
  before { WarpEngine.config.external_stores = [ "https://itch.io/", "https://example.org/shop" ] }
  after { WarpEngine.config.external_stores = [] }

  it "finds the store of a page on its host, on a subdomain and within its path" do
    pages = %w[https://itch.io/game http://www.itch.io https://studio.itch.io/game?x=1 https://example.org/shop/7]

    expect(pages.map { |page| described_class.base_url_of(page) }).to eq([ "https://itch.io" ] * 3 + [ "https://example.org/shop" ])
  end

  it "takes no other page for a store's" do
    pages = [ "https://notitch.io/game", "https://itch.io.example.net/x", "https://example.org/shopping", "https://example.net/?to=https://itch.io/x", nil ]

    expect(pages.filter_map { |page| described_class.base_url_of(page) }).to be_empty
  end

  it "takes only web addresses in the configuration" do
    expect { WarpEngine.config.external_stores = [ "itch.io" ] }.to raise_error(ArgumentError, /itch\.io/)
  end
end
