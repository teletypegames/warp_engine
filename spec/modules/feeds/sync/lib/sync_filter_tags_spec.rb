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
    expect(reason(denied_tags: %w[content:ai_generated])).to eq("content:ai_generated is in denied_tags")
    expect(reason(denied_tags: %w[content:handwritten])).to be_nil
  end

  it "lets through only a software carrying one of the allowed tag values" do
    expect(reason(allowed_tags: %w[content:handwritten])).to eq("none of its tags is in allowed_tags")
    expect(reason(allowed_tags: %w[content:handwritten origin:original])).to be_nil
  end
end
