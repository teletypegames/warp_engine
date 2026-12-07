require "rails_helper"

RSpec.describe WarpEngine::Feeds::ActivityPub::RemoteFollowRepository do
  let(:uri) { "https://other.example/ap/actors/1" }
  let!(:follow) { described_class.create!(actor_uri: uri, engine_url: "https://other.example", status: "accepted") }

  it "finds a kept follow by actor and by id" do
    expect(described_class.find_kept_by_actor(uri)).to eq(follow)
    expect(described_class.find_kept!(follow.id)).to eq(follow)
    follow.soft_delete!

    expect(described_class.find_kept_by_actor(uri)).to be_nil
    expect { described_class.find_kept!(follow.id) }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "revives a deleted follow or builds a new one" do
    follow.soft_delete!

    expect(described_class.revive_for_actor(uri)).to have_attributes(id: follow.id, deleted_at: nil)
    expect(described_class.revive_for_actor("https://third.example/a")).to be_new_record
  end

  it "reads the accepted follows" do
    pending = described_class.create!(actor_uri: "https://third.example/a", status: "pending")

    expect(described_class.find_accepted(follow.id)).to eq(follow)
    expect(described_class.find_accepted(pending.id)).to be_nil
    expect(described_class.accepted).to contain_exactly(follow)
    expect(described_class.listing("status" => "pending")).to contain_exactly(pending)
    expect(described_class.listing).to contain_exactly(follow, pending)
  end
end
