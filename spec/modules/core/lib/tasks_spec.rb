require "rails_helper"
require "rake"

RSpec.describe WarpEngine::Tasks do
  around do |example|
    saved = ENV.to_h.slice("TTL_DAYS", "NAME", "FROM", "TO", "FILE", "DRY_RUN", "PLATFORMS")
    example.run
  ensure
    %w[TTL_DAYS NAME FROM TO FILE DRY_RUN PLATFORMS].each { |name| ENV.delete(name) }
    saved.each { |name, value| ENV[name] = value }
  end

  it "reads flags, lists, whole numbers and required variables, and stops with a message on a bad one" do
    ENV["DRY_RUN"] = "1"
    ENV["PLATFORMS"] = " c64, ,plus4 "
    ENV["TTL_DAYS"] = "abc"

    expect(described_class).to be_dry_run
    expect(described_class.list("PLATFORMS")).to eq(%w[c64 plus4])
    expect(described_class.list("NAME")).to be_nil
    expect(described_class.integer("NAME", 7)).to eq(7)
    expect { described_class.integer("TTL_DAYS", 7) }.to raise_error(SystemExit).and output(/TTL_DAYS must be a whole number/).to_stderr
    expect { described_class.env!("NAME", "the runtime") }.to raise_error(SystemExit).and output(/Set NAME \(the runtime\)/).to_stderr
  end

  it "writes a private file, an existing one made private before the write" do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "token")
      File.write(path, "old")
      File.chmod(0o644, path)

      described_class.write_private(path, "secret")

      expect(File.read(path)).to eq("secret")
      expect(File.stat(path).mode & 0o777).to eq(0o600)
    end
  end
end

RSpec.describe "warp_engine rake tasks" do
  before(:all) do
    Rails.application.load_tasks if Rake::Task.tasks.none? { |task| task.name == "warp_engine:tags:check" }
  end

  around do |example|
    names = %w[TTL_DAYS NAME FROM TO FILE DRY_RUN]
    saved = ENV.to_h.slice(*names)
    example.run
  ensure
    names.each { |name| ENV.delete(name) }
    saved.each { |name, value| ENV[name] = value }
  end

  def invoke(name, *args)
    task = Rake::Task[name]
    task.reenable
    expect { task.invoke(*args) }
  end

  it "refuses a TTL_DAYS that is not a positive whole number instead of pruning every build" do
    ENV["TTL_DAYS"] = "abc"
    invoke("warp_engine:releases:prune_dev").to raise_error(SystemExit).and output(/TTL_DAYS must be a whole number/).to_stderr
    ENV["TTL_DAYS"] = "0"
    invoke("warp_engine:releases:prune_dev").to raise_error(SystemExit).and output(/TTL_DAYS must be at least 1/).to_stderr
  end

  it "names what is missing: a software, a runtime variable, a sync peer" do
    ENV["NAME"] = "nope"
    invoke("warp_engine:releases:purge_disabled").to raise_error(SystemExit).and output(/No software "nope"/).to_stderr
    ENV.delete("NAME")
    invoke("warp_engine:runtimes:rebind").to raise_error(SystemExit).and output(/Set NAME/).to_stderr
    invoke("warp_engine:sync:check", "ghost").to raise_error(SystemExit).and output(/No sync peer "ghost"/).to_stderr
  end

  it "writes a sync peer's inbound token into a private file" do
    peer = WarpEngine::Feeds::Sync::Peer.create!(label: "Them", outbound_enabled: false, inbound_enabled: true)
    peer.issue_inbound_token!
    old_prefix = peer.reload.inbound_token.token_prefix
    Dir.mktmpdir do |dir|
      ENV["FILE"] = File.join(dir, "token")
      invoke("warp_engine:sync:inbound_token", "Them").to output(/Them: inbound token .+ written to/).to_stdout

      expect(File.stat(ENV["FILE"]).mode & 0o777).to eq(0o600)
      expect(File.read(ENV["FILE"])).to start_with(peer.reload.inbound_token.token_prefix)
      expect(peer.inbound_token.token_prefix).not_to eq(old_prefix)
    end
  end

  it "lists the tags and the runtimes, and finds the runtime files intact" do
    create(:software, name: "pong")
    invoke("warp_engine:tags:check").to output(/named tags: .*\n.*missing  pong/m).to_stdout
    invoke("warp_engine:runtimes:list").to output(/emulatorjs/).to_stdout
    invoke("warp_engine:runtimes:verify").to output(/Every runtime file is intact/).to_stdout
  end

  it "stops the ActivityPub tasks while it is off" do
    invoke("warp_engine:activity_pub:backfill").to raise_error(SystemExit).and output(/ActivityPub is off/).to_stderr
  end
end
