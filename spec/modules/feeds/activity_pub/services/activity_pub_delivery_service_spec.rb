require "rails_helper"
require_relative "../../../../support/activity_pub_helpers"

RSpec.describe WarpEngine::Feeds::ActivityPub::DeliveryService do
  include ActivityPubHelpers

  subject(:service) { described_class.new }

  let(:actor) { WarpEngine::Feeds::ActivityPub::CatalogService.new.instance_actor }
  let(:delivery) { WarpEngine::Feeds::ActivityPub::Delivery.create!(ap_actor: actor, activity_type: "Create", inbox: "https://social.example/inbox", payload: '{"type":"Create"}') }

  before { configure_activity_pub }

  it "posts the payload signed and records the answer" do
    stub = stub_request(:post, "https://social.example/inbox")
           .with { |request| request.headers["Signature"].include?(%(keyId="#{WarpEngine::Feeds::ActivityPub.actor_url(actor.id)}#main-key")) }
           .to_return(status: 202)

    service.deliver(delivery)

    expect(stub).to have_been_requested
    expect(delivery.reload).to have_attributes(status: "succeeded", http_status: 202, attempts: 1)
  end

  it "asks for a retry on a server error and gives up on a refusal" do
    stub_request(:post, "https://social.example/inbox").to_return(status: 503).then.to_return(status: 403)

    expect { service.deliver(delivery) }.to raise_error(described_class::Retry)
    expect(delivery.reload).to have_attributes(status: "failed", http_status: 503)
    service.deliver(delivery)
    expect(delivery.reload).to have_attributes(status: "failed", http_status: 403, attempts: 2)
  end
end
