require "rails_helper"
require_relative "../../../support/local_helpers"

RSpec.describe WarpEngine::Local::ProviderStateRepository do
  include LocalHelpers

  it "finds or creates the record of a provider, off with its role" do
    record = described_class.for("gitea")
    expect(record).to be_persisted.and have_attributes(key: "gitea", role: "scm", state: "off")
    expect(described_class.for("gitea")).to eq(record)
    expect { described_class.for("nope") }.to raise_error(ArgumentError, /nope/)
  end

  it "reads the records by key, the ready one of a role and the ones that are on" do
    gitea = ready_provider("gitea")
    woodpecker = described_class.for("woodpecker")
    expect(described_class.by_key).to eq("gitea" => gitea, "woodpecker" => woodpecker)
    expect(described_class.ready_with_role(:scm)).to eq(gitea)
    expect(described_class.ready_with_role(:ci)).to be_nil
    expect(described_class.on_keys).to eq([ "gitea" ])
    expect(described_class.on_key_with_role(:scm)).to eq("gitea")
    expect(described_class.on_key_with_role(:ci)).to be_nil
  end
end
