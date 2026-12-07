require "rails_helper"

RSpec.describe WarpEngine::Catalog::SoftwareCategoryRepository do
  it "registers a new key last, flagged for review, and reads the categories in order" do
    WarpEngine::Catalog::SoftwareCategory.create!(key: "puzzle", label: "Puzzle", position: 7)

    category = described_class.register("arcade")

    expect(category).to have_attributes(key: "arcade", label: "arcade", needs_review: true, position: 8)
    expect(described_class.register("arcade")).to eq(category)
    expect(described_class.register(" ")).to be_nil
    expect(described_class.ordered.map(&:key)).to eq(%w[puzzle arcade])
    expect(described_class.keys).to eq(%w[puzzle arcade])
    expect(described_class.label_of("puzzle")).to eq("Puzzle")
    expect(described_class.label_of("none")).to be_nil
  end
end
