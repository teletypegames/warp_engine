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

  it "keeps a removed release, a removed title and a status the clients do not list by default" do
    expect(rule.reason(create(:release, software: software, version: "1.0.1", deleted_at: Time.current))).to eq("the release is removed")
    expect(rule.software_reason(create(:software, status: "released", deleted_at: Time.current))).to eq("the software is removed")
    expect(rule.software_reason(create(:software, status: "development"))).to eq("the development status is not listed")
  end

  it "takes the statuses a directory lists in place of the default" do
    concept = create(:software, status: "development")

    expect(rule.software_reason(concept, listed: %w[development])).to be_nil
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
