require "rails_helper"

RSpec.describe WarpEngine::Ci::CiRepositoryRepository do
  let(:software) { create(:software) }

  it "finds kept repositories and refuses deleted ones" do
    repository = create(:ci_repository)
    deleted = create(:ci_repository)
    deleted.soft_delete!

    expect(described_class.find_kept(repository.id)).to eq(repository)
    expect { described_class.find_kept(deleted.id) }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "lists the active repositories, also by software" do
    active = create(:ci_repository, software: software)
    create(:ci_repository, :inactive, software: create(:software))

    expect(described_class.active).to contain_exactly(active)
    expect(described_class.active_with_software).to contain_exactly(active)
    expect(described_class.active_for_softwares([ software.id ])).to eq([ active ])
    expect(described_class.find_active_for(software)).to eq(active)
    expect(described_class.find_active_by_full_name(software: software, owner: active.repo_owner, name: active.repo_name)).to eq(active)
    expect(described_class.find_active_by_full_name(software: software, owner: "other", name: active.repo_name)).to be_nil
  end

  it "finds or builds a repository by the CI's repository id" do
    repository = create(:ci_repository, woodpecker_repo_id: 4242)

    expect(described_class.find_or_initialize_by_remote_repo_id(4242)).to eq(repository)
    expect(described_class.find_or_initialize_by_remote_repo_id(4243)).to be_new_record
    expect(described_class.find_kept_by_remote_repo_id!(4242)).to eq(repository)
    expect { described_class.find_kept_by_remote_repo_id!(4243) }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "finds the orphans and filters the listing" do
    kept = create(:ci_repository, woodpecker_repo_id: 1, platform: "tic80")
    gone = create(:ci_repository, :inactive, woodpecker_repo_id: 2, platform: "tic80")

    expect(described_class.orphans([ 1 ])).to contain_exactly(gone)
    expect(described_class.listing).to contain_exactly(kept, gone)
    expect(described_class.listing(active: false)).to contain_exactly(gone)
    expect(described_class.listing(platform: "unknown")).to be_empty
  end
end
