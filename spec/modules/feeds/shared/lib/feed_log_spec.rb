require "rails_helper"

RSpec.describe WarpEngine::Feeds::FeedLog do
  let(:lines) { [] }

  before { allow(Rails.logger).to receive(:info) { |message| lines << message } }

  def entry(line, type) = JSON.parse(line.delete_prefix(described_class.mark(type)))

  it "writes one JSON line after the type's mark, without nil fields" do
    described_class.write("sync", "delivery", feed: "sync", status: "failed", message: nil)

    expect(lines.first).to start_with("[warp_engine.sync] {")
    expect(entry(lines.first, "sync")).to include("event" => "delivery", "feed" => "sync", "status" => "failed")
    expect(entry(lines.first, "sync")).not_to have_key("message")
  end

  it "writes the delivery line of a delivery-log line" do
    line = WarpEngine::Feeds::FeedDeliveryRepository.create!(feed_key: "forks", direction: "outbound", recipient: "games.example",
                                                             status: "failed", http_status: 503, event: "publish", subject: "pong 1.0")
    described_class.delivery("forks", line, attempts: 2)

    expect(entry(lines.first, "forks")).to include("event" => "delivery", "feed" => "forks", "delivery_id" => line.id, "recipient" => "games.example",
                                                   "status" => "failed", "http_status" => 503, "subject" => "pong 1.0", "attempts" => 2)
  end

  it "names a singleton feed by the key of its feed line, else by its type" do
    allow(WarpEngine.config).to receive(:singleton_feeds).and_return("activity_pub" => { key: "fediverse", options: {} })

    expect(described_class.singleton_key("activity_pub")).to eq("fediverse")
    expect(described_class.singleton_key("sync")).to eq("sync")
  end
end
