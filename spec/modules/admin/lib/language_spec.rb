require "rails_helper"

RSpec.describe WarpEngine::Admin::Language do
  before { WarpEngine.config.locales = %w[en hu] }

  describe ".available" do
    it "is the catalog's languages the admin has texts in, the default first" do
      WarpEngine.config.locales = %w[hu en]

      expect(described_class.available).to eq(%w[hu en])
    end

    it "leaves out a language without texts, and is English when none is left" do
      WarpEngine.config.locales = %w[de hu]
      expect(described_class.available).to eq(%w[hu])

      WarpEngine.config.locales = %w[de]
      expect(described_class.available).to eq(%w[en])
    end
  end

  describe ".pick" do
    it "takes the first language the admin has, a regional code as its language" do
      expect(described_class.pick([ nil, "de-DE", "hu-HU", "en" ])).to eq("hu")
      expect(described_class.pick([ "xx", "" ])).to be_nil
    end
  end

  describe ".accepted" do
    it "orders the header by weight" do
      expect(described_class.accepted("en;q=0.5, hu-HU, hu;q=0.9").map(&:strip)).to eq(%w[hu-HU hu en])
      expect(described_class.accepted(nil)).to eq([])
    end
  end
end
