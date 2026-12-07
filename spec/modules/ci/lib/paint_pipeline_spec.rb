require "rails_helper"
require_relative "../../../support/pipeline_helpers"

RSpec.describe "The Paint check of a pipeline" do
  include PipelineHelpers

  [ WarpEngine::Ci::Woodpecker::PipelineConfig, WarpEngine::Ci::Gitlab::PipelineConfig ].each do |config_class|
    describe config_class.name do
      define_method(:render) do |platform, spec|
        config_class.new(platforms: { platform => { builder: "registry.example/builder:1" }.merge(spec) })
                    .render(platform: platform, name: "game", update_server: "https://games.example", options: {})
      end

      it "checks the graphics exports when the host turns it on and the platform has a graphics profile" do
        yaml = render("c64", paint: { cli: "https://forge.example/warpengine-paint.cjs" })
        script = step_script(yaml, "paint")

        expect(script).to include("PAINT_CLI='https://forge.example/warpengine-paint.cjs'", "warpengine-paint.cjs check --host \"$UPDATE_SERVER\"", "warpengine-paint.cjs validate --host \"$UPDATE_SERVER\"")
        expect(yaml).to include(WarpEngine::Ci::PipelineConfig::PAINT_IMAGE)
        expect { YAML.safe_load(yaml) }.not_to raise_error
      end

      it "runs it in the image the host names" do
        expect(render("tic80", paint: { cli: "https://forge.example/p.cjs", image: "registry.example/node:22" })).to include("registry.example/node:22")
      end

      it "leaves it out when the host does not turn it on, or the platform has no graphics profile" do
        expect(render("c64", {})).not_to include("warpengine-paint")
        expect(render("golang", paint: { cli: "https://forge.example/p.cjs" })).not_to include("warpengine-paint")
      end

      it "passes a repository without .aseprite sources without downloading anything" do
        script = step_script(render("c64", paint: { cli: "https://forge.example/p.cjs" }), "paint")

        Dir.mktmpdir do |dir|
          File.write(File.join(dir, "main.asm"), "; no graphics\n")
          output, status = Open3.capture2e("sh", "-c", script, chdir: dir)
          expect(status).to be_success
          expect(output).to include("no .aseprite sources: Paint check skipped")
        end
      end
    end
  end
end
