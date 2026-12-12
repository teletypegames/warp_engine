require "rails_helper"
require_relative "../../../../support/sync_helpers"
require_relative "../../../../support/tag_helpers"

RSpec.describe WarpEngine::Feeds::Sync::Filter do
  include SyncHelpers
  include TagHelpers

  let(:software) { create(:software, name: "ariadne", platform: "c64", status: "released", tags: { origin: "original", content: "ai_generated" }) }
  let(:release) { build(:release, software: software, version: "1.0.0") }

  def reason(**settings) = described_class.new(sync_config(**settings).outbound).reason(release)

  it "holds back a software carrying a denied tag value" do
    expect(reason(denied_tags: %w[content:ai_generated])).to eq("content:ai_generated is denied by denied_tags")
    expect(reason(denied_tags: %w[content:handwritten])).to be_nil
  end

  it "lets through a software matching one allowed value of every tag the list names" do
    expect(reason(allowed_tags: %w[content:handwritten])).to eq("content:ai_generated is not allowed by allowed_tags")
    expect(reason(allowed_tags: %w[content:handwritten content:ai_generated origin:original])).to be_nil
    expect(reason(allowed_tags: %w[content:ai_generated origin:adaptation])).to eq("origin:original is not allowed by allowed_tags")
  end

  it "filters by the builtin status and category like any tag" do
    expect(reason(allowed_tags: %w[status:released category:none])).to be_nil
    expect(reason(denied_tags: %w[status:released])).to eq("status:released is denied by denied_tags")
  end
end
