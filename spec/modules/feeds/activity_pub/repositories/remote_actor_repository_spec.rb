require "rails_helper"

RSpec.describe WarpEngine::Feeds::ActivityPub::RemoteActorRepository do
  let(:uri) { "https://social.example/users/alice" }
  let!(:remote) { described_class.create!(uri: uri, inbox: "#{uri}/inbox", key_id: "#{uri}#main-key") }

  it "finds a remote actor by address or builds a new one" do
    expect(described_class.find_or_initialize_by_uri(uri)).to eq(remote)
    expect(described_class.find_or_initialize_by_uri("https://social.example/users/bob")).to be_new_record
    expect(described_class.find_by(key_id: "#{uri}#main-key")).to eq(remote)
  end

  it "deletes a remote actor by address" do
    expect(described_class.delete_by_uri(uri)).to eq(1)
    expect(described_class.exists?(uri: uri)).to be(false)
  end
end
