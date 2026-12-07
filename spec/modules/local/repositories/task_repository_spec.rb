require "rails_helper"

RSpec.describe WarpEngine::Local::TaskRepository do
  it "finds a task only while it is queued" do
    task = described_class.create!(kind: "enable", target: "gitea", state: "queued")
    expect(described_class.find_queued(task.id)).to eq(task)

    task.update!(state: "running")
    expect(described_class.find_queued(task.id)).to be_nil
    expect(described_class.find_queued(0)).to be_nil
  end
end
