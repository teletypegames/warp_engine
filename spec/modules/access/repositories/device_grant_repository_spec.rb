require "rails_helper"

RSpec.describe WarpEngine::Access::DeviceGrantRepository do
  describe ".find_pending_by_user_code" do
    it "finds a pending grant by its code as typed, but not an answered one" do
      grant = WarpEngine::Access::DeviceGrant.create!(client_name: "laptop")
      typed = grant.formatted_user_code.downcase

      expect(described_class.find_pending_by_user_code(typed)).to eq(grant)

      grant.update!(denied_at: Time.current)
      expect(described_class.find_pending_by_user_code(typed)).to be_nil
    end
  end

  describe ".find_by_device_code" do
    it "finds the grant of a device code" do
      grant = WarpEngine::Access::DeviceGrant.create!(client_name: "laptop")

      expect(described_class.find_by_device_code(grant.device_code)).to eq(grant)
      expect(described_class.find_by_device_code("unknown")).to be_nil
    end
  end

  describe ".listing" do
    it "filters the grants by state" do
      pending = WarpEngine::Access::DeviceGrant.create!(client_name: "laptop")
      denied = WarpEngine::Access::DeviceGrant.create!(client_name: "tv", denied_at: Time.current)

      expect(described_class.listing).to contain_exactly(pending, denied)
      expect(described_class.listing(state: "pending")).to contain_exactly(pending)
      expect(described_class.listing(state: "denied")).to contain_exactly(denied)
      expect(described_class.listing(state: "approved")).to be_empty
    end
  end

  describe ".sweep_expired!" do
    it "clears the uncollected token of expired grants only" do
      expired = WarpEngine::Access::DeviceGrant.create!(client_name: "old", issued_token: "secret")
      expired.update_columns(expires_at: 1.minute.ago)
      fresh = WarpEngine::Access::DeviceGrant.create!(client_name: "new", issued_token: "secret")

      expect(described_class.sweep_expired!).to eq(1)
      expect(expired.reload.issued_token).to be_nil
      expect(fresh.reload.issued_token).to eq("secret")
    end
  end
end
