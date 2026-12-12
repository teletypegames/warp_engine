require "rails_helper"

RSpec.describe "WarpEngine::Feeds.dispatch" do
  include ActiveJob::TestHelper

  let(:software) { create(:software, status: "released") }
  let(:release) { create(:release, software: software, version: "1.2.0") }
  let(:sync_service) { instance_double(WarpEngine::Feeds::Sync::SyncService, dispatch: [], dispatch_images: [], dispatch_removal: []) }
  let(:fork_service) { instance_double(WarpEngine::Feeds::Forks::ForkService, announce_later: false) }

  before do
    allow(WarpEngine.config).to receive_messages(feeds: [], feed_types: {}, singleton_feeds: {})
    allow(WarpEngine::Feeds::Sync::SyncService).to receive(:new).and_return(sync_service)
    allow(WarpEngine::Feeds::Forks::ForkService).to receive(:new).and_return(fork_service)
    allow(WarpEngine.config.sync.outbound).to receive(:enabled?).and_return(true)
    allow(WarpEngine::Feeds::ActivityPub).to receive(:enabled?).and_return(true)
    allow(WarpEngine::Feeds::ActivityPub.config).to receive(:channels).and_return(%w[stable beta])
  end

  def publish(source: :ci, target: release)
    WarpEngine::Catalog::Event.from_notification("warp_engine.publish", { release: target, software: target.software,
                                                                        platform: target.software.platform, source: source })
  end

  it "builds an event from each notification and nothing from an unrelated record" do
    expect(publish).to have_attributes(kind: :publish, release: release, software: software, origin: :ci)
    expect(publish(source: :sync).origin).to eq(:sync)
    expect(WarpEngine::Catalog::Event.from_notification("warp_engine.remove", { record: release }).kind).to eq(:remove_release)
    expect(WarpEngine::Catalog::Event.from_notification("warp_engine.remove", { record: software }).kind).to eq(:remove_software)
    expect(WarpEngine::Catalog::Event.from_notification("warp_engine.software_images", { software_id: software.id, origin: "sync" }))
      .to have_attributes(kind: :images, origin: :sync)
    expect(WarpEngine::Catalog::Event.from_notification("warp_engine.remove", { record: Object.new })).to be_nil
  end

  it "hands a release published here to sync, forks and ActivityPub" do
    keys = WarpEngine::Feeds.dispatch(publish)

    expect(keys).to eq(%w[sync forks activity_pub])
    expect(sync_service).to have_received(:dispatch).with(release, source: :ci)
    expect(fork_service).to have_received(:announce_later).with(software, release: release, feed_key: "forks")
    expect(WarpEngine::Feeds::ActivityPub::DispatchJob).to have_been_enqueued.with("publish", release.id)
  end

  it "keeps a release that came by sync from sync, but posts and announces it" do
    keys = WarpEngine::Feeds.dispatch(publish(source: :sync))

    expect(keys).to eq(%w[forks activity_pub])
    expect(sync_service).not_to have_received(:dispatch)
  end

  it "follows the origins a feed line sets" do
    allow(WarpEngine.config).to receive(:singleton_feeds).and_return("activity_pub" => { key: "fediverse", options: { origins: %w[ci] } })

    expect(WarpEngine::Feeds.dispatch(publish(source: :sync))).to eq(%w[forks])
  end

  it "decides in the request: a channel ActivityPub leaves out queues nothing" do
    dev = create(:release, software: software, version: "1.3.0-dev.4")
    allow(WarpEngine::Feeds::ActivityPub.config).to receive(:channels).and_return(%w[stable])

    expect(WarpEngine::Feeds.dispatch(publish(target: dev))).to eq(%w[sync forks])
    expect(WarpEngine::Feeds::ActivityPub::DispatchJob).not_to have_been_enqueued
  end

  it "skips a feed that is off" do
    allow(WarpEngine.config.sync.outbound).to receive(:enabled?).and_return(false)
    allow(WarpEngine.config.sync.inbound).to receive(:enabled?).and_return(false)
    allow(WarpEngine::Feeds::ActivityPub).to receive(:enabled?).and_return(false)

    expect(WarpEngine::Feeds.dispatch(publish)).to eq(%w[forks])
  end

  it "logs a failing feed and goes on with the others" do
    allow(sync_service).to receive(:dispatch).and_raise(RuntimeError, "boom")
    allow(Rails.logger).to receive(:error)

    expect(WarpEngine::Feeds.dispatch(publish)).to eq(%w[forks activity_pub])
    expect(Rails.logger).to have_received(:error).with(/sync publish: RuntimeError: boom/)
  end

  it "hands removals and image changes to sync and ActivityPub, not to forks" do
    WarpEngine::Feeds.dispatch(WarpEngine::Catalog::Event.removal(release))
    WarpEngine::Feeds.dispatch(WarpEngine::Catalog::Event.images({ software_id: software.id, origin: "local" }))

    expect(sync_service).to have_received(:dispatch_removal).with(release)
    expect(sync_service).to have_received(:dispatch_images).with(software, origin: "local")
    expect(WarpEngine::Feeds::ActivityPub::DispatchJob).to have_been_enqueued.with("remove_release", release.id)
    expect(WarpEngine::Feeds::ActivityPub::DispatchJob).to have_been_enqueued.with("images", software.id)
    expect(fork_service).not_to have_received(:announce_later)
  end

  it "holds the public rule on public feeds only: a hidden title still goes to the trusted sync" do
    hidden = create(:release, software: create(:software, status: "development"), version: "1.0.0")

    expect(WarpEngine::Feeds.dispatch(publish(target: hidden))).to eq(%w[sync])
    expect(WarpEngine::Feeds::Forks.new.rejection(publish(target: hidden))).to eq("the audience rule keeps it out (status:development is denied)")
  end

  it "refuses a sync feed that would pass on what came by sync" do
    feed = WarpEngine::Feeds::Sync.new("sync", origins: %w[ci sync])

    expect { feed.validate! }.to raise_error(WarpEngine::ConfigurationError, /origin "sync" is not allowed/)
  end

  it "reaches the feeds from the notification itself" do
    ActiveSupport::Notifications.instrument("warp_engine.publish", release: release, software: software,
                                                                   platform: software.platform, source: :ci)

    expect(sync_service).to have_received(:dispatch).with(release, source: :ci)
  end
end
