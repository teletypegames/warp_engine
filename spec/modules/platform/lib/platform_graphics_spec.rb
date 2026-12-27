require "rails_helper"

RSpec.describe WarpEngine::Platform::Graphics do
  def describe_platform(name) = WarpEngine::Platform::DescriptionService.new.find(name)

  it "turns WarpEngine Paint on for TIC-80, the C64, the Plus/4, DOS and the modern engines" do
    on = WarpEngine::Platform::BUILTIN.select { |name| WarpEngine::Platform.find!(name).graphics_profile }

    expect(on).to match_array(%w[tic80 ebitengine love c64 plus4 c16 godot phaser electron dos])
  end

  it "describes the modern profile with a free size and the engine's animation data" do
    graphics = describe_platform("godot")["graphics"]

    expect(graphics).to include("profile" => "modern", "meta" => "godot_tres", "freeSize" => { "maxWidth" => 2048, "maxHeight" => 2048 })
    expect(describe_platform("love")["graphics"]["meta"]).to eq("love_lua")
  end

  it "describes the C64 profile with its fixed palettes, presets and exports" do
    graphics = describe_platform("c64")["graphics"]

    expect(graphics["palettes"].map { |palette| [ palette["key"], palette["fixed"], palette["colors"].size ] }).to eq([ [ "pepto", true, 16 ], [ "colodore", true, 16 ] ])
    multicolor = graphics["presets"].find { |preset| preset["key"] == "sprite_multicolor" }
    expect(multicolor).to include("width" => 12, "height" => 21, "pixelRatio" => [ 2, 1 ], "export" => "sprite_multicolor")
    expect(multicolor["colors"]).to eq("max" => 4, "transparent" => true, "slots" => %w[transparent shared_d025 own_d027 shared_d026])
    koala = graphics["presets"].find { |preset| preset["key"] == "bitmap_multicolor" }
    expect(koala["cell"]).to eq("width" => 4, "height" => 8, "max" => 4, "global" => 1)
    expect(graphics["exports"]["sprite_hires"]).to eq("bpp" => 1, "order" => "msb", "layout" => { "kind" => "rows" }, "padTo" => 64,
                                                       "wrappers" => %w[bin acme c], "dir" => "gfx")
    expect(graphics["presets"].find { |preset| preset["key"] == "figure_multicolor" }).to include("pixelRatio" => [ 2, 1 ], "export" => "cell_figure")
    expect(graphics["exports"]["packed_picture"]).to include("encoder" => "cell_dictionary", "layout" => { "kind" => "cells" })
    expect(graphics["presets"].find { |preset| preset["key"] == "screens_multicolor" }).to include("pixelRatio" => [ 2, 1 ], "export" => "screen_set")
    expect(graphics["exports"]["screen_set"]).to include("encoder" => "screen_set", "layout" => { "kind" => "cells" }, "wrappers" => %w[acme c bin])
    expect(graphics["presets"].find { |preset| preset["key"] == "bitmap_set_multicolor" }).to include("pixelRatio" => [ 2, 1 ], "export" => "bitmap_set")
    expect(graphics["exports"]["bitmap_set"]).to include("encoder" => "bitmap_set", "layout" => { "kind" => "cells" }, "wrappers" => %w[acme c bin])
  end

  it "describes the TIC-80 tile layout" do
    expect(describe_platform("tic80")["graphics"]["exports"]["cart"]["layout"]).to eq("kind" => "tiles", "width" => 8, "height" => 8)
  end

  it "describes the Plus/4 with the 128 TED colors and its attribute bitmaps" do
    graphics = describe_platform("plus4")["graphics"]

    expect(graphics["palettes"].map { |palette| [ palette["key"], palette["fixed"], palette["colors"].size ] }).to eq([ [ "colodore", true, 128 ], [ "yape", true, 128 ] ])
    expect(graphics["exports"]["bitmap_multicolor"]).to include("encoder" => "ted_attributes", "layout" => { "kind" => "ted_multicolor" })
    expect(graphics["presets"].find { |preset| preset["key"] == "packed_multicolor" }).to include("pixelRatio" => [ 2, 1 ], "export" => "packed_picture")
    expect(graphics["exports"]["packed_picture"]).to include("encoder" => "ted_dictionary", "layout" => { "kind" => "cells" })
  end

  it "gives the C16 the Plus/4 profile" do
    expect(describe_platform("c16")["graphics"]).to eq(describe_platform("plus4")["graphics"])
  end

  it "describes DOS with the VGA palette, the 5:6 screen and linear 8-bit exports" do
    graphics = describe_platform("dos")["graphics"]

    expect(graphics["palettes"].first).to include("key" => "vga", "fixed" => false)
    expect(graphics["palettes"].first["colors"].first(2)).to eq(%w[000000 0000aa])
    expect(graphics["presets"].find { |preset| preset["key"] == "screen" }).to include("width" => 320, "height" => 200, "pixelRatio" => [ 5, 6 ])
    expect(graphics["exports"]["linear"]).to include("encoder" => "vga_linear", "bpp" => 8)
  end

  it "finds nothing wrong with the builtin profiles" do
    findings = WarpEngine::Platform::IntegrityService.new.check(names: %w[tic80 c64 plus4 c16 dos], data: false).findings

    expect(findings.select { |finding| finding.code.start_with?("graphics") }).to be_empty
  end

  context "with a broken profile" do
    let(:config) { WarpEngine::Configuration.new }

    before do
      WarpEngine::Platform.graphics :broken_spec do
        palette :bad, "Bad", colors: %w[123 ffffff]
        preset :big, "Big", size: [ 8, 8 ], colors: 9, slots: %i[a b], export: :missing
      end
      config.register_platform "graphicsspec" do
        kind :package, ext: ".bin", required: true
        graphics :broken_spec, meta: :unknown
      end
      allow(WarpEngine).to receive(:config).and_return(config)
    end

    after { WarpEngine::Platform.graphics_profiles.delete("broken_spec") }

    it "reports the bad color, the missing export, too many colors, the slots and the meta" do
      codes = WarpEngine::Platform::IntegrityService.new.check(names: %w[graphicsspec], data: false).findings.map(&:code)

      expect(codes).to include("graphics_color", "graphics_export", "graphics_colors", "graphics_slots", "graphics_meta")
    end
  end
end
