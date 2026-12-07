require "rails_helper"

RSpec.describe WarpEngine::Feeds::FeedDeliveryRepository do
  it "reads the lines of one feed" do
    line = described_class.create!(feed_key: "forks", direction: "outbound", status: "queued")
    described_class.create!(feed_key: "other", direction: "outbound", status: "queued")
    expect(described_class.for_feed("forks").to_a).to eq([ line ])
    expect(described_class.find_by(id: line.id)).to eq(line)
  end
end
