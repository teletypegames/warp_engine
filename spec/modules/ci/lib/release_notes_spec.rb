require "rails_helper"
require "open3"

RSpec.describe "The release notes of the upload step" do
  before { skip "jq is not installed" unless system("command -v jq >/dev/null 2>&1") }

  def notes_after(release_notes, metadata: { "name" => "game" }, version: "1.2.0")
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "game-#{version}.metadata.json"), metadata.to_json)
      File.write(File.join(dir, "RELEASE_NOTES.md"), release_notes) if release_notes
      script = "NAME=game\nVERSION=#{version}\n" + WarpEngine::Ci::Scripts.read("notes") + "release_notes\n"
      output, status = Open3.capture2e("sh", "-c", script, chdir: dir)
      raise "release_notes failed: #{output}" unless status.success?

      JSON.parse(File.read(File.join(dir, "game-#{version}.metadata.json")))["notes"]
    end
  end

  it "takes the whole file when it is not a changelog of versions" do
    expect(notes_after("Faster ants.\n\nA new level.\n")).to eq("Faster ants.\n\nA new level.")
  end

  it "takes only the section of the version from a changelog" do
    changelog = "# Changelog\n\n## v1.2.0 - 2026-12-10\n\nFaster ants.\n\n### Fixed\n\nThe spade.\n\n## 1.1.0\n\nOld news.\n"

    expect(notes_after(changelog)).to eq("Faster ants.\n\n### Fixed\n\nThe spade.")
  end

  it "adds nothing when the changelog has no section of the version" do
    expect(notes_after("## 1.1.0\n\nOld news.\n")).to be_nil
  end

  it "keeps the notes the metadata has already" do
    expect(notes_after("New.\n", metadata: { "name" => "game", "notes" => "Own." })).to eq("Own.")
  end

  it "changes nothing without RELEASE_NOTES.md" do
    expect(notes_after(nil)).to be_nil
  end

  it "is part of the generated upload step" do
    yaml = WarpEngine::Ci::Woodpecker::PipelineConfig.new(platforms: { "godot" => { builder: "b", exporter: "e" } })
                                                     .render(platform: "godot", name: "game", update_server: "https://games.example")
    upload = YAML.safe_load(yaml)["steps"].find { |step| step["name"] == "upload" }["commands"].join("\n")

    expect(upload).to include("release_notes()", "apk add --no-cache curl jq")
  end
end
