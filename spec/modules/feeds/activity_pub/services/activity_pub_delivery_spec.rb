require "rails_helper"
require_relative "../../../../support/activity_pub_helpers"

RSpec.describe "ActivityPub deliveries through hailing_frequencies" do
  include ActivityPubHelpers
  include ActiveJob::TestHelper

  let(:service) { WarpEngine::Feeds::ActivityPub::CatalogService.new }
  let(:actor) { service.instance_actor }

  before { configure_activity_pub }

  it "queues a delivery of the gem, sent signed with the actor's own address" do
    stub = stub_request(:post, "https://social.example/inbox")
           .with { |request| request.headers["Signature"].include?(%(keyId="#{actor.uri}#main-key")) }
           .to_return(status: 202)

    expect(service.deliver(actor, { "id" => "#{actor.uri}#x", "type" => "Create" }, [ "https://social.example/inbox", "https://social.example/inbox" ])).to eq(1)
    delivery = WarpEngine::Feeds::ActivityPub::DeliveryRepository.new.scope.sole
    perform_enqueued_jobs

    expect(actor.uri).to start_with("https://games.example/ap/actors/")
    expect(stub).to have_been_requested
    line = WarpEngine::Feeds::ActivityPub.new.delivery_log.find(delivery.id)
    expect(line).to have_attributes(status: "succeeded", code: 202, subject: "Create #{actor.uri}#x")
  end

  it "leaves out the blocked domains and sends a delivery again" do
    WarpEngine::Feeds::ActivityPub::BlockedDomainRepository.block!(domain: "spam.example")
    expect(service.deliver(actor, { "type" => "Create" }, [ "https://spam.example/inbox" ])).to eq(0)

    stub_request(:post, "https://social.example/inbox").to_return(status: 410)
    service.deliver(actor, { "type" => "Create" }, [ "https://social.example/inbox" ])
    perform_enqueued_jobs
    delivery = WarpEngine::Feeds::ActivityPub::DeliveryRepository.new.scope.sole
    expect(WarpEngine::Feeds::ActivityPub::DeliveryStatus.of(delivery.reload.status)).to eq("skipped")

    service.retry_delivery(delivery)
    expect(delivery.reload.status).to eq("pending")
  end
end
