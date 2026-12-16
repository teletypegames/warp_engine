require "rails_helper"

RSpec.describe WarpEngine::Feeds::ActivityPub::BlockedDomainRepository do
  it "blocks a domain, lists the blocked domains and their names" do
    record = described_class.block!(domain: "@Spam.Example", reason: "spam")
    HailingFrequencies::Block.create!(scope: "actor", value: "https://x.example/u")

    expect(described_class.listing).to contain_exactly(record)
    expect(described_class.domains).to eq([ "spam.example" ])
    expect(HailingFrequencies.blocked?("https://eu.spam.example/u")).to be(true)
  end

  it "refuses a malformed or repeated domain" do
    described_class.block!(domain: "spam.example")

    expect { described_class.block!(domain: "spam.example") }.to raise_error(ActiveRecord::RecordInvalid)
    expect { described_class.block!(domain: "not a domain") }.to raise_error(ActiveRecord::RecordInvalid)
  end
end
