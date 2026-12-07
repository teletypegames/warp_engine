require "rails_helper"

RSpec.describe WarpEngine::Catalog::SoftwareRepository do
  let!(:kept) { create(:software, name: "rabbit", title: "B", platform: "tic80", status: "released", category: "arcade") }
  let!(:gone) { create(:software, name: "ghost", title: "A", platform: "c64", status: "released", category: "arcade").tap(&:soft_delete!) }

  it "finds the kept softwares by id and name" do
    expect(described_class.find_kept(kept.id)).to eq(kept)
    expect { described_class.find_kept(gone.id) }.to raise_error(ActiveRecord::RecordNotFound)
    expect(described_class.find_kept_by_id(gone.id)).to be_nil
    expect(described_class.find_kept_by_name("rabbit")).to eq(kept)
    expect(described_class.find_kept_by_name("ghost")).to be_nil
    expect { described_class.find_kept_by_name!("ghost") }.to raise_error(ActiveRecord::RecordNotFound)
    expect(described_class.find_by(id: gone.id)).to eq(gone)
  end

  it "finds, revives or builds by name and reads ids and names" do
    expect(described_class.find_or_initialize_by_name("ghost")).to eq(gone)
    expect(described_class.find_or_initialize_by_name("new")).to be_new_record
    expect(described_class.revive_by_name("ghost")).to have_attributes(id: gone.id, deleted_at: nil)
    expect(described_class.id_of("ghost")).to eq(gone.id)
    expect(described_class.kept_id_of("ghost")).to be_nil
    expect(described_class.names).to contain_exactly("rabbit", "ghost")
  end

  it "lists and counts the kept softwares" do
    create(:software, name: "apple", title: "C", platform: "tic80", status: "demo")

    expect(described_class.kept).not_to include(gone)
    expect(described_class.none).to be_empty
    expect(described_class.by_name.map(&:name)).to eq(%w[apple rabbit])
    expect(described_class.by_title.map(&:title)).to eq(%w[B C])
    expect(described_class.with_releases.map(&:name)).to contain_exactly("apple", "rabbit")
    expect(described_class.admin_listing(platform: "tic80", statuses: %w[released])).to eq([ kept ])
    expect(described_class.on_platforms(%w[c64])).to be_empty
    expect(described_class.counts_off_platforms(%w[tic80])).to eq({})
    expect(described_class.counts_by_status).to eq("released" => 1, "demo" => 1)
    expect(described_class.count_in_category("arcade")).to eq(2)
    expect(described_class.count_kept_in_category("arcade")).to eq(1)
    expect(described_class.count_with_status("released")).to eq(2)
    expect(described_class.count_kept_with_status("released")).to eq(1)
  end

  it "reads the softwares turning off kinds, the ones of an owner and taken directory names" do
    kept.update_columns(disabled_kinds: [ "web" ], owner_type: "TestOwner", owner_id: 7, directory_name: "rabbit")

    expect(described_class.with_disabled_kinds).to eq([ kept ])
    expect(described_class.kept_ids_owned_by(owner_type: "TestOwner", owner_id: 7)).to eq([ kept.id ])
    expect(described_class.directory_name_taken?(platform: "tic80", directory_name: "rabbit", name: "other")).to be(true)
    expect(described_class.directory_name_taken?(platform: "tic80", directory_name: "rabbit", name: "rabbit")).to be(false)
  end
end
