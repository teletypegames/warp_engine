require "rails_helper"

RSpec.describe WarpEngine::Platform::WebBinding do
  def platform(name) = WarpEngine::Platform.find!(name)

  it "binds C64, Plus/4 and C16 to EmulatorJS with their VICE cores, DOS to its DOSBox core, TIC-80 to its player" do
    expect(platform("c64").web_binding).to have_attributes(key: "emulatorjs", runtime: "emulatorjs", payload: "package",
                                                           default: true)
    expect(platform("c64").web_binding.params).to include(core: "vice_x64sc")
    expect(platform("plus4").web_binding.params).to include(core: "vice_xplus4")
    expect(platform("c16").web_binding.params).to include(core: "vice_xplus4", options: include("vice_plus4_model" => "C16 PAL"))
    expect(platform("plus4").web_binding.params[:options]).not_to have_key("vice_plus4_model")
    expect(platform("tic80").web_binding.runtime).to eq("tic80")
    expect(platform("dos").web_binding).to have_attributes(runtime: "emulatorjs", isolated: true,
                                                           params: include(core: "dosbox_pure", launcher: "dos"))
    expect(platform("godot").web_bindings).to be_empty
  end

  it "loads the Plus/4's and the C16's disks through the virtual drive, the only one their core finds files with" do
    %w[plus4 c16].each do |name|
      expect(platform(name).web_binding.params[:options]).to include("vice_drive_true_emulation" => "disabled")
    end
    expect(platform("c64").web_binding.params[:options]).not_to have_key("vice_drive_true_emulation")
  end

  it "keeps the virtual drive of the Plus/4 and the C16 once the autostart is over" do
    steps = [ { "vice_drive_true_emulation" => "enabled" }, { "vice_drive_true_emulation" => "disabled" } ]
    %w[plus4 c16].each do |name|
      expect(platform(name).web_binding.params[:later_options]).to eq("frame" => 400, "steps" => steps)
    end
  end

  it "starts a C64 disk through the virtual drive and warps the loads after it" do
    params = platform("c64").web_binding.params

    expect(params[:later_options]).to eq("frame" => 100, "steps" => [ { "vice_drive_true_emulation" => "disabled" } ])
    expect(params[:options]).to include("vice_autoloadwarp" => "disk_mute", "vice_warp_boost" => "enabled")
  end

  it "takes the core from the platform's libretro core" do
    expect(platform("c64").libretro).to have_attributes(key: "vice_x64sc", file: "vice_x64sc_libretro", name: "VICE x64sc")
    expect(platform("dos").libretro.key).to eq(platform("dos").web_binding.params[:core])
    expect(platform("godot").libretro).to be_nil

    expect do
      WarpEngine::Platform::Builder.new("amiga").instance_eval { web :emulatorjs, core: :libretro }
    end.to raise_error(ArgumentError, /before libretro/)
  end

  it "makes the first binding the default unless another one says so" do
    builder = WarpEngine::Platform::Builder.new("amiga")
    builder.web :emulatorjs, core: "puae"
    builder.web :emulatorjs, as: :fast, core: "puae2021", default: true
    bindings = builder.build.web_bindings

    expect(bindings.map { |binding| [ binding.key, binding.default ] }).to eq([ [ "emulatorjs", false ], [ "fast", true ] ])
    expect { builder.web :emulatorjs, core: "x" }.to raise_error(ArgumentError, /declared twice/)
  end

  it "lets the host add a binding, make it the default and switch another one off" do
    config = WarpEngine::Configuration.new
    config.platform_web :c64, :emulatorjs, as: :fast, core: "vice_x64"
    config.platform_web :c64, :fast, default: true
    config.platform_web :plus4, :emulatorjs, enabled: false
    allow(WarpEngine).to receive(:config).and_return(config)

    expect(platform("c64").web_bindings.map(&:key)).to eq(%w[emulatorjs fast])
    expect(platform("c64").web_binding.key).to eq("fast")
    expect(platform("c64").web_binding("emulatorjs").params[:core]).to eq("vice_x64sc")
    expect(platform("plus4").web_bindings).to be_empty
    expect(platform("plus4").all_web_bindings.map(&:enabled)).to eq([ false ])
  end

  it "merges a host's parameter change into the builtin binding" do
    config = WarpEngine::Configuration.new
    config.platform_web :c64, :emulatorjs, core: "vice_x64", isolated: true
    allow(WarpEngine).to receive(:config).and_return(config)

    expect(platform("c64").web_binding).to have_attributes(isolated: true, params: include(core: "vice_x64", options: be_a(Hash)))
  end

  it "names what is wrong with a binding" do
    expect(described_class.build(:nope).errors).to eq([ "runtime nope is not defined" ])
    expect(described_class.build(:emulatorjs, payload: :floppy).errors)
      .to contain_exactly("payload floppy is not an asset kind", "core is required")
    expect(described_class.build(:emulatorjs, core: "vice_x64sc")).to be_valid
  end
end
