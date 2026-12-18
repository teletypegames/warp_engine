require "rails_helper"

RSpec.describe WarpEngine::Clients::Config do
  it "takes one record per store engine" do
    described_class.create!(client: "batocera")

    expect(described_class.new(client: "batocera")).not_to be_valid
    expect(described_class.new(client: "retroarch")).to be_valid
    expect(described_class.new(client: "pegasus")).not_to be_valid
  end

  it "checks the store id and the logos" do
    record = described_class.new(client: "batocera", store_key: "Bad Key", logo_urls: "https://x.example/logo.png\nhttps://x.example/logo.gif")

    expect(record).not_to be_valid
    expect(record.errors.attribute_names).to include(:store_key, :logo_urls)
  end

  it "reads the logos one per line" do
    record = described_class.new(client: "batocera", logo_urls: "https://x.example/a.png\n\nhttps://x.example/b.svg")

    expect(record.logo_urls).to eq(%w[https://x.example/a.png https://x.example/b.svg])
  end
end
