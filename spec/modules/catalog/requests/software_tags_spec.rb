require "rails_helper"
require_relative "../../../support/tag_helpers"

RSpec.describe "Named tags in the catalog API", type: :request do
  include TagHelpers

  before do
    WarpEngine::Catalog::SoftwareStatusRepository.seed_defaults!
    create(:software, name: "ariadne", status: "released", tags: { origin: "original", content: "ai_assisted" })
    create(:software, name: "traffic", status: "released", tags: { origin: "adaptation" })
    create(:software, name: "rabbit", status: "released")
  end

  def json = JSON.parse(response.body)

  it "serves the tags of each software and filters on them" do
    get "/api/software"
    tags = json["softwares"].to_h { |entry| [ entry["software"]["name"], entry["software"]["tags"] ] }
    expect(tags).to eq("ariadne" => { "origin" => "original", "content" => "ai_assisted" }, "traffic" => { "origin" => "adaptation" },
                       "rabbit" => {})

    get "/api/software", params: { tag: { origin: "adaptation,original", content: "none" } }
    expect(json["softwares"].map { |entry| entry["software"]["name"] }).to eq(%w[traffic])
  end

  it "counts each tag's values against the other filters" do
    get "/api/software/facets", params: { tag: { origin: "original" } }

    expect(json["total"]).to eq(1)
    expect(json["tags"]["origin"]).to eq("original" => 1, "adaptation" => 1, "" => 1)
    expect(json["tags"]["content"]).to eq("ai_assisted" => 1)
  end

  it "lists the tags with their values, texts and counts in the vocabulary" do
    get "/api/software/vocabulary"

    origin, content = json["tags"]
    expect(origin).to include("key" => "origin", "label" => "Origin", "description" => "Original idea or adaptation?", "position" => 1)
    expect(origin["values"].map { |value| [ value["key"], value["count"] ] }).to eq([ [ "original", 1 ], [ "adaptation", 1 ] ])
    expect(content["values"][1]).to eq("key" => "ai_assisted", "label" => "AI-assisted content", "badgeLabel" => "AI-assisted",
                                       "abbr" => "AI/H", "badge" => "ai", "position" => 2, "count" => 1)
  end
end
