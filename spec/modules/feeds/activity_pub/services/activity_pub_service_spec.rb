require "rails_helper"
require_relative "../../../../support/activity_pub_helpers"

RSpec.describe WarpEngine::Feeds::ActivityPub::CatalogService do
  include ActivityPubHelpers
  include ActiveJob::TestHelper

  subject(:service) { described_class.new }

  let(:software) { visible_software }

  before { configure_activity_pub }

  def follow(actor, uri = "https://social.example/users/bob", shared_inbox: "https://social.example/inbox")
    WarpEngine::Feeds::ActivityPub::Follower.create!(ap_actor: actor, actor_uri: uri, inbox: "#{uri}/inbox", shared_inbox: shared_inbox, domain: URI.parse(uri).host)
  end

  describe "#publish" do
    it "gives the software an actor, writes the post and sends Create to its followers and the boost to the catalog's" do
      actor = service.actor_for(software)
      follow(actor)
      follow(service.instance_actor, "https://other.example/users/carol", shared_inbox: nil)
      release = create(:release, software: software, version: "1.0.0", notes: "First maze.")

      note = service.publish(release)

      expect(note).to have_attributes(ap_actor_id: actor.id, release_id: release.id, delivered: true)
      deliveries = WarpEngine::Feeds::ActivityPub::Delivery.order(:id).to_a
      expect(deliveries.map { |d| [ d.activity_type, d.inbox ] }).to eq([ %w[Create https://social.example/inbox], [ "Announce", "https://other.example/users/carol/inbox" ] ])
      create_payload = JSON.parse(deliveries.first.payload)
      expect(create_payload.dig("object", "content")).to include("Ariadne 1.0.0 is out for", "First maze.")
      expect(create_payload.dig("object", "we:version")).to eq("1.0.0")
      expect(enqueued_jobs.count { |job| job["job_class"] == "WarpEngine::Feeds::ActivityPub::DeliveryJob" }).to eq(2)
    end

    it "sends an Update when the same version is published again" do
      release = create(:release, software: software, version: "1.0.0")
      follow(service.actor_for(software))
      service.publish(release)

      expect { service.publish(release) }.not_to(change { WarpEngine::Feeds::ActivityPub::Note.count })
      expect(WarpEngine::Feeds::ActivityPub::Delivery.order(:id).last.activity_type).to eq("Update")
    end

    it "posts nothing for a dev build, a hidden status or while off" do
      expect(service.publish(create(:release, software: software, version: "dev-abc123"))).to be_nil
      hidden = create(:software, status: "development")
      expect(service.publish(create(:release, software: hidden, version: "1.0.0"))).to be_nil
      configure_activity_pub(enabled: false)
      expect(service.publish(create(:release, software: software, version: "2.0.0"))).to be_nil
      expect(WarpEngine::Feeds::ActivityPub::Note.count).to eq(0)
    end

    it "posts a beta with the pre-release line" do
      note = service.publish(create(:release, software: software, version: "2.0.0-beta.1"))

      expect(WarpEngine::Feeds::ActivityPub::Documents.note(note)[:content]).to include(WarpEngine::Feeds::ActivityPub::Content::BETA_LINE)
    end

    it "gives no actor to a name that is not a handle or is reserved" do
      expect(service.actor_for(visible_software(name: "two words"))).to be_nil
      expect(service.actor_for(visible_software(name: "catalog"))).to be_nil
    end
  end

  describe "#remove" do
    it "deletes the posts of a removed release" do
      release = create(:release, software: software, version: "1.0.0")
      follow(service.actor_for(software))
      note = service.publish(release)

      service.remove(release)

      expect(note.reload.deleted_at).to be_present
      expect(WarpEngine::Feeds::ActivityPub::Delivery.order(:id).last.activity_type).to eq("Delete")
    end

    it "deletes the actor of a removed software" do
      actor = service.actor_for(software)
      follow(actor)

      service.remove(software)

      expect(actor.reload.deleted_at).to be_present
      expect(JSON.parse(WarpEngine::Feeds::ActivityPub::Delivery.last.payload)["object"]).to eq(WarpEngine::Feeds::ActivityPub.actor_url(actor.id))
    end
  end

  describe "#backfill" do
    it "writes the posts of the catalog without sending them, and lists them on a dry run" do
      create(:release, software: software, version: "1.0.0")
      create(:release, software: software, version: "dev-1")

      dry = service.backfill(dry_run: true)
      expect(dry.actors).to eq([ "ariadne" ])
      expect(dry.notes).to eq([ "ariadne 1.0.0" ])
      expect(WarpEngine::Feeds::ActivityPub::Note.count).to eq(0)

      service.backfill
      expect(WarpEngine::Feeds::ActivityPub::Note.pluck(:delivered)).to eq([ false ])
      expect(WarpEngine::Feeds::ActivityPub::Delivery.count).to eq(0)
      expect(service.backfill.notes).to be_empty
    end
  end

  it "pins the newest post" do
    actor = service.actor_for(software)
    service.publish(create(:release, software: software, version: "1.0.0"))
    newest = service.publish(create(:release, software: software, version: "1.1.0"))

    expect(service.featured(actor)).to eq([ newest ])
  end

  it "blocks a domain and drops its followers" do
    actor = service.actor_for(software)
    follow(actor)

    service.block_domain(domain: "Social.Example", reason: "spam")

    expect(actor.followers.count).to eq(0)
    expect(WarpEngine::Feeds::ActivityPub.blocked?("eu.social.example")).to be(true)
    expect(service.deliver(actor, { type: "Create", id: "x" }, [ WarpEngine::Feeds::ActivityPub::RemoteService::Recipient.new("https://social.example/inbox") ])).to eq(0)
  end
end
