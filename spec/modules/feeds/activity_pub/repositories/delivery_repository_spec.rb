require "rails_helper"
require_relative "../../../../support/activity_pub_helpers"

RSpec.describe WarpEngine::Feeds::ActivityPub::DeliveryRepository do
  include ActivityPubHelpers

  before { configure_activity_pub }

  let(:actor) { ap_actor }

  def delivery(**attributes)
    HailingFrequencies::Delivery.create!(actor: actor, activity_type: "Create", inbox: "https://social.example/inbox", body: "{}", **attributes)
  end

  it "deletes the deliveries older than a time" do
    delivery(created_at: 40.days.ago)
    fresh = delivery

    expect(described_class.delete_older_than(30.days.ago)).to eq(1)
    expect(HailingFrequencies::Delivery.all).to contain_exactly(fresh)
  end

  it "lists the deliveries of the engine's actors with filters in the engine's words" do
    failed = delivery(status: "failed", activity_type: "Update")
    queued = delivery
    HailingFrequencies::Delivery.create!(actor: HailingFrequencies::Actor.create!(domain: "games.example", handle: "news"),
                                         inbox: "https://social.example/inbox", body: "{}")

    expect(described_class.listing).to contain_exactly(failed, queued)
    expect(described_class.listing("status" => "failed")).to contain_exactly(failed)
    expect(described_class.listing("status" => "queued")).to contain_exactly(queued)
    expect(described_class.listing(activity_type: "Create", status: "")).to contain_exactly(queued)
  end
end
