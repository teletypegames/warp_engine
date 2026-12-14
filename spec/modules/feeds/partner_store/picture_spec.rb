require "rails_helper"

RSpec.describe WarpEngine::Feeds::PartnerStore::Picture do
  let(:fixtures) { Rails.root.join("../fixtures/files/pictures").expand_path }

  it "turns an interlaced GIF with a transparent colour into the same PNG" do
    png = described_class.new(File.binread(fixtures.join("interlaced.gif"))).png
    expected = ChunkyPNG::Image.from_file(fixtures.join("interlaced.png").to_s)

    expect([ png.width, png.height ]).to eq([ expected.width, expected.height ])
    expected.height.times do |y|
      expected.width.times do |x|
        alpha = ChunkyPNG::Color.a(expected[x, y])
        expect(alpha.zero? ? ChunkyPNG::Color.a(png[x, y]) : png[x, y]).to eq(alpha.zero? ? 0 : expected[x, y])
      end
    end
  end

  it "sends a GIF as a PNG and a PNG as it is" do
    described_class.open(fixtures.join("interlaced.gif").to_s) do |path, type|
      expect(type).to eq("image/png")
      expect(File.binread(path, 8)).to eq("\x89PNG\r\n\x1A\n".b)
    end
    described_class.open(fixtures.join("interlaced.png").to_s) do |path, type|
      expect([ path, type ]).to eq([ fixtures.join("interlaced.png").to_s, "image/png" ])
    end
  end

  it "refuses a type the store does not take and bytes that are no GIF" do
    Tempfile.create([ "picture", ".bmp" ]) do |file|
      expect { described_class.open(file.path) { nil } }.to raise_error(WarpEngine::Feeds::PartnerStore::Client::Failure, /image\/bmp is not taken/)
    end
    expect { described_class.new("not a gif").png }.to raise_error(WarpEngine::Feeds::PartnerStore::Client::Failure, "not a GIF")
  end
end
