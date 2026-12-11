require "rails_helper"
require_relative "../../../support/admin_api_helpers"
require_relative "../../../support/tag_helpers"

RSpec.describe "Admin API named tags", type: :request do
  include AdminApiHelpers
  include TagHelpers

  it "serves, changes and filters the tags of a software" do
    software = create(:software, name: "ariadne", tags: { origin: "original" })
    create(:software, name: "rabbit")

    api_patch "/softwares/#{software.id}", { tags: { content: "handwritten", origin: nil } }
    expect(response).to have_http_status(:ok)
    expect(json["data"]["tags"]).to eq("content" => "handwritten")

    api_get "/softwares", params: { tag: "content:handwritten" }
    expect(json["data"].map { |row| row["name"] }).to eq(%w[ariadne])

    api_get "/softwares", params: { tag: "content:none" }
    expect(json["data"].map { |row| row["name"] }).to eq(%w[rabbit])
  end

  it "refuses an undeclared value" do
    software = create(:software)

    api_patch "/softwares/#{software.id}", { tags: { origin: "remake" } }

    expect(response).to have_http_status(:unprocessable_content)
  end
end
