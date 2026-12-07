require "rails_helper"

RSpec.describe WarpEngine::Publish::Recorder do
  let(:recorder) { described_class.new(WarpEngine::Platform.find!("c64").definition) }
  let(:metadata) { { name: "ariadne", title: "Ariadne" } }

  before { WarpEngine::Catalog::SoftwareStatusRepository.seed_defaults! }

  it "brings back a deleted software and a deleted release of the same version" do
    first = recorder.record(metadata, "1.0.0", { "package" => "ariadne-1.0.0.prg" })
    first.software.soft_delete!
    first.soft_delete!

    again = recorder.record(metadata, "1.0.0", { "package" => "ariadne-1.0.0.prg" })

    expect(again.id).to eq(first.id)
    expect(again.reload).not_to be_discarded
    expect(again.software).not_to be_discarded
    expect(WarpEngine::Catalog::Software.kept.find_by(name: "ariadne").releases).to eq([ again ])
  end

  it "keeps the notes on the release, cut to the limit, and off the software" do
    release = recorder.record(metadata.merge(notes: "x" * 2100), "1.0.0", { "package" => "ariadne-1.0.0.prg" })

    expect(release.notes.length).to eq(WarpEngine::Catalog::Release::NOTES_LENGTH)
    expect(release.software).not_to respond_to(:notes)
  end
end
