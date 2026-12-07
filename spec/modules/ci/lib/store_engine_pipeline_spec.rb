require "rails_helper"
require_relative "../../../support/pipeline_helpers"

RSpec.describe "store engine pipelines" do
  %w[batocera retroarch].each do |host|
    describe host do
      def render(host)
        WarpEngine::Ci::Woodpecker::PipelineConfig
          .new(platforms: { host => { builder: "registry.example/store-engine-builder:1", tools: "registry.example/ci-tools:1" } })
          .render(platform: host, name: "we-#{host}", update_server: "https://games.example")
      end

      it "tests and packs with its own commands, never the repository's scripts, and releases on tags" do
        yaml = render(host)
        steps = YAML.safe_load(yaml)["steps"].to_h { |step| [ step["name"], step ] }

        expect(steps.keys).to eq(%w[version check package docs upload publish tag])
        expect(yaml).to include("python3 -m py_compile \"$ENGINE\"", "tar -C dist -czf dist/release.tar.gz \"we-#{host}\"", "PLATFORM='#{host}'")
        expect(yaml).not_to include("scripts/")
        expect(steps.values_at("package", "docs", "upload", "publish").map { |step| step["when"] }).to all(eq([ { "event" => "tag" } ]))
      end

      it "packs the engine, its files and the pinned we-core into the release archive" do
        script = step_script(render(host), "package")
        bin = Dir.mktmpdir
        File.write(File.join(bin, "curl"), "#!/bin/sh\nwhile [ $# -gt 0 ]; do [ \"$1\" = -o ] && { echo 'VERSION = \"1\"' > \"$2\"; shift; }; shift; done\n")
        FileUtils.chmod("+x", File.join(bin, "curl"))

        Dir.mktmpdir do |dir|
          %w[store.py install.sh uninstall.sh config.example.json README.md LICENSE].each { |file| File.write(File.join(dir, file), "x = 1\n") }
          File.write(File.join(dir, "CORE_VERSION"), "v1.2.3\n")
          output, status = Open3.capture2e({ "PATH" => "#{bin}:#{ENV.fetch('PATH')}" }, "sh", "-c", "set -e\n#{script}", chdir: dir)

          expect(status).to be_success, output
          listing = IO.popen([ "tar", "-tzf", File.join(dir, "dist/release.tar.gz") ], &:read).split
          expect(listing).to include("we-#{host}/store.py", "we-#{host}/warpstore.py", "we-#{host}/install.sh")
        end
      ensure
        FileUtils.rm_rf(bin)
      end

      it "uploads the packed archive under the release name" do
        yaml = render(host)
        skip "the upload's prepare lines need jq" unless system("command -v jq >/dev/null 2>&1")

        files = { "we.metadata.json" => %({"name": "we-#{host}"}), "dist/release.tar.gz" => "archive" }
        calls, status = run_with_fake_curl(step_script(yaml, "upload"), files: files, version: "1.3.0")

        expect(status).to be_success
        expect(uploaded_files(calls)).to contain_exactly("we-#{host}-1.3.0.tar.gz", "we-#{host}-1.3.0.metadata.json")
      end
    end
  end
end
