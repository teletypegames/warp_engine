require "rails_helper"

RSpec.describe "GET /api/service", type: :request do
  after { WarpEngine::Access::Policy.reset! }

  it "names the engine and its version" do
    get "/api/service"

    json = JSON.parse(response.body)
    expect(json["engine"]).to eq("warp_engine")
    expect(json["version"]).to eq(WarpEngine::VERSION)
    expect(response.headers["WarpEngine-Version"]).to eq(WarpEngine::VERSION)
  end

  it "names the JSON shape and the catalog's page sizes" do
    allow(WarpEngine.config).to receive_messages(catalog_page_size: 24, catalog_max_page_size: 100)

    get "/api/service"

    json = JSON.parse(response.body)
    expect(json["api"]).to eq("version" => WarpEngine::API_VERSION, "catalog" => { "pageSize" => 24, "maxPageSize" => 100 })
  end

  it "lists the feeds, the catalog API first, a directory with where it is served" do
    allow(WarpEngine.config).to receive(:feeds).and_return(
      [ { key: "c64", type: "directory", platform: "c64", kind: "package", path: "directories/C64", extension: ".PRG",
          urls: [ "http://archive.example/C64" ] },
        { key: "assembly64", type: "assembly64", hosts: [ "a64.example" ] } ]
    )

    get "/api/service"

    json = JSON.parse(response.body)
    expect(json).not_to have_key("directories")
    feeds = json["feeds"]
    expect(feeds.map { |feed| feed.values_at("key", "type") })
      .to eq([ %w[wecp wecp], %w[forks forks], %w[c64 directory], %w[assembly64 assembly64] ])
    expect(feeds.map { |feed| feed["audience"] }.uniq).to eq(%w[public])
    expect(feeds.first).to include("capabilities" => %w[dynamic], "version" => WarpEngine::API_VERSION)
    expect(feeds[1]).to include("capabilities" => %w[dynamic pushing receiving], "version" => 1)
    expect(feeds[2]).to include("capabilities" => %w[static], "version" => 3, "platforms" => [ "c64" ], "kinds" => [ "package" ], "layout" => "flat",
                                  "index" => "INDEX.TXT", "urls" => [ "http://archive.example/C64" ])
    expect(feeds.last).to include("hosts" => [ "a64.example" ], "path" => "/leet/search", "platforms" => [ "c64" ])
  end

  it "names the store registry, or null where it is off" do
    get "/api/service"
    expect(JSON.parse(response.body)["stores"]).to eq("url" => "http://www.example.com/api/stores")

    allow(WarpEngine.config).to receive(:store_registry).and_return(:none)
    get "/api/service"
    expect(JSON.parse(response.body)["stores"]).to be_nil
  end

  it "reports an open catalog as ungated and offering no sign-in" do
    get "/api/service"

    json = JSON.parse(response.body)
    expect(json["catalog"]).to eq("gated" => false)
    expect(json["auth"]).to be_nil
  end

  it "reports a configured policy as a catalog that can gate" do
    policy = Class.new do
      def visible_software_scope(subject: nil) = WarpEngine::Catalog::Software.all
      def access_for(software:, subject: nil) = WarpEngine::Access::OPEN
      def authorize_download(asset: nil, subject: nil, request: nil) = WarpEngine::Access::Grant::OPEN
    end.new
    allow(WarpEngine.config).to receive(:access_policy).and_return(policy)

    get "/api/service"

    expect(JSON.parse(response.body)["catalog"]).to eq("gated" => true)
  end

  describe "with a client identity configured" do
    before do
      allow(WarpEngine.config).to receive(:access_token_owner_class).and_return("TestOwner")
      allow(WarpEngine.config).to receive(:identity_verification_url).and_return("/devices")
    end

    it "describes the device flow, so a client needs no addresses of its own" do
      get "/api/service"

      auth = JSON.parse(response.body)["auth"]
      expect(auth["schemes"]).to eq([ "bearer" ])
      expect(auth["device"]["authorizeUrl"]).to eq("http://www.example.com/api/auth/device")
      expect(auth["device"]["tokenUrl"]).to eq("http://www.example.com/api/auth/device/token")
      expect(auth["device"]["revokeUrl"]).to eq("http://www.example.com/api/auth/token")
      expect(auth["device"]["interval"]).to eq(5)
    end

    it "makes a configured path absolute against the request" do
      get "/api/service"

      expect(JSON.parse(response.body)["auth"]["device"]["verificationUrl"])
        .to eq("http://www.example.com/devices")
    end

    it "leaves an absolute verification URL alone" do
      allow(WarpEngine.config).to receive(:identity_verification_url)
        .and_return("https://accounts.example.org/devices")

      get "/api/service"

      expect(JSON.parse(response.body)["auth"]["device"]["verificationUrl"])
        .to eq("https://accounts.example.org/devices")
    end
  end
end
