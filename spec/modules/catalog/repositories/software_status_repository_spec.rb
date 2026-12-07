require "rails_helper"

RSpec.describe WarpEngine::Catalog::SoftwareStatusRepository do
  it "seeds the defaults into an empty table and reads the keys in order" do
    WarpEngine::Catalog::SoftwareStatus.delete_all

    expect(described_class.keys).to eq(%w[released demo development archived])
    expect(described_class.default_visible_keys).to eq(%w[released demo archived])
    expect(described_class.ensured.map(&:label).first).to eq("Released")
  end

  it "seeds nothing when the table has rows" do
    WarpEngine::Catalog::SoftwareStatus.delete_all
    WarpEngine::Catalog::SoftwareStatus.create!(key: "only", label: "Only", position: 1)

    described_class.seed_defaults!

    expect(described_class.keys).to eq(%w[only])
  end
end
