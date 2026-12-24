require "rails_helper"

RSpec.describe WarpEngine::Publish::Recorder do
  let(:recorder) { described_class.new(WarpEngine::Platform.find!("c64").definition) }

  it "records the product key, and keeps it with a warning while the main variant is not in the catalog" do
    allow(Rails.logger).to receive(:warn)

    release = recorder.record({ name: "impostor-c64", title: "Impostor C64", product: "impostor" }, "1.0.0", { "package" => "impostor-c64-1.0.0.prg" })

    expect(release.software.reload.product).to eq("impostor")
    expect(Rails.logger).to have_received(:warn).with(/product impostor is not in the catalog yet/)
  end

  it "takes the product key from the metadata keys" do
    expect(WarpEngine::Publish::MetadataReader::KEYS).to include(:product)
  end
end
