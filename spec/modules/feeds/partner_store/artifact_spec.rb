require "rails_helper"
require "zip"

RSpec.describe WarpEngine::Feeds::PartnerStore::Artifact do
  let(:feed) do
    WarpEngine::Feeds::PartnerStore.new(:partner, base_url: "https://partner.example", api_key: "k", ready_platforms: { tic80: :runtime_bundle })
  end
  let(:software) { create(:software, name: "impostor", title: "Impostor", platform: "tic80") }
  let(:release) { create(:release, software: software, version: "1.0") }
  let(:runtime) { Dir.mktmpdir }
  let(:cart) { File.join(Dir.mktmpdir, "impostor-1.0.tic").tap { |path| File.binwrite(path, "TIC") } }

  before do
    File.write(File.join(runtime, "tic80.js"), "export default () => {}")
    page = instance_double(WarpEngine::Platform::PlayService::Page, software: software, release: release, template: File.read(WarpEngine::Engine.root.join("app/modules/platform/lib/runtime/templates/tic80.html")),
                                                                     payload: double(path: cart), runtime_version: double(path: "_runtimes/tic80"),
                                                                     isolated?: false, params: {})
    allow(WarpEngine::Platform::PlayService).to receive(:new).and_return(instance_double(WarpEngine::Platform::PlayService, page: page))
    allow(WarpEngine::Storage.local_adapter).to receive(:absolute_path).with("_runtimes/tic80").and_return(Pathname(runtime))
  end

  it "bundles a runtime page whose paths a browser resolves under any folder" do
    entries = {}
    described_class.new(feed, release).open do |zip|
      Zip::File.open(zip) { |file| file.each { |entry| entries[entry.name] = entry.get_input_stream.read } }
    end

    expect(entries.keys).to contain_exactly("index.html", "runtime/tic80.js", "game/impostor-1.0.tic")
    expect(entries["index.html"]).to include('const runtimeUrl = "./runtime/"', 'receivePayload("./game/impostor-1.0.tic"')
  end
end
