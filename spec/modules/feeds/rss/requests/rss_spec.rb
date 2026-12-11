require "rails_helper"

RSpec.describe "Rss feed", type: :request do
  let(:definition) { { key: "news", type: "rss", title: "Acme", software_url: "https://acme.example/games/%{name}" } }

  before do
    allow(WarpEngine.config).to receive_messages(feeds: [ definition ], site_url: "https://acme.example")
    allow(WarpEngine::Feeds).to receive(:refresh)
    WarpEngine::Catalog::SoftwareStatusRepository.seed_defaults!
  end

  after { WarpEngine::Access::Policy.reset! }

  def software(name, platform: "c64", status: "released", at: Time.utc(2026, 11, 1))
    create(:software, name: name, title: name.titleize, platform: platform, status: status, created_at: at,
                      desc: "About #{name}.")
  end

  def entries
    REXML::Document.new(response.body).root.get_elements("entry")
  end

  def we(entry, name) = entry.elements["we:#{name}"]&.text

  it "lists the releases newest first with the we: fields, and leaves out what may not go out" do
    ariadne = software("ariadne")
    create(:release, software: ariadne, version: "1.0.0", created_at: Time.utc(2026, 11, 2))
    create(:release, software: ariadne, version: "1.1.0-beta.1", created_at: Time.utc(2026, 11, 3))
    create(:release, software: ariadne, version: "dev-abc1234", created_at: Time.utc(2026, 11, 4))
    hidden = software("hidden", status: "development")
    create(:release, software: hidden, version: "0.1.0", created_at: Time.utc(2026, 11, 5))

    get "/api/feeds/news/releases.atom"

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("application/atom+xml")
    expect(entries.map { |e| e.elements["title"].text }).to eq([ "Ariadne 1.1.0-beta.1", "Ariadne 1.0.0" ])
    first = entries.first
    expect(we(first, "kind")).to eq("release")
    expect(we(first, "software")).to eq("ariadne")
    expect(we(first, "channel")).to eq("beta")
    expect(we(first, "platform")).to eq("c64")
    expect(first.elements["link"].attributes["href"]).to eq("https://acme.example/games/ariadne")

    get "/api/feeds/news/releases.atom?channel=stable"
    expect(entries.map { |e| we(e, "version") }).to eq(%w[1.0.0])
  end

  it "serves the new software, one software and one platform" do
    create(:release, software: software("ariadne", at: Time.utc(2026, 10, 1)), version: "1.0.0")
    create(:release, software: software("tetris", platform: "tic80", at: Time.utc(2026, 10, 2)), version: "2.0.0")

    get "/api/feeds/news/software.atom"
    expect(entries.map { |e| we(e, "software") }).to eq(%w[tetris ariadne])
    expect(we(entries.first, "kind")).to eq("software")

    get "/api/feeds/news/software/ariadne.atom"
    expect(entries.map { |e| we(e, "software") }).to eq(%w[ariadne])

    get "/api/feeds/news/platform/tic80.atom"
    expect(entries.map { |e| we(e, "software") }).to eq(%w[tetris])
  end

  it "answers only for a configured rss feed" do
    get "/api/feeds/other/releases.atom"
    expect(response).to have_http_status(:not_found)
  end

  it "lists itself in the service descriptor" do
    get "/api/service"
    feed = JSON.parse(response.body).dig("data", "feeds")&.find { |f| f["key"] == "news" } ||
           JSON.parse(response.body)["feeds"]&.find { |f| f["key"] == "news" }
    expect(feed).to include("type" => "rss", "feeds" => { "releases" => "/api/feeds/news/releases.atom",
                                                          "software" => "/api/feeds/news/software.atom" })
  end
end
