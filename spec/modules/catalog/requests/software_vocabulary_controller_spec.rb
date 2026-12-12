require "rails_helper"

RSpec.describe "GET /api/software/vocabulary", type: :request do
  def vocabulary
    get "/api/software/vocabulary"
    JSON.parse(response.body)
  end

  it "lists the statuses of the status tag in order, with their texts and what the clients audience lets through" do
    json = vocabulary

    expect(json["api"]).to eq(WarpEngine::API_VERSION)
    expect(json["statuses"].map { |s| s["key"] }).to eq(%w[released demo development archived])
    development = json["statuses"].find { |s| s["key"] == "development" }
    expect(development).to include("label" => "In development", "abbr" => "DEV", "defaultVisible" => false, "badge" => "development")
    expect(json["audiences"]).to eq("clients" => { "allow" => [], "deny" => %w[status:development] })
  end

  it "follows an overridden clients rule in defaultVisible" do
    WarpEngine::Catalog::AudienceService.new.update(key: "clients", allow: [], deny: %w[status:demo])

    visible = vocabulary["statuses"].to_h { |s| [ s["key"], s["defaultVisible"] ] }
    expect(visible).to eq("released" => true, "demo" => false, "development" => true, "archived" => true)
  end

  it "lists the categories with how many visible softwares carry each" do
    create(:software, category: "puzzle")
    create(:software, category: "puzzle")
    create(:software, category: "arcade")

    categories = vocabulary["categories"].to_h { |c| [ c["key"], c ] }
    expect(categories["puzzle"]).to include("label" => "Puzzle", "count" => 2)
    expect(categories["arcade"]).to include("label" => "Arcade", "count" => 1)
    expect(categories["game"]).to include("count" => 0)
  end

  it "has no statuses or categories, and an open clients rule, on a catalog without those tags" do
    WarpEngine.config.remove_tag(:status)
    WarpEngine.config.remove_tag(:category)

    json = vocabulary

    expect(json.values_at("statuses", "categories")).to eq([ [], [] ])
    expect(json["audiences"]).to eq("clients" => { "allow" => [], "deny" => [] })
  end
end
