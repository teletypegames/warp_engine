require "rails_helper"

RSpec.describe WarpEngine::Feeds::Forks::SoftwareForkRepository do
  let(:software) { create(:software) }

  def fork_of(name, **attributes)
    described_class.create!(software: software, engine_url: "https://other.example", name: name, status: "visible", **attributes)
  end

  it "reads the kept forks and counts the pending ones" do
    kept = fork_of("kept")
    pending = fork_of("waiting", status: "pending")
    gone = fork_of("gone", status: "pending").tap(&:soft_delete!)
    expect(described_class.kept).to contain_exactly(kept, pending)
    expect(described_class.any_kept?).to be(true)
    expect(described_class.pending_count).to eq(1)
    expect(described_class.find_kept(kept.id)).to eq(kept)
    expect { described_class.find_kept(gone.id) }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "finds a kept fork, revives a deleted one, or builds a new one" do
    kept = fork_of("kept")
    deleted = fork_of("deleted").tap(&:soft_delete!)
    keys = ->(name) { { software_id: software.id, engine_url: "https://other.example", name: name } }

    expect(described_class.find_or_revive(keys.call("kept"))).to eq(kept)
    expect(described_class.find_or_revive(keys.call("deleted"))).to have_attributes(id: deleted.id, deleted_at: nil)
    expect(described_class.find_or_revive(keys.call("new"))).to be_new_record
  end

  it "reads the forks due for a recheck" do
    never = fork_of("never")
    stale = fork_of("stale", checked_at: 10.days.ago)
    fork_of("fresh", checked_at: 1.day.ago)
    fork_of("hidden", status: "hidden")
    fork_of("deleted").soft_delete!
    expect(described_class.due_since(5.days.ago)).to contain_exactly(never, stale)
  end
end
