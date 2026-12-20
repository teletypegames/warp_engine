require "rails_helper"

RSpec.describe WarpEngine::Catalog::ReleaseSerializer do
  it "rewrites asset paths under a file container given as a Pathname" do
    allow(WarpEngine.config).to receive(:file_container_path).and_return(Pathname.new("/softwares/"))
    release = create(:release, software: create(:software, name: "gate", platform: "c64"), version: "1.0.0")
    release.release_assets.create!(kind: "package", path: "/softwares/gate/1.0.0/gate.prg")

    expect(described_class.file_path_from).to eq("/softwares/")
    expect(described_class.asset_path(release.reload, "package")).to eq("/file/gate/1.0.0/gate.prg")
  end
end
