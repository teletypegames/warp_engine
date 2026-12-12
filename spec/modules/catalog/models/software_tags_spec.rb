require "rails_helper"
require_relative "../../../support/tag_helpers"

RSpec.describe WarpEngine::Catalog::Software do
  include TagHelpers

  it "saves the named tags and reads them in the declared order" do
    software = create(:software, tags: { content: "handwritten", origin: "adaptation" })

    expect(software.reload.tags).to eq("origin" => "adaptation", "content" => "handwritten")
    expect(software.tags.keys).to eq(%w[origin content])
  end

  it "changes only the tags it names and removes one set to blank" do
    software = create(:software, tags: { origin: "original", content: "ai_generated" })

    software.update!(tags: { content: "ai_assisted" })
    expect(software.reload.tags).to eq("origin" => "original", "content" => "ai_assisted")

    software.update!(tags: { origin: nil })
    expect(software.reload.tags).to eq("content" => "ai_assisted")
    expect(WarpEngine::Catalog::SoftwareTagging.where(software_id: software.id, tag_key: %w[origin content]).count).to eq(1)
  end

  it "keeps the status and the category as builtin tags, the status required with its default" do
    software = create(:software, category: "game")

    expect(software.reload).to have_attributes(status: "development", category: "game")
    expect(software.tags).not_to have_key("status")
    expect(software.tags(builtin: true)).to include("status" => "development", "category" => "game")

    software.update!(status: "released", category: nil)
    expect(software.reload).to have_attributes(status: "released", category: nil)
    expect(software.update(status: nil)).to be(false)
    expect(software.errors[:tags]).to include("status must have a value")
    expect(build(:software, category: "shooter")).not_to be_valid
  end

  it "has neither on a catalog without the builtin tags" do
    WarpEngine.config.remove_tag(:status)
    WarpEngine.config.remove_tag(:category)

    software = create(:software, status: nil)
    expect(software.reload).to have_attributes(status: nil, category: nil)
    expect(software.tags(builtin: true)).to eq({})
  end

  it "touches the software when a tag changes, not when it stays" do
    software = create(:software, tags: { origin: "original" })
    software.update_column(:updated_at, 1.day.ago)

    software.update!(tags: { origin: "original" })
    expect(software.reload.updated_at).to be < 1.hour.ago

    software.update!(tags: { origin: "adaptation" })
    expect(software.reload.updated_at).to be > 1.hour.ago
  end

  it "refuses a tag or value the host did not declare" do
    software = build(:software, tags: { origin: "remake", mood: "dark" })

    expect(software).not_to be_valid
    expect(software.errors[:tags]).to contain_exactly("remake is not a value of origin", "mood is not a tag")
  end

  it "keeps the rows of a tag taken out of the configuration but neither serves nor refuses them" do
    software = create(:software, tags: { origin: "original", content: "handwritten" })
    WarpEngine.config.tags.delete("content")

    expect(software.reload.tags).to eq("origin" => "original")
    expect(software.update(title: "Renamed")).to be(true)
    expect(WarpEngine::Catalog::SoftwareTaggingRepository.orphans.map(&:tag_key)).to eq(%w[content])
  end

  describe ".with_tags" do
    let!(:original) { create(:software, name: "original", tags: { origin: "original", content: "handwritten" }) }
    let!(:adapted) { create(:software, name: "adapted", tags: { origin: "adaptation", content: "ai_assisted" }) }
    let!(:untagged) { create(:software, name: "untagged") }

    def names(filter) = described_class.with_tags(filter).pluck(:name).sort

    it "matches any value of one tag and every tag named" do
      expect(names("origin" => "original")).to eq(%w[original])
      expect(names("origin" => "original,adaptation")).to eq(%w[adapted original])
      expect(names("origin" => "adaptation", "content" => "handwritten")).to eq([])
    end

    it "matches the softwares without a value with none" do
      expect(names("origin" => "none")).to eq(%w[untagged])
      expect(names("origin" => "none,original")).to eq(%w[original untagged])
    end

    it "is a no-op for an empty filter and ignores undeclared tags" do
      expect(names({})).to eq(%w[adapted original untagged])
      expect(names("mood" => "dark")).to eq(%w[adapted original untagged])
    end
  end
end
