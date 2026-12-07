require "rails_helper"

RSpec.describe WarpEngine::Catalog::SoftwareLinkRepository do
  let(:software) { create(:software) }

  it "finds a kept link and builds a missing label" do
    link = software.links.create!(label: "Site", url: "https://example.org")

    expect(described_class.find_kept(link.id)).to eq(link)
    expect(described_class.find_or_initialize_label(software_id: software.id, label: "Site")).to eq(link)
    expect(described_class.find_or_initialize_label(software_id: software.id, label: "Wiki")).to be_new_record
    link.soft_delete!
    expect { described_class.find_kept(link.id) }.to raise_error(ActiveRecord::RecordNotFound)
  end
end
