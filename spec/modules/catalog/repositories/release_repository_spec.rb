require "rails_helper"

RSpec.describe WarpEngine::Catalog::ReleaseRepository do
  let(:software) { create(:software, name: "rabbit") }
  let!(:release) { create(:release, software: software, version: "1.0.0") }
  let!(:dev) { create(:release, software: software, version: "dev-1.1.0-feature") }

  it "finds the kept releases and the ones of a kept software" do
    expect(described_class.find_kept_by_id(release.id)).to eq(release)
    release.soft_delete!
    expect(described_class.find_kept_by_id(release.id)).to be_nil
    expect(described_class.kept).to eq([ dev ])
    expect(described_class.all).to contain_exactly(release, dev)
    expect(described_class.find_kept_of_kept_software(dev.id)).to eq(dev)
    software.soft_delete!
    expect { described_class.find_kept_of_kept_software(dev.id) }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "reads the releases of a software and builds a missing version" do
    expect(described_class.of_software(software.id)).to contain_exactly(release, dev)
    expect(described_class.of_software_named(%w[rabbit])).to contain_exactly(release, dev)
    expect(described_class.find_or_initialize_version(software_id: software.id, version: "1.0.0")).to eq(release)
    expect(described_class.find_or_initialize_version(software_id: software.id, version: "2.0.0")).to be_new_record
    expect(described_class.dev_builds).to eq([ dev ])
  end

  it "binds releases to a runtime version" do
    runtime = create_runtime_version
    expect(described_class.unbound_to_runtime).to contain_exactly(release, dev)
    expect(described_class.rebind_runtime([ release.id ], runtime.id)).to eq(1)
    expect(described_class.bound_to_runtime).to eq([ release ])
    expect(described_class.unbound_to_runtime).to eq([ dev ])
  end

  def create_runtime_version
    WarpEngine::Platform::RuntimeVersion.create!(name: "tic80", version: "1.1", source: "upload", path: "_runtimes/tic80-1.1")
  end
end
