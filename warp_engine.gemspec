require_relative "lib/warp_engine/version"

Gem::Specification.new do |spec|
  spec.name        = "warp_engine"
  spec.version     = WarpEngine::VERSION
  spec.authors     = [ "Teletype Games" ]
  spec.summary     = "Retro software catalog engine with a CI-callable release updater"
  spec.description = "Mountable Rails engine providing a software catalog (softwares, releases, " \
                     "release assets, image links, platform links), a pipeline-callable update endpoint, " \
                     "a public read-only JSON API and ActiveAdmin resources for a host-owned admin."
  spec.license     = "MIT"
  spec.homepage    = "https://teletypegames.org"

  spec.required_ruby_version = ">= 3.3"

  # Must match the --host passed to `gem push`; the scm serves one RubyGems
  # registry per org, and the engine lives in `engines`.
  spec.metadata["allowed_push_host"] = "https://git.teletypegames.org/api/packages/engines/rubygems"
  spec.metadata["source_code_uri"]   = "https://git.teletypegames.org/engines/warp_engine"
  spec.metadata["documentation_uri"] = "https://wiki.teletypegames.org/rdoc/warp_engine/latest/"

  spec.files = Dir["{app,config,db,lib}/**/*", "sig/**/*.rbs", "sig/manifest.yaml", "README.md", "LICENSE"]

  spec.add_dependency "rails", ">= 8.1"
  spec.add_dependency "rails-i18n", ">= 8.0"
  spec.add_dependency "blueprinter"
  spec.add_dependency "rubyzip", "~> 2.3"
  spec.add_dependency "chunky_png", "~> 1.4"
  spec.add_dependency "rexml", "~> 3.2"
  spec.add_dependency "apipie-rails"
  spec.add_dependency "cancancan", "~> 3.7", ">= 3.7.1"
  spec.add_dependency "hailing_frequencies", "~> 0.3"
end
