require "rails_helper"

RSpec.describe WarpEngine::Catalog::PlatformLinkRepository do
  it "reads the kept links, of a platform in position order" do
    second = create(:platform_link, platform: "tic80", position: 2)
    first = create(:platform_link, platform: "tic80", position: 1)
    other = create(:platform_link, platform: "love")
    create(:platform_link, platform: "tic80").soft_delete!

    expect(described_class.for_platform("tic80")).to eq([ first, second ])
    expect(described_class.kept).to contain_exactly(first, second, other)
    expect(described_class.kept(platform: "love")).to eq([ other ])
    expect(described_class.find_kept(first.id)).to eq(first)
  end
end
