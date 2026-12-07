require "rails_helper"

RSpec.describe WarpEngine::Feeds::ActivityPub::RemoteReleaseRepository do
  let(:follow) { WarpEngine::Feeds::ActivityPub::RemoteFollow.create!(actor_uri: "https://other.example/ap/actors/1", engine_url: "https://other.example", status: "accepted") }
  let!(:shown) { release("https://other.example/ap/notes/1", "maze", published_at: 1.day.ago) }
  let!(:hidden) { release("https://other.example/ap/notes/2", "gone", hidden: true) }

  def release(uri, name, **attributes)
    described_class.create!(ap_remote_follow: follow, object_uri: uri, software_name: name, version: "1.0.0",
                            published_at: Time.current, **attributes)
  end

  it "finds by post address" do
    expect(described_class.kept_by_object_uri(shown.object_uri)).to contain_exactly(shown)
    expect(described_class.find_or_initialize_by_object_uri(shown.object_uri)).to eq(shown)
    expect(described_class.find_or_initialize_by_object_uri("https://other.example/ap/notes/3")).to be_new_record
  end

  it "lists the listed releases newest first, at most limit" do
    newer = release("https://other.example/ap/notes/3", "newer")

    expect(described_class.listed(limit: 10).to_a).to eq([ newer, shown ])
    expect(described_class.listed(limit: 1).to_a).to eq([ newer ])
  end

  it "finds a kept release and lists with filters" do
    expect(described_class.find_kept!(hidden.id)).to eq(hidden)
    expect(described_class.listing("hidden" => false, "follow_id" => follow.id)).to contain_exactly(shown)
    expect(described_class.listing(software: "gone")).to contain_exactly(hidden)
    shown.soft_delete!
    expect { described_class.find_kept!(shown.id) }.to raise_error(ActiveRecord::RecordNotFound)
  end
end
