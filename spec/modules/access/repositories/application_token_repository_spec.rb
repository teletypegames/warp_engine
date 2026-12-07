require "rails_helper"

RSpec.describe WarpEngine::Access::ApplicationTokenRepository do
  before do
    allow(WarpEngine.config).to receive(:application_token_owner_class).and_return("TestOwner")
  end

  describe ".authenticate" do
    it "returns the token for a valid plain token and scope" do
      token = create(:application_token)

      expect(described_class.authenticate(token.plain_token, required_scope: "update")).to eq(token)
    end

    it "returns nil for a blank or unknown token" do
      create(:application_token)

      expect(described_class.authenticate(nil)).to be_nil
      expect(described_class.authenticate("")).to be_nil
      expect(described_class.authenticate("nem-letezo")).to be_nil
    end

    it "returns nil when the required scope is missing" do
      token = create(:application_token, scopes: [ "deploy" ])

      expect(described_class.authenticate(token.plain_token, required_scope: "update")).to be_nil
    end

    it "returns nil for an expired token" do
      token = create(:application_token, :expired)

      expect(described_class.authenticate(token.plain_token, required_scope: "update")).to be_nil
    end

    it "returns nil for a revoked token" do
      token = create(:application_token)
      token.revoke!

      expect(described_class.authenticate(token.plain_token, required_scope: "update")).to be_nil
    end
  end

  describe ".find_active" do
    it "finds an active token and refuses an expired one" do
      token = create(:application_token)
      expired = create(:application_token, :expired)

      expect(described_class.find_active(token.id)).to eq(token)
      expect { described_class.find_active(expired.id) }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  describe ".listing" do
    it "filters the kept tokens by state and kind" do
      publishing = create(:application_token)
      client = create(:application_token, scopes: [ "catalog" ], expires_at: 1.hour.ago)
      create(:application_token).revoke!

      expect(described_class.listing).to contain_exactly(publishing, client)
      expect(described_class.listing(state: "expired")).to contain_exactly(client)
      expect(described_class.listing(state: "active")).to contain_exactly(publishing)
      expect(described_class.listing(kind: "clients")).to contain_exactly(client)
      expect(described_class.listing(kind: "publishing")).to contain_exactly(publishing)
    end
  end
end
