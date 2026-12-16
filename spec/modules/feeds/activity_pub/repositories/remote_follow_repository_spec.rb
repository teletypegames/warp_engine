require "rails_helper"
require_relative "../../../../support/activity_pub_helpers"

RSpec.describe WarpEngine::Feeds::ActivityPub::RemoteFollowRepository do
  include ActivityPubHelpers

  before { configure_activity_pub }

  let(:uri) { "https://other.example/ap/actors/1" }
  let(:instance) { ap_actor }
  let!(:follow) { follow_of(uri, "accepted") }

  def follow_of(address, state)
    described_class.find_or_initialize_for(instance, address).tap { |record| record.update!(inbox: "#{address}/inbox", state: state) }
  end

  it "finds a follow by actor and by id, and tells its engine" do
    expect(described_class.find_by_actor(uri)).to eq(follow)
    expect(described_class.find_kept!(follow.id)).to eq(follow)
    expect(follow).to have_attributes(engine_url: "https://other.example", actor_uri: uri, status: "accepted")
    expect(follow.follow_uri).to start_with("#{instance.uri}#follow-")
    follow.destroy!

    expect(described_class.find_by_actor(uri)).to be_nil
    expect { described_class.find_kept!(follow.id) }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "reads the accepted follows of the catalog's actor only" do
    pending = follow_of("https://third.example/a", "pending")
    news = HailingFrequencies::Actor.create!(domain: "games.example", handle: "news")
    news.followings.create!(uri: "https://fourth.example/a", inbox: "https://fourth.example/a/inbox", state: "accepted")

    expect(described_class.find_accepted(follow.id)).to eq(follow)
    expect(described_class.find_accepted(pending.id)).to be_nil
    expect(described_class.accepted).to contain_exactly(follow)
    expect(described_class.listing("status" => "pending")).to contain_exactly(pending)
    expect(described_class.listing).to contain_exactly(follow, pending)
  end
end
