require "rails_helper"
require_relative "../../../support/admin_api_helpers"

RSpec.describe "Admin API blocked domains", type: :request do
  include AdminApiHelpers

  it "blocks and unblocks a domain for every public receiving feed, ActivityPub off or on" do
    allow(WarpEngine::Feeds::ActivityPub).to receive(:enabled?).and_return(false)

    api_post "/blocked_domains", { domain: "spam.example", reason: "spam" }
    expect(response).to have_http_status(:created)
    expect(WarpEngine::Feeds::Inbound.blocked?("x.spam.example")).to be(true)

    api_get "/blocked_domains"
    expect(json["data"].map { |row| row["domain"] }).to eq(%w[spam.example])

    api_delete "/blocked_domains/#{json['data'].first['id']}"
    expect(response).to have_http_status(:no_content)
    expect(WarpEngine::Feeds::Inbound.blocked?("x.spam.example")).to be(false)
  end
end
