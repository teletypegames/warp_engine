require "rails_helper"

RSpec.describe WarpEngine::Catalog::PublicRule do
  subject(:rule) { described_class.new }

  let(:software) { create(:software, status: "released", platform: "c64") }

  it "lets a stable release of a listed, visible title out" do
    expect(rule.reason(create(:release, software: software, version: "1.0.0"))).to be_nil
  end

  it "never lets a development build out" do
    expect(rule.reason(create(:release, software: software, version: "dev-abc123"))).to eq("the dev channel never goes out")
  end

  it "keeps a removed release, a removed title and what the public audience leaves out" do
    expect(rule.reason(create(:release, software: software, version: "1.0.1", deleted_at: Time.current))).to eq("the release is removed")
    expect(rule.software_reason(create(:software, status: "released", deleted_at: Time.current))).to eq("the software is removed")
    expect(rule.software_reason(create(:software, status: "development"))).to eq("the audience rule keeps it out (status:development is denied)")
  end

  it "follows the admin's override of the public audience" do
    WarpEngine::Catalog::AudienceService.new.update(key: "public", allow: [], deny: %w[status:demo])

    expect(described_class.new.software_reason(create(:software, status: "development"))).to be_nil
    expect(described_class.new.software_reason(create(:software, status: "demo"))).to include("status:demo is denied")
  end

  it "takes a feed's own tag rule in place of the audience's" do
    concept = create(:software, status: "development")
    own = WarpEngine::Catalog::TagRule.build(allow: %w[status:development])

    expect(described_class.new(rule: own).software_reason(concept)).to be_nil
  end

  it "lets everything through the tag rule on a catalog without a status tag" do
    WarpEngine.config.remove_tag(:status)

    expect(described_class.new.software_reason(create(:software, status: nil))).to be_nil
  end

  it "keeps what the access policy hides or gates" do
    policy = instance_double(WarpEngine::Access::Policy::Open, visible_software_scope: WarpEngine::Catalog::Software.none)
    allow(WarpEngine).to receive(:access_policy).and_return(policy)
    expect(rule.software_reason(software)).to eq("the access policy hides it")

    gated = Struct.new(:gated).new(true)
    policy = instance_double(WarpEngine::Access::Policy::Open, visible_software_scope: WarpEngine::Catalog::Software.all, access_for: gated)
    allow(WarpEngine).to receive(:access_policy).and_return(policy)
    expect(rule.software_reason(software)).to eq("it is gated")
  end

  it "is the release-by-release face of a selection" do
    selection = WarpEngine::Catalog::Selection.new(platforms: %w[c64], kinds: %w[package])

    expect(selection.reason(create(:release, software: software, version: "2.0.0"))).to be_nil
    expect(selection.reason(create(:release, software: create(:software, status: "released", platform: "plus4"), version: "1.0.0")))
      .to eq("the plus4 platform is not in the selection")
  end
end
