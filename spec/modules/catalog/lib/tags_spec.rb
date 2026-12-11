require "rails_helper"
require_relative "../../../support/tag_helpers"

RSpec.describe WarpEngine::Catalog::Tags do
  include TagHelpers

  it "keeps the tags and their values in the declared order, with their texts" do
    expect(described_class.keys).to eq(%w[origin content])
    origin = described_class.find(:origin)
    expect(origin).to have_attributes(label: "Origin", description: "Original idea or adaptation?", position: 1)
    expect(origin.value_keys).to eq(%w[original adaptation])
    expect(described_class.find(:content).value(:ai_assisted)).to have_attributes(badge_label: "AI-assisted", abbr: "AI/H", badge: "ai", position: 2)
  end

  it "defaults the badge label to the label and the abbreviation to the key" do
    WarpEngine.config.tag(:mode, label: "Mode") { value :solo, label: "Solo" }

    expect(described_class.find(:mode).value(:solo)).to have_attributes(badge_label: "Solo", abbr: "SOLO")
  end

  it "replaces a tag declared again in its place" do
    WarpEngine.config.tag(:origin, label: "Source") { value :original, label: "Original" }

    expect(described_class.keys).to eq(%w[origin content])
    expect(described_class.find(:origin)).to have_attributes(label: "Source", position: 1)
  end

  it "refuses malformed declarations" do
    expect { WarpEngine.config.tag("Bad Key", label: "x") { value :a, label: "A" } }.to raise_error(ArgumentError, /must match/)
    expect { WarpEngine.config.tag(:empty, label: "x") }.to raise_error(ArgumentError, /no values/)
    expect { WarpEngine.config.tag(:twice, label: "x") { value(:a, label: "A") && value(:a, label: "B") } }.to raise_error(ArgumentError, /twice/)
    expect { WarpEngine.config.tag(:long, label: "x") { value :a, label: "A", badge_label: "Far too long a badge" } }.to raise_error(ArgumentError, /longer/)
    expect { WarpEngine.config.tag(:abbr, label: "x") { value :a, label: "A", abbr: "TOOLONG" } }.to raise_error(ArgumentError, /abbr/)
  end

  it "reads assignments from a Hash or the Lua header form" do
    expect(described_class.parse(origin: "adaptation", content: "")).to eq("origin" => "adaptation", "content" => nil)
    expect(described_class.parse("origin=adaptation, content: handwritten")).to eq("origin" => "adaptation", "content" => "handwritten")
    expect(described_class.parse(nil)).to eq({})
  end

  it "tells the declared pairs from the rest" do
    input = { "origin" => "remake", "content" => "handwritten", "mood" => "dark" }

    expect(described_class.unknown(input)).to eq(%w[origin:remake mood])
    expect(described_class.known(input)).to eq("content" => "handwritten")
  end

  it "orders values and joins their abbreviations" do
    tags = { "content" => "ai_assisted", "origin" => "original" }

    expect(described_class.ordered(tags).keys).to eq(%w[origin content])
    expect(described_class.abbrs(tags)).to eq("ORIG AI/H")
    expect(described_class.abbrs({})).to eq("")
  end

  it "reads a filter of tag keys to comma-separated values, leaving out undeclared tags" do
    expect(described_class.filter("origin" => "original, adaptation", "content" => [ "none" ], "mood" => "dark"))
      .to eq("origin" => %w[original adaptation], "content" => %w[none])
  end
end
