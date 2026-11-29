require "rails_helper"
require_relative "../support/pipeline_helpers"

RSpec.describe "Commodore pipelines" do
  [ WarpEngine::CI::Woodpecker::PipelineConfig, WarpEngine::CI::Gitlab::PipelineConfig ].product(%w[c64 plus4]).each do |config_class, platform|
    describe "#{config_class} #{platform}" do
      define_method(:render) do |config_class, options = {}|
        config_class.new(platforms: { platform => { builder: "registry.example/builder:1", exporter: "registry.example/commodore-player:1" } })
                    .render(platform: platform, name: "we-c64", update_server: "https://games.example", options: options)
      end

      it "assembles main.asm with ACME by default" do
        yaml = render(config_class)

        expect(yaml).to include("acme -f cbm -o we-c64.prg main.asm")
        expect(yaml).not_to include("make we-c64.prg")
        expect { YAML.safe_load(yaml) }.not_to raise_error
      end

      it "never runs the repository's Makefile, whatever the marker says" do
        yaml = render(config_class, { "build" => "make", "media" => "d64" })

        build = step_script(yaml, "build")
        expect(build).not_to match(/^\s*make\b/)
        expect(build).to include("acme -f cbm -o we-c64.prg main.asm")
      end

      it "writes the disk image with cc1541 around the program when the marker says media: d64" do
        yaml = render(config_class, { "media" => "d64" })

        expect(yaml).to include("acme -f cbm -o we-c64.prg main.asm", "cc1541 -q -n 'we-c64' -i 00 -f 'we-c64' -w we-c64.prg we-c64.d64",
                                "cp we-c64.d64 we-c64-$VERSION.d64")
        expect { YAML.safe_load(yaml) }.not_to raise_error
      end

      it "cuts the disk and file name to 16 characters" do
        yaml = config_class.new(platforms: { platform => { builder: "b:1" } })
                           .render(platform: platform, name: "escape-from-prypjat", update_server: "https://g.example", options: { "media" => "d64" })

        expect(yaml).to include("cc1541 -q -n 'escape-from-pryp' -i 00 -f 'escape-from-pryp' -w escape-from-prypjat.prg escape-from-prypjat.d64")
      end

      it "generates versioned Doxygen docs from the C sources under src/" do
        yaml = render(config_class, { "build" => "acme" })

        expect(yaml).to include("doxygen -", "PROJECT_NUMBER", "NAME='we-c64'", "warp_cdoc c src '*.c' '*.h'")
        expect { YAML.safe_load(yaml) }.not_to raise_error
      end

      it "skips the docs of a repository without C sources" do
        script = step_script(render(config_class), "docs")

        Dir.mktmpdir do |dir|
          output, status = Open3.capture2e("sh", "-c", script, chdir: dir)
          expect(status).to be_success
          expect(output).to include("No sources under src/: no docs")
        end
      end

      it "uploads the docs when the build made them" do
        script = step_script(render(config_class, { "build" => "acme" }), "upload")

        calls, status = run_with_fake_curl(script, files: { "we-c64-1.0.prg" => "prg", "we-c64-1.0-docs.zip" => "z", "metadata.json" => "{}" })
        expect(status).to be_success
        expect(uploaded_files(calls)).to contain_exactly("we-c64-1.0.prg", "we-c64-1.0-docs.zip", "we-c64-1.0.metadata.json")
      end

      it "leaves out the players and keeps the docs when the marker disables them, and tells the publish" do
        yaml = render(config_class, { "build" => "acme", "disable" => "web win_x64 linux_x64 mac_arm64" })

        expect(yaml).not_to include("commodore-pack")
        expect(yaml).to include("doxygen -")
        expect(step_script(yaml, "publish")).to include("DISABLE='web,win_x64,linux_x64,mac_arm64'")
        calls, = run_with_fake_curl(step_script(yaml, "upload"),
                                    files: { "we-c64-1.0.prg" => "p", "we-c64-1.0-docs.zip" => "z", "we-c64-1.0-win-x64.zip" => "z", "metadata.json" => "{}" })
        expect(uploaded_files(calls)).to contain_exactly("we-c64-1.0.prg", "we-c64-1.0-docs.zip", "we-c64-1.0.metadata.json")
      end

      it "takes the disabled kinds as a YAML list too, and builds no docs when they are disabled" do
        yaml = render(config_class, { "build" => "acme", "disable" => %w[docs mac_arm64] })

        expect(yaml).not_to include("doxygen -")
        expect(yaml).to include("commodore-pack")
        expect(step_script(yaml, "publish")).to include("DISABLE='docs,mac_arm64'")
      end

      it "sends no disabled kinds without the marker key" do
        expect(step_script(render(config_class), "publish")).not_to include("DISABLE=")
      end

      it "uploads a disk image in place of the program when the build made one" do
        script = step_script(render(config_class, { "media" => "d64" }), "upload")

        calls, status = run_with_fake_curl(script, files: { "we-c64-1.0.d64" => "disk", "metadata.json" => "{}" })
        expect(status).to be_success
        expect(uploaded_files(calls)).to contain_exactly("we-c64-1.0.d64", "we-c64-1.0.metadata.json")
      end

      it "uploads the program and its metadata always, and the players only when they were built" do
        script = step_script(render(config_class), "upload")
        program = { "we-c64-1.0.prg" => "prg", "metadata.json" => "{}" }

        calls, status = run_with_fake_curl(script, files: program, env: { "UPDATE_SERVER" => "https://games.example" })
        expect(status).to be_success
        expect(uploaded_files(calls)).to contain_exactly("we-c64-1.0.prg", "we-c64-1.0.metadata.json")
        expect(calls.first).to include("https://games.example/build/upload?name=we-c64&version=1.0")

        calls, = run_with_fake_curl(script, files: program.merge("we-c64-1.0.html.zip" => "z", "we-c64-1.0-win-x64.zip" => "z"))
        expect(uploaded_files(calls)).to contain_exactly("we-c64-1.0.prg", "we-c64-1.0.metadata.json",
                                                         "we-c64-1.0-win-x64.zip")
      end

      it "fails the upload without the program, the kind the platform requires" do
        _, status = run_with_fake_curl(step_script(render(config_class), "upload"), files: { "metadata.json" => "{}" })

        expect(status).not_to be_success
      end

      it "publishes the build under its own platform" do
        calls, = run_with_fake_curl(step_script(render(config_class), "publish"),
                                    env: { "UPDATE_SERVER" => "https://u.example", "CI_COMMIT_SHA" => "abc1234" })

        expect(calls.last).to end_with("https://u.example/build/publish?name=we-c64&platform=#{platform}&version=1.0&commit=abc1234")
      end
    end
  end

  describe "the C toolchains on the C64" do
    def render(options)
      WarpEngine::CI::Woodpecker::PipelineConfig.new(platforms: { "c64" => { builder: "b:1" } })
                                                .render(platform: "c64", name: "ucmd", update_server: "https://g.example", options: options)
    end

    let(:c_sources) { "$(find src \\( -name '*.c' \\) -not -path '*/host/*' | LC_ALL=C sort)" }

    it "compiles src/**/*.c with Oscar64, the host/ folders left out" do
      expect(render({ "build" => "oscar64" })).to include("oscar64 -tm=c64 -i=src -o=ucmd.prg #{c_sources}")
    end

    it "turns the optimisation options into fixed Oscar64 flags" do
      expect(render({ "build" => "oscar64", "optimize" => "1", "outline" => "on" })).to include("oscar64 -tm=c64 -O1 -Oo -i=src -o=ucmd.prg")
      expect(render({ "build" => "oscar64", "optimize" => "size" })).to include("oscar64 -tm=c64 -Os -i=src")
    end

    it "drops an optimisation value it does not know" do
      expect(render({ "build" => "oscar64", "optimize" => "9" })).to include("oscar64 -tm=c64 -i=src -o=ucmd.prg")
    end

    it "compiles with cc65 and links ip65 from the builder image when the marker says net: ip65" do
      expect(render({ "build" => "cc65", "net" => "ip65" })).to include(
        "cl65 -t c64 -O -I src -I /usr/local/share/ip65/inc -o ucmd.prg " \
        "$(find src \\( -name '*.c' -o -name '*.s' \\) -not -path '*/host/*' | LC_ALL=C sort) " \
        "/usr/local/share/ip65/ip65_tcp.lib /usr/local/share/ip65/ip65_c64.lib"
      )
    end

    it "builds the program and the disk around it in the shell" do
      script = step_script(render({ "build" => "oscar64", "media" => "d64" }), "build")
      bin = Dir.mktmpdir
      File.write(File.join(bin, "oscar64"), "#!/bin/sh\necho \"$@\" > oscar64.args\nfor a; do case $a in -o=*) touch \"${a#-o=}\";; esac; done\n")
      File.write(File.join(bin, "cc1541"), "#!/bin/sh\nfor last; do :; done; touch \"$last\"\n")
      FileUtils.chmod("+x", Dir[File.join(bin, "*")])

      Dir.mktmpdir do |dir|
        FileUtils.mkdir_p(File.join(dir, "src/platform/host"))
        %w[src/main.c src/platform/c64.c src/platform/host/stub.c].each { |f| File.write(File.join(dir, f), "") }
        File.write(File.join(dir, ".version"), "1.0")
        File.write(File.join(dir, "metadata.json"), "{}")
        output, status = Open3.capture2e({ "PATH" => "#{bin}:#{ENV.fetch("PATH")}" }, "sh", "-c", script, chdir: dir)

        expect(status).to be_success, output
        args = File.read(File.join(dir, "oscar64.args"))
        expect(args).to include("src/main.c src/platform/c64.c")
        expect(args).not_to include("host")
        expect(File).to exist(File.join(dir, "ucmd-1.0.d64"))
      end
    ensure
      FileUtils.rm_rf(bin)
    end
  end
end
