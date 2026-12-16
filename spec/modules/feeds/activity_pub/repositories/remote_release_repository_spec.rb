require "rails_helper"
require_relative "../../../../support/activity_pub_helpers"

RSpec.describe WarpEngine::Feeds::ActivityPub::RemoteReleaseRepository do
  include ActivityPubHelpers

  before { configure_activity_pub }

  let(:instance) { ap_actor }
  let(:follow) do
    WarpEngine::Feeds::ActivityPub::RemoteFollowRepository.find_or_initialize_for(instance, "https://other.example/ap/actors/1")
                                                          .tap { |record| record.update!(inbox: "https://other.example/ap/inbox", state: "accepted") }
  end
  let!(:shown) { release("https://other.example/ap/notes/1", "maze", published_at: 1.day.ago) }
  let!(:hidden) { release("https://other.example/ap/notes/2", "gone", hidden: true) }

  def release(uri, name, **attributes)
    described_class.find_or_initialize_for(instance, uri).tap do |record|
      record.update!(actor_uri: "https://other.example/ap/actors/9", software_name: name, version: "1.0.0", published_at: Time.current, **attributes)
    end
  end

  it "finds by post address and keeps its data" do
    expect(described_class.kept_by_object_uri(shown.object_uri)).to contain_exactly(shown)
    expect(described_class.find_or_initialize_for(instance, shown.object_uri)).to eq(shown)
    expect(described_class.find_or_initialize_for(instance, "https://other.example/ap/notes/3")).to be_new_record
    expect(shown.reload).to have_attributes(kind: "feed", software_name: "maze", version: "1.0.0", hidden: false, remote_follow: follow)
  end

  it "lists the listed releases of the given follows newest first, at most limit" do
    newer = release("https://other.example/ap/notes/3", "newer")

    expect(described_class.listed([ follow ], limit: 10)).to eq([ newer, shown ])
    expect(described_class.listed([ follow ], limit: 1)).to eq([ newer ])
    expect(described_class.listed([], limit: 10)).to eq([])
  end

  it "finds a kept release and lists with filters" do
    expect(described_class.find_kept!(hidden.id)).to eq(hidden)
    expect(described_class.listing("hidden" => false, "follow_id" => follow.id)).to contain_exactly(shown)
    expect(described_class.listing(software: "gone")).to contain_exactly(hidden)
    shown.soft_delete!
    expect { described_class.find_kept!(shown.id) }.to raise_error(ActiveRecord::RecordNotFound)
  end
end
