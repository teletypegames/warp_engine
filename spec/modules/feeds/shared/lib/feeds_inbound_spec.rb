require "rails_helper"

RSpec.describe WarpEngine::Feeds::Inbound do
  include ActiveJob::TestHelper

  it "joins the host's list, the ActivityPub list and the blocked records, subdomains included" do
    allow(WarpEngine.config).to receive(:blocked_domains).and_return(%w[Spam.Example])
    allow(WarpEngine.config.activity_pub).to receive(:blocked_domains).and_return(%w[bad.example])
    WarpEngine::Feeds::ActivityPub::BlockedDomainRepository.block!(domain: "worse.example")

    expect(described_class.blocked_domains).to contain_exactly("spam.example", "bad.example", "worse.example")
    expect(described_class.blocked?("games.spam.example")).to be(true)
    expect(described_class.blocked?("worse.example")).to be(true)
    expect(described_class.blocked?("notspam.example")).to be(false)
    expect(described_class.blocked?(nil)).to be(false)
    expect(WarpEngine::Feeds::ActivityPub.blocked?("bad.example")).to be(true)
  end

  it "drops a fork announcement from a blocked domain like a denied engine" do
    allow(WarpEngine.config).to receive(:blocked_domains).and_return(%w[spam.example])

    expect(WarpEngine::Feeds::Forks::ForkService.new.receive(engine: "https://games.spam.example", name: "child")).to be(false)
    expect(WarpEngine::Feeds::Forks::VerifyJob).not_to have_been_enqueued
    expect(WarpEngine::Feeds::Forks::ForkService.new.receive(engine: "https://games.example", name: "child")).to be(true)
  end

  it "counts requests per sender in a window and stops past the limit" do
    guard = described_class::Guard.new(cache: ActiveSupport::Cache::MemoryStore.new)

    results = Array.new(3) { guard.over_limit?("test", "1.2.3.4", limit: 2, period: 60) }

    expect(results).to eq([ false, false, true ])
    expect(guard.over_limit?("test", "", limit: 2, period: 60)).to be(false)
    expect(guard.over_limit?("test", "1.2.3.4", limit: 0, period: 60)).to be(false)
  end

  it "takes blocked_domains in the configuration DSL" do
    config = WarpEngine::Configuration.new
    WarpEngine::Configuration::DSL.apply(config) { blocked_domains "Spam.Example", %w[bad.example] }

    expect(config.blocked_domains).to eq(%w[spam.example bad.example])
  end
end
