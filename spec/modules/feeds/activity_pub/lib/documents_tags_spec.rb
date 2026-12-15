require "rails_helper"
require_relative "../../../../support/activity_pub_helpers"
require_relative "../../../../support/tag_helpers"

RSpec.describe WarpEngine::Feeds::ActivityPub::Documents do
  include ActivityPubHelpers
  include TagHelpers

  it "carries the named tags as we:tags and, when asked, the badge labels as hashtags" do
    configure_activity_pub(hashtag_tags: %w[content])
    software = visible_software(tags: { origin: "adaptation", content: "ai_assisted" })
    release = create(:release, software: software, version: "1.0.0")
    note = WarpEngine::Feeds::ActivityPub::CatalogService.new.publish(release)

    document = described_class.note(note)

    expect(document["we:tags"]).to eq("origin" => "adaptation", "content" => "ai_assisted")
    expect(document[:tag].map { |tag| tag[:name] }).to include("#aiassisted")
    expect(document[:tag].map { |tag| tag[:name] }).not_to include("#adaptation")
    expect(described_class.context["@context"]["tags"]).to eq("@id" => "we:tags", "@type" => "@json")
  end

  it "posts a software's own extra hashtags and summary from its ActivityPub metadata" do
    configure_activity_pub
    software = visible_software
    WarpEngine::Feeds::SoftwareMetadataService.new.save(feed: WarpEngine::Feeds["activity_pub"], software: software,
                                                        data: { "hashtags" => "retrogaming #C64", "summary" => "A maze game in a cave." })
    release = create(:release, software: software, version: "1.0.0", notes: "Fixed the jump.")
    note = WarpEngine::Feeds::ActivityPub::CatalogService.new.publish(release)

    document = described_class.note(note)

    expect(document[:tag].map { |tag| tag[:name] }).to include("#retrogaming", "#c64")
    expect(document[:content]).to include("A maze game in a cave.")
    expect(document[:content]).not_to include("Fixed the jump.")
  end
end
