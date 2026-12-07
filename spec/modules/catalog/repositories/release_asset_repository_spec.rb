require "rails_helper"

RSpec.describe WarpEngine::Catalog::ReleaseAssetRepository do
  let(:root) { WarpEngine.config.file_container_path }
  let(:software) { create(:software, name: "rabbit") }
  let(:release) { create(:release, software: software, version: "1.0.0") }
  let!(:asset) { WarpEngine::Catalog::ReleaseAsset.create!(release: release, kind: "package", path: File.join(root, "rabbit/1.0.0/rabbit.tic")) }

  it "finds an asset by id and by a path relative to the file container" do
    expect(described_class.find_kept(asset.id)).to eq(asset)
    expect(described_class.for_relative_path("rabbit/1.0.0/rabbit.tic")).to eq(asset)
    expect(described_class.for_relative_path("rabbit.tic")).to eq(asset)
    expect(described_class.for_relative_path("other.tic")).to be_nil
    expect(described_class.ending_in("rabbit.tic")).to eq(asset)
    expect(described_class.under(File.join(root, "rabbit/"))).to eq([ asset ])
  end

  it "builds a missing kind and reads the kept assets of a release and a software" do
    expect(described_class.find_or_initialize_kind(release_id: release.id, kind: "package")).to eq(asset)
    expect(described_class.find_or_initialize_kind(release_id: release.id, kind: "html")).to be_new_record
    expect(described_class.kept_of_release_except(release.id, %w[html])).to eq([ asset ])
    expect(described_class.kept_of_release_except(release.id, %w[package])).to be_empty
    expect(described_class.kept_of_software(software)).to eq([ asset ])
    release.soft_delete!
    expect(described_class.kept_of_software(software)).to be_empty
  end

  it "moves the path of an asset" do
    from = File.join(root, "rabbit/1.0.0/rabbit.tic")
    expect(described_class.move_path(from, File.join(root, "moved.tic"))).to eq(1)
    expect(asset.reload.path).to eq(File.join(root, "moved.tic"))
  end
end
