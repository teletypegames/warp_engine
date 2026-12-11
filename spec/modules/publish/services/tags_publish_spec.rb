require "rails_helper"
require_relative "../../../support/tag_helpers"

RSpec.describe "Named tags on publish" do
  include TagHelpers

  let(:recorder) { WarpEngine::Publish::Recorder.new(WarpEngine::Platform.find!("c64").definition) }

  before { WarpEngine::Catalog::SoftwareStatusRepository.seed_defaults! }

  it "sets the tags the metadata names, keeps the others and leaves out undeclared ones with a warning" do
    software = create(:software, name: "ariadne", platform: "c64", tags: { origin: "original" })
    allow(Rails.logger).to receive(:warn)

    release = recorder.record({ name: "ariadne", title: "Ariadne", tags: { content: "ai_assisted", mood: "dark", origin: nil } },
                              "1.0.0", { "package" => "ariadne-1.0.0.prg" })

    expect(release.software.reload.tags).to eq("content" => "ai_assisted")
    expect(Rails.logger).to have_received(:warn).with(a_string_including("ariadne", "mood"))
    expect(software.reload.tags).to eq("content" => "ai_assisted")
  end

  it "reads the tags of a Lua header" do
    release = recorder.record({ name: "rabbit", title: "Rabbit", tags: "origin=adaptation, content=handwritten" },
                              "1.0.0", { "package" => "rabbit-1.0.0.prg" })

    expect(release.software.tags).to eq("origin" => "adaptation", "content" => "handwritten")
  end

  it "takes the tags key from the metadata" do
    expect(WarpEngine::Publish::MetadataReader::KEYS).to include(:tags)
  end

  it "warns at /build/check about a tag or value this engine does not declare" do
    problems = WarpEngine::Publish::CheckService.new.check(platform: "c64",
                                                           metadata: { name: "rabbit", title: "Rabbit", tags: { origin: "remake", content: "handwritten" } })

    expect(problems.map(&:to_h)).to eq([ { "field" => "tags", "level" => "warning",
                                           "message" => "origin:remake is not a named tag of this engine, a publish leaves it out" } ])
  end
end
