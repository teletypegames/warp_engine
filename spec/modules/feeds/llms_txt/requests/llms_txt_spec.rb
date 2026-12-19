require "rails_helper"

RSpec.describe "llms_txt feed", type: :request do
  let(:definition) do
    { key: "llms", type: "llms_txt", title: "Acme Games", summary: "Retro games.",
      software_url: "https://acme.example/games/%{name}",
      sections: [ { title: "Games", links: [ { title: "Catalog", url: "https://acme.example/games", description: "every game" } ] } ] }
  end

  before do
    allow(WarpEngine.config).to receive_messages(feeds: [ definition ], site_url: "https://acme.example")
    allow(WarpEngine::Feeds).to receive(:refresh)
  end

  after { WarpEngine::Access::Policy.reset! }

  def software(name, status: "released")
    create(:software, name: name, title: name.titleize, platform: "c64", status: status, desc: "About #{name}.")
  end

  it "serves the index: title, summary, the host's sections and the catalog API" do
    get "/llms.txt"

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("text/markdown")
    body = response.body
    expect(body).to start_with("# Acme Games\n\n> Retro games.\n")
    expect(body).to include("## Games\n\n- [Catalog](https://acme.example/games): every game")
    expect(body).to include("- [Service descriptor](http://www.example.com/api/service)")
    expect(body).to include("- [Full catalog](http://www.example.com/llms-full.txt)")
    expect(body.index("## Games")).to be < body.index("## Catalog API")
  end

  it "adds every title the public rule lets out to the full document, with its newest listed release" do
    ariadne = software("ariadne")
    create(:release, software: ariadne, version: "1.0.0", created_at: Time.utc(2026, 11, 2))
    create(:release, software: ariadne, version: "dev-abc1234", created_at: Time.utc(2026, 11, 4))
    create(:release, software: software("hidden", status: "development"), version: "0.1.0")

    get "/llms-full.txt"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("### [Ariadne](https://acme.example/games/ariadne)")
    expect(response.body).to include("newest release 1.0.0 (stable, 2026-11-02)")
    expect(response.body).to include("About ariadne.")
    expect(response.body).not_to include("Hidden")
    expect(response.body).not_to include("[Full catalog]")
  end

  it "lists itself in the service descriptor" do
    get "/api/service"

    descriptor = JSON.parse(response.body)["feeds"].find { |feed| feed["key"] == "llms" }
    expect(descriptor).to include("type" => "llms_txt", "documents" => { "index" => "/llms.txt", "full" => "/llms-full.txt" })
  end

  context "without an llms_txt feed" do
    let(:definition) { { key: "news", type: "rss" } }

    it "does not answer" do
      get "/llms.txt"
      expect(response).to have_http_status(:not_found)
    end
  end

  it "refuses a link without a url" do
    feed = WarpEngine::Feeds::LlmsTxt.new("llms", sections: [ { title: "Games", links: [ { title: "Catalog" } ] } ])
    expect { feed.validate! }.to raise_error(WarpEngine::ConfigurationError, /needs a title and a url/)
  end
end
