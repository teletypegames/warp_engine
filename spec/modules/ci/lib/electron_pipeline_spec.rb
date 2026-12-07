require "rails_helper"
require_relative "../../../support/pipeline_helpers"

RSpec.describe "The electron pipeline" do
  def render(options: {})
    WarpEngine::Ci::Woodpecker::PipelineConfig
      .new(platforms: { "electron" => { builder: "registry.example/electron-builder:1", tools: "registry.example/ci-tools:1" } })
      .render(platform: "electron", name: "mystore", update_server: "https://games.example", options: options)
  end

  let(:yaml) { render }
  let(:steps) { YAML.safe_load(yaml)["steps"].to_h { |step| [ step["name"], step ] } }

  it "builds Linux, then Windows, in the builder image, then uploads, publishes and tags, without a check step by default" do
    expect(steps.keys).to eq(%w[version binaries docs upload publish tag])
    expect(steps["binaries"]).to include("image" => "registry.example/electron-builder:1", "pull" => true)
  end

  it "runs none of the app's scripts or build hooks, and packages with the project's electron-builder" do
    expect(yaml).not_to include("npm run")
    expect(yaml).to include("npm ci --ignore-scripts", "--config .warp-builder.json", "delete config[key]", "npx --no-install electron-builder --linux AppImage --x64",
                            "electron-builder --win nsis --x64", "warp_target '-linux-x64.zip' required electron_linux",
                            "warp_target '-win-x64.zip' optional electron_windows")
  end

  it "compiles with tsc and bundles the preload and the renderer with esbuild for entry: tsc" do
    commands = YAML.safe_load(render(options: { "entry" => "tsc" }))["steps"].find { |step| step["name"] == "binaries" }["commands"].join

    expect(commands).to include("npx --no-install tsc -p tsconfig.build.json", "esbuild src/preload/preload.ts", "esbuild src/renderer/main.ts")
    expect(yaml).not_to include("tsconfig.build.json")
  end

  it "turns the root alias of the compiled main process into relative requires for entry: tsc" do
    commands = YAML.safe_load(render(options: { "entry" => "tsc" }))["steps"].find { |step| step["name"] == "binaries" }["commands"].join
    script = commands[/node -e '(const fs = require\("fs"\), path.*?)'\n/m, 1]
    expect(script).not_to be_nil
    skip "no node on this machine" unless system("node", "--version", out: File::NULL)
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "build/main"))
      FileUtils.mkdir_p(File.join(dir, "build/domain/model"))
      File.write(File.join(dir, "build/main/main.js"), %(const a = require("@/domain/model/host");\nconst b = require('@/main/menu');\nconst c = require("electron");\n))
      system("node", "-e", script, chdir: dir, exception: true)
      expect(File.read(File.join(dir, "build/main/main.js"))).to eq(%(const a = require("../domain/model/host");\nconst b = require('./menu');\nconst c = require("electron");\n))
    end
  end

  it "checks with tsc and eslint when the marker asks" do
    check = YAML.safe_load(render(options: { "typecheck" => "tsc", "lint" => "eslint" }))["steps"].find { |step| step["name"] == "check" }

    expect(check["commands"].join).to include("npm ci --ignore-scripts", "npx --no-install tsc --noEmit -p tsconfig.json", "npx --no-install eslint .")
  end

  it "leaves the Windows installer out where Wine cannot start" do
    expect(steps["binaries"]["commands"].join).to include("wine cmd /c exit", "warp_target '-win-x64.zip' optional")
  end

  it "reads the version from package.json" do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "package.json"), %({\n  "name": "mystore",\n  "version": "3.4.0",\n  "dependencies": {}\n}\n))
      version = IO.popen([ "sh", "-c", WarpEngine::Platform.find("electron").version_source ], chdir: dir, &:read)

      expect(version.strip).to eq("3.4.0")
    end
  end

  it "uploads the Linux zip always, the Windows zip when there is one, and the metadata" do
    calls, status = run_with_fake_curl(step_script(yaml, "upload"),
                                       files: { "we.metadata.json" => %({"name": "mystore"}),
                                                "mystore-3.4.0-linux-x64.zip" => "linux" },
                                       version: "3.4.0")

    expect(status).to be_success
    expect(uploaded_files(calls)).to contain_exactly("mystore-3.4.0-linux-x64.zip", "mystore-3.4.0.metadata.json")
  end

  it "tells the tools that the version lives in package.json" do
    description = WarpEngine::Platform::DescriptionService.new.describe(WarpEngine::Platform.find("electron"))

    expect(description["version"]).to include("source" => "command", "file" => "package.json")
  end

  it "expects the macOS kinds without building them" do
    platform = WarpEngine::Platform.find("electron")

    expect(platform.kind_specs.reject(&:built).map { |spec| spec.kind.name }).to eq(%w[mac_x64 mac_arm64])
  end
end
