require "rails_helper"
require_relative "../../../support/tag_helpers"

RSpec.describe WarpEngine::Catalog::TagRule do
  include TagHelpers

  let(:released_game) { create(:software, status: "released", category: "game", tags: { origin: "original" }) }
  let(:released_tool) { create(:software, status: "released", category: "tool") }
  let(:demo_game)     { create(:software, status: "demo", category: "game") }

  it "reads tag:value entries, refusing a malformed one" do
    expect(described_class.entries([ " Status:Released ", "status:released", "" ])).to eq(%w[status:released])
    expect { described_class.entries(%w[released]) }.to raise_error(ArgumentError, /not tag:value/)
  end

  it "takes any allowed value of one tag, every allowed tag, and no denied value" do
    rule = described_class.build(allow: %w[status:released status:demo category:game], deny: %w[origin:original])

    expect(rule.admits?(demo_game)).to be(true)
    expect(rule.reason(released_tool)).to eq("category:tool is not allowed")
    expect(rule.reason(released_game)).to eq("origin:original is denied")
    expect(rule.apply(WarpEngine::Catalog::Software.all)).to contain_exactly(demo_game)
  end

  it "takes none as no value of the tag" do
    untagged = create(:software, status: "released")

    expect(described_class.build(allow: %w[category:none]).apply(WarpEngine::Catalog::Software.all)).to contain_exactly(untagged)
    expect(described_class.build(deny: %w[category:none]).reason(untagged)).to eq("category:none is denied")
  end

  it "names the entries the catalog does not declare" do
    expect(described_class.build(allow: %w[status:released status:gold mode:solo category:none]).unknown).to eq(%w[status:gold mode:solo])
  end

  it "lets everything through when empty" do
    expect(described_class.build).to be_empty
    expect(described_class.build.apply(WarpEngine::Catalog::Software.all)).to contain_exactly(released_game, released_tool, demo_game)
  end
end

RSpec.describe WarpEngine::Catalog::Audiences do
  include TagHelpers

  it "denies development by default, takes the host's rule over it and the admin's over both" do
    expect(described_class.rule(:public).to_h).to eq(allow: [], deny: %w[status:development])

    WarpEngine.config.audience(:public, deny: %w[status:demo])
    expect(described_class.rule(:public).deny).to eq(%w[status:demo])
    expect(described_class.source(:public)).to eq(:code)

    WarpEngine::Catalog::AudienceService.new.update(key: "public", allow: %w[category:game], deny: [])
    expect(described_class.rule(:public).to_h).to eq(allow: %w[category:game], deny: [])
    expect(described_class.source(:public)).to eq(:admin)

    WarpEngine::Catalog::AudienceService.new.reset(key: "public")
    expect(described_class.rule(:public).deny).to eq(%w[status:demo])
  end

  it "has an empty default on a catalog without the development status" do
    WarpEngine.config.remove_tag(:status)

    expect(described_class.rule(:clients)).to be_empty
  end

  it "refuses an audience it does not know, in the code and in the admin" do
    expect { WarpEngine.config.audience(:shops, deny: %w[status:demo]) }.to raise_error(ArgumentError, /audience/)
    expect { described_class.rule(:shops) }.to raise_error(ArgumentError, /audience must be one of/)
    expect(WarpEngine::Catalog::AudienceRule.new(key: "public", deny: %w[status:gold])).not_to be_valid
  end
end
