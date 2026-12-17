require "rails_helper"

RSpec.describe WarpEngine::Catalog::TagCheckService do
  before { allow(WarpEngine::Feeds).to receive(:refresh) }

  it "counts the builtin status and category a software has, not only the host's tags" do
    complete = create(:software, name: "complete", status: "released")
    complete.update!(tags: { "category" => "game" })
    create(:software, name: "uncategorized", status: "released")

    missing = described_class.new.check.missing

    expect(missing.fetch("uncategorized")).to include("category")
    expect(missing.fetch("uncategorized")).not_to include("status")
    expect(missing.fetch("complete", [])).not_to include("status", "category")
  end
end
