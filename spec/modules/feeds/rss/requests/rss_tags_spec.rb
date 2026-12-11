require "rails_helper"
require_relative "../../../../support/tag_helpers"

RSpec.describe "Rss feed named tags", type: :request do
  include TagHelpers

  let(:definition) { { key: "news", type: "rss", title: "Acme", software_url: "https://acme.example/games/%{name}" } }

  before do
    allow(WarpEngine.config).to receive_messages(feeds: [ definition ], site_url: "https://acme.example")
    allow(WarpEngine::Feeds).to receive(:refresh)
    WarpEngine::Catalog::SoftwareStatusRepository.seed_defaults!
  end

  after { WarpEngine::Access::Policy.reset! }

  it "adds a category per tag value with its scheme and badge label" do
    software = create(:software, name: "ariadne", status: "released", category: "puzzle", tags: { origin: "original", content: "handwritten" })
    create(:release, software: software, version: "1.0.0")

    get "/api/feeds/news/releases.atom"

    categories = REXML::Document.new(response.body).root.get_elements("entry").first.get_elements("category")
    expect(categories.map { |c| [ c.attributes["term"], c.attributes["scheme"], c.attributes["label"] ] })
      .to eq([ [ "puzzle", nil, nil ], %w[original tag:origin Original], %w[handwritten tag:content Handmade] ])
  end
end
