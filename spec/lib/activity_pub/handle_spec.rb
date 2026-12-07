require "rails_helper"

RSpec.describe WarpEngine::Feeds::ActivityPub::Handle do
  it "makes a handle of a name when it can" do
    expect(described_class.from_name("Blessing-Of-Ra")).to eq("blessing-of-ra")
    expect(described_class.from_name("two words")).to be_nil
    expect(described_class.from_name("-edge")).to be_nil
  end

  it "reads a WebFinger resource" do
    expect(described_class.parse_resource("acct:Ariadne@Games.Example")).to eq(%w[ariadne games.example])
    expect(described_class.parse_resource("@ariadne@games.example")).to eq(%w[ariadne games.example])
    expect(described_class.parse_resource("ariadne")).to be_nil
  end

  it "reserves the instance handle and the configured ones" do
    WarpEngine.config.activity_pub = WarpEngine::Feeds::ActivityPub::Configuration.new.tap { |c| c.reserved_handles = %w[studio] }

    expect(described_class.reserved?("catalog")).to be(true)
    expect(described_class.reserved?("studio")).to be(true)
    expect(described_class.reserved?("ariadne")).to be(false)
  ensure
    WarpEngine.config.activity_pub = nil
  end
end
