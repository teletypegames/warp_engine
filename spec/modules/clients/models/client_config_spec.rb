require "rails_helper"

RSpec.describe WarpEngine::Clients::Config do
  it "takes one record per store engine" do
    described_class.create!(client: "batocera")

    expect(described_class.new(client: "batocera")).not_to be_valid
    expect(described_class.new(client: "retroarch")).to be_valid
    expect(described_class.new(client: "pegasus")).not_to be_valid
  end

  it "checks the store id, the tag lists and the logos" do
    record = described_class.new(client: "batocera", store_key: "Bad Key", allowed_tags: %w[status:released status:nope],
                                 denied_tags: "nonsense", logo_urls: "https://x.example/logo.png\nhttps://x.example/logo.gif")

    expect(record).not_to be_valid
    expect(record.errors.attribute_names).to include(:store_key, :allowed_tags, :denied_tags, :logo_urls)
  end

  it "keeps lists without blanks, reads the tags from text and the logos one per line" do
    record = described_class.new(client: "batocera", allowed_tags: [ "", "status:released" ], denied_tags: "Content:AI_Generated, status:demo",
                                 logo_urls: "https://x.example/a.png\n\nhttps://x.example/b.svg")

    expect(record.allowed_tags).to eq(%w[status:released])
    expect(record.denied_tags).to eq(%w[content:ai_generated status:demo])
    expect(record.rule.to_h).to eq(allow: %w[status:released], deny: %w[content:ai_generated status:demo])
    expect(record.logo_urls).to eq(%w[https://x.example/a.png https://x.example/b.svg])
    expect(described_class.new(allowed_tags: [ "" ]).rule).to be_nil
  end
end
