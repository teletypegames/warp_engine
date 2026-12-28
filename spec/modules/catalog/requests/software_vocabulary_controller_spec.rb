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
    WarpEngine.config.audience(:clients, allow: [], deny: %w[status:demo])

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

  describe "in more languages" do
    before do
      WarpEngine.configure do
        locales :en, :hu
        tag :origin, label: { en: "Origin", hu: "Eredet" }, description: "Whose idea it is" do
          value :original, label: { en: "Original idea", hu: "Eredeti ötlet" }, badge_label: { en: "Original", hu: "Eredeti" }, abbr: "ORIG"
          value :fan, label: "Fan work", abbr: "FAN"
        end
      end
    end

    def vocabulary_in(language)
      get "/api/software/vocabulary", params: { lang: language }
      JSON.parse(response.body)
    end

    it "answers in the default language without lang" do
      json = vocabulary

      expect(json["lang"]).to eq("en")
      expect(json["tags"].first).to include("label" => "Origin")
    end

    it "answers in the asked language, a text without a translation in the default one" do
      json = vocabulary_in("hu")
      origin = json["tags"].first

      expect(json["lang"]).to eq("hu")
      expect(json["statuses"].first).to include("key" => "released", "label" => "Kiadott", "badgeLabel" => "Kiadott", "abbr" => "REL")
      expect(origin).to include("label" => "Eredet", "description" => "Whose idea it is")
      expect(origin["values"].map { |value| value.values_at("label", "badgeLabel") }).to eq([ [ "Eredeti ötlet", "Eredeti" ], [ "Fan work", "Fan work" ] ])
    end

    it "takes a regional code, and reads the default for a language it does not have" do
      expect(vocabulary_in("hu-HU")["lang"]).to eq("hu")
      expect(vocabulary_in("de")["lang"]).to eq("en")
    end
  end

  it "has no statuses or categories, and an open clients rule, on a catalog without those tags" do
    WarpEngine.config.remove_tag(:status)
    WarpEngine.config.remove_tag(:category)

    json = vocabulary

    expect(json.values_at("statuses", "categories")).to eq([ [], [] ])
    expect(json["audiences"]).to eq("clients" => { "allow" => [], "deny" => [] })
  end
end
