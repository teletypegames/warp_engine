require "rails_helper"

RSpec.describe WarpEngine::Platform::ProjectFile do
  def build(&block)
    builder = WarpEngine::Platform::Builder.new("demo")
    builder.instance_eval(&block)
    builder.build
  end

  it "declares the files a project holds, with their need, reason and marker condition" do
    definition = build do
      option :build, description: "the toolchain", values: %w[acme oscar64]
      file "main.asm", when: { build: [ nil, "acme" ] }, why: "the program"
      file "README.md", need: :recommended, why: "the readme"
      file "src/", need: :optional, why: "the sources"
    end

    expect(definition.files.map(&:to_h)).to eq([
      { "path" => "main.asm", "alternatives" => [], "folder" => false, "need" => "required", "why" => "the program", "when" => { "build" => [ nil, "acme" ] } },
      { "path" => "README.md", "alternatives" => [], "folder" => false, "need" => "recommended", "why" => "the readme", "when" => {} },
      { "path" => "src/", "alternatives" => [], "folder" => true, "need" => "optional", "why" => "the sources", "when" => {} }
    ])
  end

  it "refuses an unknown need, a second declaration, an unknown keyword and an undeclared option" do
    expect { build { file "a", need: :maybe, why: "x" } }.to raise_error(ArgumentError, /needs one of/)
    expect { build { file("a", why: "x"); file("a", why: "y") } }.to raise_error(ArgumentError, /declared twice/)
    expect { build { file "a", why: "x", if: { a: 1 } } }.to raise_error(ArgumentError, /takes only when/)
    expect { build { file "a", why: "x", when: { build: %w[acme] } } }.to raise_error(ArgumentError, /undeclared option build/)
  end

  it "takes a list of paths as one file with alternatives" do
    definition = build { file %w[a/.clang-format b/.clang-format], need: :optional, why: "style" }

    expect(definition.files.first.to_h).to include("path" => "a/.clang-format", "alternatives" => %w[b/.clang-format])
  end

  it "keeps the files on every variant" do
    platform = WarpEngine::Platform.find!("golang")

    expect(platform.files.map(&:path)).to eq(%w[go.mod go.sum])
    expect(platform.for_app("gui").files.map(&:path)).to eq(%w[go.mod go.sum])
  end

  {
    "tic80" => %w[inc/], "ebitengine" => %w[go.mod go.sum], "love" => %w[main.lua conf.lua],
    "c64" => %w[main.asm src/ .clang-format test/], "plus4" => %w[main.asm src/], "c16" => %w[main.asm src/],
    "godot" => %w[project.godot export_presets.cfg], "phaser" => %w[src/ package.json package-lock.json vite.config.*],
    "electron" => %w[package.json package-lock.json tsconfig.build.json], "dos" => %w[SOURCE/ SOURCE/.clang-format],
    "batocera" => %w[*.py], "retroarch" => %w[*.py]
  }.each do |name, paths|
    it "gives #{name} its project files" do
      expect(WarpEngine::Platform.find!(name).files.map(&:path)).to eq(paths)
    end
  end
end
