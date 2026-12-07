require "rails_helper"

RSpec.describe WarpEngine::Clients::ConfigRepository do
  describe ".for_client" do
    it "returns the stored record of a client, or a new one" do
      config = WarpEngine::Clients::Config.create!(client: "batocera", pinned_version: "4.3.0")

      expect(described_class.for_client(:batocera)).to eq(config)
      expect(described_class.for_client("batocera").pinned_version).to eq("4.3.0")
      expect(WarpEngine::Clients::ConfigRepository.new.for_client("other")).to be_new_record
    end
  end

  describe ".listing" do
    it "lists every record" do
      config = WarpEngine::Clients::Config.create!(client: "batocera")

      expect(described_class.listing).to contain_exactly(config)
    end
  end
end
