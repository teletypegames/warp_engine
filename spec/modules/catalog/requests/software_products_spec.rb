require "rails_helper"

RSpec.describe "GET /api/software products", type: :request do
  let!(:tic) { create(:software, name: "impostor", title: "Definitely not an Impostor", platform: "tic80") }
  let!(:c64) { create(:software, name: "impostor-c64", title: "Definitely not an Impostor C64", platform: "c64", product: "impostor") }
  let!(:alone) { create(:software, name: "hexium", title: "Hexium", platform: "c64") }

  before do
    create(:release, software: tic, version: "1.0")
    create(:release, software: c64, version: "1.2.0")
  end

  def entry(json, name) = json["softwares"].find { |sw| sw["software"]["name"] == name }["software"]

  it "puts the other variants on every variant, the main one first, in one query" do
    get "/api/software"

    json = JSON.parse(response.body)
    expected = { "key" => "impostor", "title" => "Definitely not an Impostor",
                 "softwares" => [ { "name" => "impostor", "title" => "Definitely not an Impostor", "platform" => "tic80", "latestVersion" => "1.0" },
                                  { "name" => "impostor-c64", "title" => "Definitely not an Impostor C64", "platform" => "c64", "latestVersion" => "1.2.0" } ] }
    expect(entry(json, "impostor")["product"]).to eq(expected)
    expect(entry(json, "impostor-c64")["product"]).to eq(expected)
    expect(entry(json, "hexium")["product"]).to be_nil
    expect(json["api"]).to eq(14)
  end

  it "filters to the variants of one product" do
    get "/api/software", params: { product: "impostor" }

    expect(JSON.parse(response.body)["softwares"].map { |sw| sw["software"]["name"] }).to contain_exactly("impostor", "impostor-c64")
  end

  it "lists only the variants the caller may see" do
    c64.update!(status: "demo")

    get "/api/software", params: { deny: "status:demo" }

    expect(entry(JSON.parse(response.body), "impostor")["product"]).to be_nil
  end

  it "links only the variants of the main variant's owner" do
    c64.update!(owner_type: "TestOwner", owner_id: create(:test_owner).id)

    get "/api/software"

    expect(entry(JSON.parse(response.body), "impostor-c64")["product"]).to be_nil
  end

  it "links nothing while the main variant is not in the catalog, and drops a product naming itself" do
    tic.soft_delete!
    other = create(:software, name: "solo", product: "solo")

    get "/api/software"

    expect(entry(JSON.parse(response.body), "impostor-c64")["product"]).to be_nil
    expect(other.reload.product).to be_nil
  end
end
