require "rails_helper"
require_relative "../../../support/tag_helpers"
require "webmock/rspec"

RSpec.describe WarpEngine::Feeds::Indie2go do
  include TagHelpers
  include ActiveJob::TestHelper

  let(:base) { "https://partner.example" }
  let(:settings) do
    { base_url: base, api_key: "i2g_test", allowed_tags: %w[publish_partner:true], ready_platforms: { phaser: :html },
      picture_min_size: [ 320, 180 ], catalog_url: "https://we.example/catalog/%{name}" }
  end
  let(:html_dir) { Dir.mktmpdir }
  let(:software) { create(:software, name: "impostor", title: "Definitely not an Impostor", platform: "phaser", tags: { "publish_partner" => "true" }) }
  let(:release) { create(:release, software: software, version: "1.0") }

  before do
    WarpEngine.config.tag(:publish_partner, label: "Publish to partner", internal: true) { value "true", label: "Yes" }
    WarpEngine::Feeds::Indie2go.declare_storefront(WarpEngine.config)
    configure
    File.write(File.join(html_dir, "index.html"), "<html></html>")
    WarpEngine::Catalog::ReleaseAsset.create!(release: release, kind: "html", path: html_dir)
  end

  after do
    WarpEngine.config.storefronts.clear
    WarpEngine.config.indie2go = nil
    FileUtils.rm_rf(html_dir)
  end

  def configure(line_options = {}, **changes)
    WarpEngine.config.indie2go = WarpEngine::Feeds::Indie2go::Configuration.new.tap do |config|
      settings.merge(changes).each { |name, value| config.public_send(:"#{name}=", value) }
    end
    allow(WarpEngine.config).to receive_messages(feeds: [], singleton_feeds: { "indie2go" => { key: "indie2go", options: line_options } })
  end

  def feed = WarpEngine::Feeds["indie2go"]

  def publish_event = WarpEngine::Catalog::Event.publish(release: release, software: software, platform: "phaser")

  def stub_partner
    stub_request(:post, "#{base}/warp-engine/metadata")
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: { ok: true, id: 1234, slug: "impostor", page_url: "#{base}/game/impostor", status: "published",
                         release: { version: "1.0", state: "created" } }.to_json)
    stub_request(:post, %r{\A#{base}/warp-engine/image}).to_return(status: 200, body: { ok: true }.to_json)
    stub_request(:post, %r{\A#{base}/warp-engine/artifact}).to_return(status: 202, body: { ok: true, state: "in_review" }.to_json)
  end

  def fill_metadata
    WarpEngine::Feeds::SoftwareMetadataService.new.save(feed: feed, software: software,
                                                       data: { "short_hu" => "Nem egy impostor", "genre" => "szimulator", "controls" => %w[keyboard gamepad] })
  end

  it "validates and describes itself as a trusted, pushing, publishing feed" do
    expect(WarpEngine::Feeds.validate!.map(&:key)).to include("indie2go")
    expect(feed.class.capabilities).to eq(%w[pushing publishing])
    expect(feed.class).to be_publishing
    expect(feed.audience).to eq(:trusted)
    expect(feed).to be_enabled
  end

  it "goes to indie2go.com without a base_url and is off without an API key" do
    configure(base_url: nil)
    expect(feed.base_url).to eq("https://indie2go.com")
    configure(api_key: nil)
    expect(feed).not_to be_enabled
  end

  it "refuses a picture_min_size that is not two sizes in pixels" do
    configure(picture_min_size: [ 320 ])
    expect { feed.validate! }.to raise_error(WarpEngine::ConfigurationError, /picture_min_size/)
    configure(picture_min_size: [ 320, 180 ])
    expect(feed.picture_min_size).to eq([ 320, 180 ])
  end

  it "refuses a setting on its feed line, an unknown bundle or publish mode" do
    [ [ { api_key: "x" }, {} ], [ {}, { ready_platforms: { phaser: :zip } } ], [ {}, { publish: :later } ] ].each do |line_options, changes|
      configure(line_options, **changes)
      expect { WarpEngine::Feeds.validate! }.to raise_error(WarpEngine::ConfigurationError)
    end
  end

  it "refuses to run without its storefront, and is off without an API key" do
    WarpEngine.config.storefronts.clear
    expect { feed.validate! }.to raise_error(WarpEngine::ConfigurationError, /storefront indie2go/)
    configure(api_key: nil)
    expect(feed).not_to be_enabled
    expect(feed.validate!).to be_a(described_class)
  end

  it "takes its settings from the feed line's block and declares its storefront" do
    WarpEngine.config.storefronts.clear
    WarpEngine::Configuration::DSL.new(WarpEngine.config).feed(:indie2go, type: :indie2go) do
      api_key "k"
      ready_platforms tic80: :runtime_bundle
      picture_min_size 320, 180
      publish :manual
    end

    expect(WarpEngine.config.indie2go.to_options).to include(api_key: "k", ready_platforms: { tic80: :runtime_bundle }, picture_min_size: [ 320, 180 ], publish: :manual)
    expect(WarpEngine::Catalog::Storefronts.find(:indie2go)).to have_attributes(label: "Indie 2 Go", url: "https://indie2go.com")
  ensure
    WarpEngine.config.singleton_feeds = {}
  end

  it "requires a field when the boolean beside it is true" do
    schema = WarpEngine::Feeds::MetadataSchema.build(:cond) do
      field :genai, type: :boolean
      field :genai_note, type: :text, required_if: :genai
    end

    expect(schema.problems({ "genai" => true })).to eq([ "genai_note is missing" ])
    expect(schema.problems({ "genai" => false })).to be_empty
    expect(schema.problems({ "genai" => true, "genai_note" => "AI drew the sprites" })).to be_empty
  end

  it "brings the partner API's schema" do
    schema = feed.metadata_schema

    expect(schema).to equal(described_class.builtin_metadata_schema)
    expect(schema.mapped_names).to eq(%w[title short_en genai demo])
    expect(schema.field(:genre).values).to eq(described_class::GENRES)
    expect(schema.field(:content).fields.map(&:name)).to eq(described_class::CONTENT_RATINGS.keys.map(&:to_s))
  end

  it "maps what it can and asks for the rest" do
    result = WarpEngine::Feeds::SoftwareMetadataService.new.preview(feed: feed, software: software)

    expect(result.data).to include("title" => "Definitely not an Impostor", "genai" => false, "demo" => false, "platforms" => %w[web])
    expect(result.data["content"]).to include("violence" => "none", "chat" => "none", "ai_runtime" => "no")
    expect(result.problems).to contain_exactly("short_hu is missing", "genre is missing", "controls is missing")
    expect(feed.refusal(publish_event)).to include("genre is missing")
  end

  it "sends a publish in three calls under one transaction and writes the store link" do
    stub_partner
    fill_metadata

    perform_enqueued_jobs { WarpEngine::Feeds.dispatch(publish_event) }

    expect(WebMock).to(have_requested(:post, "#{base}/warp-engine/metadata").with do |request|
      body = JSON.parse(request.body)
      body["external_id"] == "impostor" && body["genre"] == "szimulator" && body["release"]["version"] == "1.0" &&
        body["catalog_url"] == "https://we.example/catalog/impostor" && body["transaction_id"].present? &&
        request.headers["Authorization"] == "Bearer i2g_test"
    end)
    sha256 = nil
    expect(WebMock).to(have_requested(:post, "#{base}/warp-engine/metadata").with { |request| sha256 = JSON.parse(request.body).dig("release", "sha256") })
    expect(sha256).to match(/\A\h{64}\z/)
    expect(WebMock).to have_requested(:post, "#{base}/warp-engine/artifact")
      .with(query: hash_including("external_id" => "impostor", "version" => "1.0"),
            headers: { "Content-Type" => "application/zip", "X-Content-SHA256" => sha256 })
    publication = WarpEngine::Feeds::FeedPublicationRepository.find_for("indie2go", software.id)
    expect(publication).to have_attributes(version: "1.0", remote_id: "1234", remote_url: "#{base}/game/impostor")
    link = software.links.reload.find(&:store?)
    expect(link).to have_attributes(storefront: "indie2go", url: "#{base}/game/impostor", label: "Indie 2 Go")
    expect(WarpEngine::Feeds::FeedDeliveryRepository.for_feed("indie2go").last).to have_attributes(status: "succeeded", http_status: 200)
  end

  it "holds a publish on a manual feed until the admin sends it" do
    stub_partner
    fill_metadata
    configure(publish: :manual)

    perform_enqueued_jobs { WarpEngine::Feeds.dispatch(publish_event) }
    expect(WebMock).not_to have_requested(:post, "#{base}/warp-engine/metadata")
    row = WarpEngine::Feeds::PublishingService.new.status(feed: feed).first
    expect(row).to have_attributes(state: "pending")

    perform_enqueued_jobs { WarpEngine::Feeds::PublishingService.new.release_pending(feed: feed, id: row.pending.id) }
    expect(WebMock).to have_requested(:post, "#{base}/warp-engine/metadata")
    expect(WarpEngine::Feeds::PublishingService.new.status(feed: feed).first).to have_attributes(state: "published")
  end

  it "sends nothing and holds nothing for a title its tags keep out" do
    stub_partner
    fill_metadata
    software.update!(tags: { "publish_partner" => nil })

    perform_enqueued_jobs { WarpEngine::Feeds.dispatch(publish_event) }
    expect(WebMock).not_to have_requested(:post, "#{base}/warp-engine/metadata")

    configure(publish: :manual)
    WarpEngine::Feeds.dispatch(publish_event)
    expect(WarpEngine::Feeds::FeedDeliveryRepository.pending("indie2go")).to be_empty

    row = WarpEngine::Feeds::PublishingService.new.software_status(feed: feed, software: software)
    expect(row).to have_attributes(state: "refused", reason: "impostor is not selected by indie2go: publish_partner:none is not allowed")
    expect(WarpEngine::Feeds::PublishingService.new.publish(feed: feed, names: %w[impostor]).first).to have_attributes(queued: false)
  end

  it "answers the state of one software" do
    fill_metadata
    release

    expect(WarpEngine::Feeds::PublishingService.new.software_status(feed: feed, software: software))
      .to have_attributes(state: "not_published", reason: nil, release: release)
  end

  it "lets the admin switch the publish mode" do
    WarpEngine::Feeds::PublishingService.new.set_mode(feed: feed, mode: "manual")

    expect(feed).to be_manual
    expect(feed.configured_publish_mode).to eq("auto")
  end

  it "marks a failed send with the partner's answer" do
    fill_metadata
    stub_request(:post, "#{base}/warp-engine/metadata").to_return(status: 422, body: { ok: false, error: "content_incomplete", field: "content" }.to_json)

    perform_enqueued_jobs { WarpEngine::Feeds.dispatch(publish_event) }

    expect(WarpEngine::Feeds::FeedDeliveryRepository.for_feed("indie2go").last)
      .to have_attributes(status: "failed", http_status: 422, message: "/warp-engine/metadata: content_incomplete (content)")
  end

  it "logs every partner call and the finished delivery as JSON lines, without the API key" do
    stub_partner
    fill_metadata
    stub_request(:post, %r{\A#{base}/warp-engine/artifact}).to_return(status: 422, body: { ok: false, error: "sha256_mismatch" }.to_json)
    lines = []
    allow(Rails.logger).to receive(:info).and_wrap_original do |original, message = nil, &block|
      lines << message if message.to_s.start_with?(WarpEngine::Feeds::FeedLog.mark("indie2go"))
      original.call(message, &block)
    end

    perform_enqueued_jobs { WarpEngine::Feeds.dispatch(publish_event) }

    entries = lines.map { |line| JSON.parse(line.delete_prefix(WarpEngine::Feeds::FeedLog.mark("indie2go"))) }
    calls = entries.select { |entry| entry["event"] == "call" }
    expect(calls.map { |call| [ call["endpoint"], call["status"], call["ok"] ] })
      .to eq([ [ "/warp-engine/metadata", 200, true ], [ "/warp-engine/artifact", 422, false ] ])
    expect(calls.first).to include("feed" => "indie2go", "external_id" => "impostor", "version" => "1.0", "remote_id" => "1234")
    expect(calls.last).to include("error" => "sha256_mismatch", "answer" => { ok: false, error: "sha256_mismatch" }.to_json, "content_type" => "application/zip")
    expect(calls.map { |call| call["transaction_id"] }.uniq.size).to eq(1)
    expect(entries.last).to include("event" => "delivery", "status" => "failed", "http_status" => 422, "transaction_id" => calls.first["transaction_id"])
    expect(lines.join).not_to include("i2g_test")
  end

  it "sends the cover as a PNG, scaled up to the feed's smallest picture size" do
    stub_partner
    fill_metadata
    FileUtils.mkdir_p(Image.upload_path)
    image = create(:image, filename: "cover-#{SecureRandom.hex(4)}.gif", content_type: "image/gif")
    FileUtils.cp(file_fixture("pictures/interlaced.gif"), image.file_path)
    WarpEngine::Catalog::SoftwareImage.create!(software: software, image_id: image.id, is_default: true, position: 1)
    sizes = []
    stub_request(:post, %r{\A#{base}/warp-engine/image}).with { |request|
      picture = ChunkyPNG::Image.from_blob(request.body)
      sizes << [ request.headers["Content-Type"], picture.width >= 320 && picture.height >= 180 ]
    }.to_return(status: 200, body: { ok: true }.to_json)

    perform_enqueued_jobs { WarpEngine::Feeds.dispatch(publish_event) }

    expect(WarpEngine::Feeds::FeedDeliveryRepository.for_feed("indie2go").last).to have_attributes(status: "succeeded")
    expect(sizes).to eq([ [ "image/png", true ] ])
    expect(a_request(:post, %r{/warp-engine/image\?.*kind=cover})).to have_been_made.once
  ensure
    FileUtils.rm_f(image.file_path) if image
  end

  it "fails the line, not the job, when the send breaks on our side" do
    stub_partner
    fill_metadata
    allow(WarpEngine::Feeds::Indie2go::Client).to receive(:new).and_raise(NoMethodError, "boom")

    perform_enqueued_jobs { WarpEngine::Feeds.dispatch(publish_event) }

    expect(WarpEngine::Feeds::FeedDeliveryRepository.for_feed("indie2go").last).to have_attributes(status: "failed", message: "NoMethodError: boom")
  end

  it "takes the store link away on a removal" do
    stub_partner
    fill_metadata
    perform_enqueued_jobs { WarpEngine::Feeds.dispatch(publish_event) }

    perform_enqueued_jobs { WarpEngine::Feeds.dispatch(WarpEngine::Catalog::Event.removal(software)) }

    expect(software.links.reload.select(&:store?)).to be_empty
    expect(WarpEngine::Feeds::FeedPublicationRepository.find_for("indie2go", software.id)).to be_nil
  end

  it "keeps the internal tag out of the public catalog but lets the feed select on it" do
    expect(software.tags).not_to have_key("publish_partner")
    expect(software.tags(builtin: true)).to include("publish_partner" => "true")
    expect(WarpEngine::Catalog::SoftwareService.new.vocabulary[:tags].map { |tag| tag[:key] }).not_to include("publish_partner")
    expect(WarpEngine::Catalog::Tags.filter("publish_partner" => "true")).to be_empty
    expect(WarpEngine::Feeds::PublishingService.new.status(feed: feed).map { |row| row.software.name }).to eq(%w[impostor])
  end

  it "takes the feed metadata of a publish" do
    WarpEngine::Feeds::SoftwareMetadataService.new.record_publish(software: software, feeds: { "indie2go" => { "genre" => "puzzle", "bogus" => 1 }, "nope" => {} })

    expect(WarpEngine::Feeds::SoftwareMetadataRepository.find_for("indie2go", software.id).values).to eq("genre" => "puzzle")
  end
end
