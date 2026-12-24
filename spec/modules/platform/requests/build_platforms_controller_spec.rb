require "rails_helper"

RSpec.describe "Build platforms endpoint", type: :request do
  let(:adapter) do
    WarpEngine::Ci::Woodpecker::Adapter.new(url: "https://ci.example.test", api_token: "wp-token",
                                            platforms: { "c64" => { builder: "registry.example/c64-builder:1" } })
  end

  before { allow(WarpEngine).to receive(:ci).and_return(adapter) }

  it "describes every platform in registry order" do
    get "/build/platforms"

    expect(response).to have_http_status(:ok)
    names = JSON.parse(response.body)["platforms"].map { |platform| platform["name"] }
    expect(names).to eq(WarpEngine::Platform.names)
  end

  it "describes a platform's kinds, metadata, web runtimes, marker and builder" do
    get "/build/platforms/c64"

    json = JSON.parse(response.body)
    expect(json).to include("name" => "c64", "label" => "C64", "releaseRule" => nil, "tooling" => {})
    expect(json["kinds"].first).to include("name" => "package", "upload" => "NAME-VERSION.prg",
                                                "uploads" => %w[NAME-VERSION.prg NAME-VERSION.d64], "required" => true)
    expect(json["metadata"]).to include("format" => "json", "file" => "we.metadata.json")
    expect(json["files"]).to include({ "path" => "main.asm", "alternatives" => [], "folder" => false, "need" => "required",
                                       "why" => "the program ACME assembles", "when" => { "build" => [ nil, "acme" ] } })
    expect(json["version"]).to eq("source" => "metadata", "command" => nil, "file" => nil)
    expect(json["web"].first).to include("key" => "emulatorjs", "runtime" => "emulatorjs", "default" => true)
    expect(json["ci"]).to eq("adapter" => "Woodpecker", "served" => true, "builder" => "registry.example/c64-builder:1",
                             "marker" => { "file" => ".woodpecker.yaml", "content" => "platform: c64\n" })
  end

  it "lists the marker options each platform takes" do
    get "/build/platforms/c64"
    options = JSON.parse(response.body)["options"].to_h { |option| [ option["name"], option["values"] ] }
    expect(options).to eq("release" => %w[push tag], "disable" => %w[docs win_x64 linux_x64 mac_arm64 web stores], "build" => %w[acme oscar64 cc65],
                          "optimize" => %w[0 1 2 3 size], "outline" => %w[on], "net" => %w[ip65], "media" => %w[prg d64],
                          "format" => %w[clang-format], "test" => %w[host all], "sources" => [], "programs" => [])

    get "/build/platforms/golang"
    expect(JSON.parse(response.body)["options"].map { |option| option["name"] }).to eq(%w[release app disable lint])

    labelled = JSON.parse(response.body)["options"].to_h { |option| [ option["name"], option.values_at("label", "group") ] }
    expect(labelled).to include("release" => %w[Release release], "app" => [ "Program kind", "build" ], "lint" => %w[Lint check])

    get "/build/platforms/dos"
    programs = JSON.parse(response.body)["options"].find { |option| option["name"] == "programs" }
    expect(programs).to include("values" => [], "pattern" => "\\A[A-Z0-9_]{1,8}\\z", "list" => 4)

    get "/build/platforms/dos"
    expect(JSON.parse(response.body)["options"].to_h { |option| [ option["name"], option["values"] ] }).to eq("disable" => %w[win_x86 docs web], "programs" => [], "format" => %w[clang-format], "test" => %w[host])
  end

  it "tells a platform whose version comes from a command and whose metadata is Lua" do
    get "/build/platforms/tic80"

    json = JSON.parse(response.body)
    expect(json["metadata"]).to include("format" => "lua", "file" => nil)
    expect(json["version"]["source"]).to eq("command")
    expect(json["ci"]).to include("served" => false, "builder" => nil)
  end

  it "passes the host's tooling through" do
    config = WarpEngine::Configuration.new
    config.platform_tooling :c64, template: "https://git.example/build/c64-tools"
    config.platform_tooling :c64, demo: "https://git.example/demos/c64-demo"
    allow(WarpEngine).to receive(:config).and_return(config)

    get "/build/platforms/c64"

    expect(JSON.parse(response.body)["tooling"]).to eq("template" => "https://git.example/build/c64-tools",
                                                       "demo" => "https://git.example/demos/c64-demo")
  end

  it "answers 404 for an unknown platform" do
    get "/build/platforms/amiga"

    expect(response).to have_http_status(:not_found)
  end

  describe "metadata schema" do
    it "serves the JSON Schema with the publish keys, the version and the web section" do
      get "/build/platforms/c64/metadata-schema"

      expect(response.media_type).to eq("application/schema+json")
      schema = JSON.parse(response.body)
      expect(schema["required"]).to eq(%w[name title version])
      expect(schema["properties"].keys).to include(*WarpEngine::Publish::MetadataReader::KEYS.map(&:to_s), "version")
      expect(schema["properties"]["category"]["enum"]).to eq(TagHelpers::SPEC_CATEGORIES)
      expect(schema["properties"]["tags"]["properties"].keys).not_to include("status", "category")
      expect(schema["properties"]["directory_name"]).to include("maxLength" => 32)
      expect(schema["properties"]["shelf_name"]).to include("deprecated" => true)
      web = schema["properties"]["web"]["properties"]
      expect(web["runtime"]["enum"]).to eq(%w[emulatorjs])
      expect(web["params"]["properties"]).to include("core" => { "type" => "string" }, "options" => { "type" => "object" })
    end

    it "leaves the version out where a command reads it" do
      get "/build/platforms/tic80/metadata-schema"

      schema = JSON.parse(response.body)
      expect(schema["required"]).to eq(%w[name title])
      expect(schema["properties"]).not_to have_key("version")
    end

    it "answers 404 for an unknown platform" do
      get "/build/platforms/amiga/metadata-schema"

      expect(response).to have_http_status(:not_found)
    end
  end
end
