require "rails_helper"

RSpec.describe WarpEngine::Feeds::ActivityPub::BlockedDomainRepository do
  it "lists the blocked domains and their names" do
    record = described_class.create!(domain: "Spam.Example")

    expect(described_class.listing).to contain_exactly(record)
    expect(described_class.domains).to eq([ "spam.example" ])
  end
end
