require "rails_helper"

RSpec.describe WarpEngine::Feeds::ActivityPub::DeliveryRepository do
  def delivery(**attributes)
    described_class.create!(activity_type: "Create", inbox: "https://social.example/inbox", payload: "{}", **attributes)
  end

  it "deletes the deliveries older than a time" do
    delivery(created_at: 40.days.ago)
    fresh = delivery

    expect(described_class.delete_older_than(30.days.ago)).to eq(1)
    expect(WarpEngine::Feeds::ActivityPub::Delivery.all).to contain_exactly(fresh)
  end

  it "lists the deliveries with filters" do
    failed = delivery(status: "failed", activity_type: "Update")
    queued = delivery

    expect(described_class.listing).to contain_exactly(failed, queued)
    expect(described_class.listing("status" => "failed")).to contain_exactly(failed)
    expect(described_class.listing(activity_type: "Create", status: "")).to contain_exactly(queued)
  end
end
