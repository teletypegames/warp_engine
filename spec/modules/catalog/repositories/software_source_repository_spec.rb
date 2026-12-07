require "rails_helper"

RSpec.describe WarpEngine::Catalog::SoftwareSourceRepository do
  let(:software) { create(:software) }

  it "gives the kept source, else the deleted one brought back, else a new one" do
    expect(described_class.for_software(software)).to be_new_record
    old = described_class.create!(software: software, url: "https://git.example/a.git")
    expect(described_class.for_software(software)).to eq(old)
    expect(described_class.kept_for?(software)).to be(true)
    expect(described_class.find_kept_by_id(old.id)).to eq(old)
    old.soft_delete!
    expect(described_class.kept_for?(software)).to be(false)
    expect(described_class.kept).to be_empty
    expect(described_class.for_software(software)).to have_attributes(id: old.id, deleted_at: nil)
  end

  it "reads the sources due for a verification" do
    fresh = described_class.create!(software: software, url: "https://git.example/a.git")
    fresh.update_columns(verified_at: 1.day.ago)
    stale = described_class.create!(software: create(:software), url: "https://git.example/b.git")
    stale.update_columns(verified_at: 60.days.ago)
    never = described_class.create!(software: create(:software), url: "https://git.example/c.git")

    expect(described_class.due_for_verification(30.days)).to contain_exactly(stale, never)
  end
end
