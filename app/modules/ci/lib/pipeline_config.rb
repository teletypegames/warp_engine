require "erb"
require "pathname"
require "yaml"

module WarpEngine
  module Ci
    # Renders the per-platform pipeline a CI adapter serves for a marker config
    # (<tt>platform: godot</tt>). A pipeline is a list of Ci::Step objects:
    #
    # 1. +version+, which writes <tt>.version</tt> (<tt>scripts/version.sh</tt>);
    # 2. +paint+, when the host turns the Paint check on (+paint+ in the
    #    platform's settings, see WarpEngine::Configuration::CIDSL#paint) and the
    #    platform has a graphics profile: <tt>warpengine-paint check</tt>
    #    (<tt>scripts/paint.sh</tt>) fails the build when a committed graphics
    #    export is not what WarpEngine Paint writes from its source; a
    #    repository without <tt>.aseprite</tt> sources passes;
    #    then +check+, in the builder image, when the template lists +check+
    #    commands (the checks the marker turns on: <tt>format: clang-format</tt>,
    #    <tt>test: host</tt>…);
    # 3. the platform's own steps, from its CI-neutral template
    #    (<tt>app/modules/ci/lib/platforms/<template>.yaml.erb</tt>, or the
    #    host's, see WarpEngine::Platform::Builder#ci). A step on the builder
    #    or exporter image pulls it on every run; a step that builds native
    #    targets calls +warp_target+ (<tt>scripts/pack.sh</tt>), a step that
    #    writes Go docs +warp_godoc+ (<tt>scripts/godoc.sh</tt>), and the
    #    template gets +targets+, the upload suffix and mode of every native
    #    kind the pipeline builds;
    # 4. +upload+ and +publish+, generated from the platform's kinds
    #    (<tt>scripts/upload.sh</tt>, <tt>scripts/publish.sh</tt>): the kinds
    #    the pipeline always builds (and the metadata) must be there, every
    #    other kind the platform accepts is uploaded when the build made it;
    # 5. +tag+ after a push build when releases follow tags, and the SCM
    #    +release+ when the host asks for it.
    #
    # The adapter's renderer then writes the steps in its YAML dialect. This is
    # the provider-neutral base; Ci::Woodpecker::PipelineConfig and
    # Ci::Gitlab::PipelineConfig supply the renderer, the branch variables, the
    # SCM scripts and secrets.
    #
    # A CI-neutral template renders to a mapping with +steps+ (each +name+,
    # +image+, +commands+, optionally +environment+, +artifacts+, +pull+ and
    # +release+: true for a step that only a release build runs), an optional
    # +upload+ (+prepare+: shell lines run before the upload, +packages+: what
    # the upload needs from apk without a tools image) and an optional +check+
    # list of commands.
    #
    # Every command is the engine's own: the marker picks among the values a
    # platform declares (WarpEngine::Platform::MarkerOption) and never names a
    # command, a script or a path, and a repository's other CI configs are not
    # run. A marker with any other key or value is refused (Ci::InvalidMarker).
    class PipelineConfig
      # The pattern a platform name must match before its template is looked up.
      PLATFORM_FORMAT = /\A[a-z0-9_-]+\z/
      # The pattern both the key and the value of a marker option must match to reach the template.
      OPTION_FORMAT = /\A[A-Za-z0-9_.-]{1,64}\z/
      # The pattern the value of a marker option that takes names must match
      # (names or relative paths, separated by spaces or commas); the option's
      # own pattern then decides each name.
      LIST_FORMAT = %r{\A[A-Za-z0-9_./, -]{1,2048}\z}
      # The directory of the builtin CI-neutral platform templates.
      TEMPLATES_DIR = Pathname.new(__dir__.to_s).join("platforms")
      # The shared steps that release a build and run on tags only when releases follow tags.
      RELEASE_STEPS = %w[upload publish release].freeze
      # The image the +paint+ step runs in unless the host names another: Node 22 with +find+.
      PAINT_IMAGE = "node:22-alpine".freeze
      # The step name a legacy template's tag-only step has.
      LEGACY_RELEASE_STEPS = %w[package].freeze
      # The shell functions a template step may call, each with the script in
      # <tt>scripts/</tt> that defines it and is put before the step's commands.
      HELPER_SCRIPTS = { "warp_target" => "pack", "warp_godoc" => "godoc", "warp_cdoc" => "cdoc", "warp_tsdoc" => "tsdoc",
                         "warp_ldoc" => "ldoc", "warp_pdoc" => "pdoc",
                         "warp_gddoc" => "gddoc" }.freeze
      # The kinds that are native programs: built for one system and packed by +warp_target+.
      NATIVE_KIND = /\A(?:cli_)?(?:win|linux|mac)_/
      # The marker key that lists the kinds a software turns off
      # (WarpEngine::Catalog::Software#disabled_kinds): a YAML list, or names separated by
      # commas or spaces (<tt>disable: web win_x64</tt>).
      DISABLE_OPTION = "disable".freeze
      # The pattern each name of the +disable+ marker option must match.
      KIND_FORMAT = /\A[a-z0-9_]{1,32}\z/
      # The accepted values of the +release+ marker option.
      RELEASE_RULES = %w[push tag].freeze
      # The software descriptor at the repository's root.
      METADATA_FILE = "we.metadata.json".freeze
      # Its name before 9.8, still read (with a warning) when METADATA_FILE is missing.
      LEGACY_METADATA_FILE = "metadata.json".freeze
      # The shell command that prints the +version+ of the repository's we.metadata.json
      # (or of the older metadata.json, warning on stderr to rename it).
      METADATA_VERSION = <<~'SH'.chomp.freeze
        { M=we.metadata.json; [ -f "$M" ] || { [ -f metadata.json ] && M=metadata.json && echo "WARNING: rename metadata.json to we.metadata.json" >&2; }; sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$M" 2>/dev/null | head -n 1; }
      SH

      # Returns the adapter key (+:woodpecker+, +:gitlab+) a legacy platform
      # registration's +templates+ Hash is looked up by. Raises
      # NotImplementedError in the base class.
      def self.adapter = raise(NotImplementedError)

      # Creates the renderer.
      #
      # [platforms] the platforms the adapter builds, a Hash of platform name to its
      #             settings (+builder+, +exporter+, +tools+, +web_shell+,
      #             +bundle_id_prefix+, +scm_release+)
      def initialize(platforms: {})
        @platforms = platforms.to_h do |key, spec|
          [ key.to_s, spec.to_h.symbolize_keys ] #: [String, Hash[Symbol, untyped]]
        end
      end

      # The configured platforms: a Hash of String platform name to a Hash of Symbol-keyed settings.
      attr_reader :platforms

      # Renders the pipeline of +platform+ for a repository.
      #
      # [platform]      the platform name from the marker
      # [name]          the software name the release is published under
      # [update_server] the base URL of the catalog the pipeline uploads to
      # [options]       the marker's other keys (#marker_problems lists what is wrong with them);
      #                 +app+ picks the variant of a platform with variants;
      #                 +disable+ (DISABLE_OPTION) the kinds the pipeline leaves
      #                 out (WarpEngine::Platform#without), sent on to the
      #                 publish so the software keeps them off
      #
      # Returns the pipeline YAML String, or +nil+ when the platform name is
      # malformed, not configured, has no template, or has no such +app+. A legacy template that
      # does not render to a YAML mapping is returned as rendered, without the
      # shared steps. Raises Ci::InvalidMarker when an option is not one the
      # platform takes.
      def render(platform:, name:, update_server:, options: {})
        platform_name = platform.to_s
        return nil unless platform_name.match?(PLATFORM_FORMAT)

        spec = @platforms[platform_name]
        options = clean_options(options)
        base = Platform.find(platform_name, app: options["app"])
        return nil if spec.nil? || base.nil?

        problems = marker_problems(base, options)
        raise InvalidMarker, problems if problems.any?

        found = base.without(options[DISABLE_OPTION])

        body = found.legacy? ? legacy_steps(found, spec, name, update_server, options) : platform_steps(found, spec, name, update_server, options)
        return body unless body.is_a?(Array)

        steps, extras = body
        steps = [ version_step(platform_name, spec) ] + steps
        if release_rule(platform_name, options) == "tag"
          steps = steps.map { |step| step.release || RELEASE_STEPS.include?(step.name) ? step.with(on: :tag) : step }
          steps << tag_step(spec)
        end
        steps << release_step(name.to_s, spec) if spec[:scm_release]
        YAML.dump(renderer.render(steps, extras))
      end

      # Returns which builds release +platform+: <tt>"tag"</tt> when the platform
      # demands it (WarpEngine::Platform#release_rule), otherwise the +release+
      # option when it is one of RELEASE_RULES, and <tt>"tag"</tt> by default.
      def release_rule(platform, options)
        return "tag" if Platform.find(platform)&.release_rule == "tag"

        chosen = options.to_h.transform_keys(&:to_s)["release"]
        RELEASE_RULES.include?(chosen) ? chosen : "tag"
      end

      # Returns the marker +options+ as a Hash of Strings, without +platform+
      # and +name+. A YAML list becomes its items joined by spaces, a YAML boolean
      # (<tt>outline: on</tt> reads as +true+) +on+ or +off+; the +disable+ key
      # (DISABLE_OPTION) becomes its kind names joined by commas.
      def clean_options(options)
        cleaned = {} #: Hash[String, String]
        options.to_h.each_with_object(cleaned) do |(key, value), clean|
          key = key.to_s
          next if %w[platform name].include?(key)

          clean[key] = if key == DISABLE_OPTION
            Platform.kind_list(value).join(",")
          elsif value.is_a?(Array)
            value.map(&:to_s).join(" ")
          elsif value == true || value == false
            value ? "on" : "off"
          else
            value.to_s
          end
        end
      end

      # Returns what is wrong with the cleaned marker +options+ for +platform+,
      # one String per problem: a key the platform does not take, a value it
      # does not allow, a kind it cannot turn off. Empty when nothing is.
      def marker_problems(platform, options)
        declared = platform.options.index_by(&:name) # steep:ignore BlockTypeMismatch
        options.filter_map do |key, value|
          if key == DISABLE_OPTION
            unknown = Platform.kind_list(value) - platform.disableable_kinds
            "disable: #{platform.name} cannot turn off #{unknown.join(', ')}" if unknown.any?
          elsif key == "release"
            "release: #{value.inspect} is not one of #{RELEASE_RULES.join(', ')}" unless RELEASE_RULES.include?(value)
          elsif key == "app"
            nil
          elsif (option = declared[key])
            format = option.pattern ? LIST_FORMAT : OPTION_FORMAT
            "#{key}: #{value.inspect} is not a value it takes" unless value.match?(format) && option.allows?(value)
          else
            "#{key}: #{platform.name} has no such option"
          end
        end
      end

      # Returns the native kinds the pipeline of +platform+ builds, as a Hash
      # of kind name to the +warp_target+ arguments <tt>'SUFFIX' MODE</tt>
      # (MODE: required, optional or expected).
      def targets(platform)
        platform.kind_specs.select { |spec| spec.built && spec.name.match?(NATIVE_KIND) }.to_h do |spec|
          mode = if spec.required then "required" elsif spec.optional then "optional" else "expected" end
          [ spec.name, "#{Scripts.quote(spec.upload_suffix)} #{mode}" ] #: [String, String]
        end
      end

      # Returns the release file kinds the pipeline of +platform+ (its variant
      # +app+, blank: the default one) builds (WarpEngine::Platform#built_kinds),
      # or +nil+ when the platform is not configured for this adapter.
      def built_kinds(platform, app: nil)
        platform = platform.to_s
        return nil unless @platforms.key?(platform)

        Platform.find(platform, app: app)&.built_kinds
      end

      # Returns the shell command that prints the source version of +platform+:
      # WarpEngine::Platform#version_source, else METADATA_VERSION.
      def version_source(platform)
        Platform.find(platform)&.version_source.presence || METADATA_VERSION
      end

      # Returns the shell script of the +version+ step (<tt>scripts/version.sh</tt>
      # after the source version and the adapter's branch variables). It checks
      # that a version tag matches the source version (failing the build
      # otherwise), falls back to <tt>dev-<sha></tt> without any version, marks
      # builds off the default branch or from a <tt>dev-</tt> tag as
      # <tt>dev-<version>-<branch></tt>, and writes the result to +.version+.
      def version_script(platform)
        "SOURCE_VERSION=$(#{version_source(platform)})\n" + branch_prelude + Scripts.read("version")
      end

      # Returns the shell script of the +tag+ step, run after a push build
      # (<tt>scripts/tag.sh</tt> with the adapter's SCM functions): a new
      # version gets its <tt>v<version></tt> tag on the SCM, whose pipeline
      # releases it; a version already tagged releases nothing. A dev build moves
      # the branch's <tt>dev-<branch></tt> tag onto its commit, so the dev release
      # follows the branch.
      def tag_script
        branch_prelude + Scripts.read("scm", dir: scripts_dir) + Scripts.read("tag")
      end

      # Returns the shell script of the SCM +release+ step of the software
      # +name+: <tt>scripts/release_files.sh</tt> (which files, title and notes)
      # and the adapter's <tt>scripts/release.sh</tt>.
      def release_script(name)
        Scripts.assign(NAME: name) + Scripts.read("release_files") + Scripts.read("release", dir: scripts_dir)
      end

      private

      def renderer = raise(NotImplementedError)

      def scripts_dir = raise(NotImplementedError)

      def branch_expression = raise(NotImplementedError)

      def default_branch_expression = raise(NotImplementedError)

      def scm_secrets = {}

      def branch_prelude
        %(BRANCH_SOURCE="#{branch_expression}"\nDEFAULT_BRANCH_SOURCE="#{default_branch_expression}"\n)
      end

      def locals(platform, spec, name, update_server, options)
        { name:             name.to_s,
          update_server:    update_server.to_s,
          builder:          spec[:builder],
          exporter:         spec[:exporter],
          tools:            spec[:tools],
          web_shell:        spec[:web_shell],
          bundle_id_prefix: spec[:bundle_id_prefix] || "org.warpengine",
          targets:          targets(platform),
          kinds:            platform.built_kinds,
          options:          options }.merge(platform.definition.ci_variables.to_h.symbolize_keys)
      end

      def evaluate(path, locals)
        ERB.new(path.read, trim_mode: "-").result_with_hash(locals)
      end

      def platform_steps(platform, spec, name, update_server, options)
        template = platform.definition.ci_template.to_s
        path = Pathname.new(template).absolute? ? Pathname.new(template) : TEMPLATES_DIR.join("#{template}.yaml.erb")
        return nil unless path.file?

        document = YAML.safe_load(evaluate(path, locals(platform, spec, name, update_server, options)))
        moving = [ spec[:builder], spec[:exporter] ].compact
        steps = Array(document["steps"]).map { |step| template_step(Step.from_template(step), moving, name.to_s) }
        check_entries = Array(document["check"]) #: Array[untyped]
        checks = check_entries.map(&:to_s).reject(&:empty?)
        steps.unshift(check_step(spec, checks)) if checks.any?
        steps.unshift(paint_step(spec, update_server.to_s)) if spec[:paint] && platform.graphics
        upload = document["upload"].to_h
        [ steps + [ upload_step(platform, spec, name.to_s, update_server.to_s, upload),
                    publish_step(platform, spec, name.to_s, update_server.to_s) ], {} ]
      end

      def template_step(step, moving, name)
        step = step.with(pull: true) if moving.include?(step.image)
        scripts = HELPER_SCRIPTS.filter_map { |call, script| script if step.commands.any? { |command| command.include?(call) } }
        return step if scripts.empty?

        step.with(commands: [ Scripts.assign(NAME: name) + scripts.map { |script| Scripts.read(script) }.join ] + step.commands)
      end

      def check_step(spec, commands)
        image = spec[:builder] || spec[:tools] || "alpine"
        Step.new(name: "check", image: image, pull: image == spec[:builder], commands: commands)
      end

      def paint_step(spec, update_server)
        paint = spec[:paint].to_h.symbolize_keys
        Step.new(name: "paint", image: paint[:image] || PAINT_IMAGE, environment: { "UPDATE_SERVER" => update_server },
                 commands: [ Scripts.assign(PAINT_CLI: paint[:cli]) + Scripts.read("paint") ])
      end

      def legacy_steps(platform, spec, name, update_server, options)
        path = platform.legacy_template(self.class.adapter)
        return nil unless path&.exist?

        config = evaluate(path, locals(platform, spec, name, update_server, options))
        document = YAML.safe_load(config)
        return config unless document.is_a?(Hash)

        steps, extras = renderer.parse(document)
        [ steps.map { |step| LEGACY_RELEASE_STEPS.include?(step.name) ? step.with(release: true) : step }, extras ]
      end

      def helper_commands(spec, packages, script)
        spec[:tools] ? [ script ] : [ "apk add --no-cache #{packages.join(' ')}", script ]
      end

      def version_step(platform, spec)
        Step.new(name: "version", image: spec[:tools] || "alpine", commands: [ version_script(platform) ], artifacts: [ ".version" ])
      end

      def upload_step(platform, spec, name, update_server, upload)
        specs = platform.kind_specs
        metadata = platform.definition.metadata.to_s == "json"
        json = [ ".metadata.json" ]
        none = [] #: Array[String]
        always = specs.select { |spec| spec.built && spec.always }.map { |spec| spec.upload_suffixes.join("|") } + (metadata ? json : none)
        maybe = specs.reject { |spec| spec.built && spec.always }.flat_map(&:upload_suffixes) + (metadata ? none : json)
        inputs = Scripts.assign(NAME: name, ALWAYS: always.join(" "), MAYBE: maybe.join(" "), METADATA: metadata ? "yes" : "")
        script = inputs + "VERSION=$(cat .version)\n" + upload["prepare"].to_s + Scripts.read("notes") + Scripts.read("upload")
        Step.new(name: "upload", image: spec[:tools] || "alpine", environment: { "UPDATE_SERVER" => update_server },
                 secrets: { "UPDATE_SECRET" => "application_token" },
                 commands: helper_commands(spec, %w[curl jq] + Array(upload["packages"]), script))
      end

      def publish_step(platform, spec, name, update_server)
        inputs = { NAME: name, PLATFORM: platform.name }
        app = platform.app
        inputs[:APP] = app if app
        inputs[:DISABLE] = platform.disabled_kinds.join(",") if platform.disabled_kinds.any?
        script = Scripts.assign(**inputs) + Scripts.read("publish")
        Step.new(name: "publish", image: spec[:tools] || "alpine", environment: { "UPDATE_SERVER" => update_server },
                 secrets: { "UPDATE_SECRET" => "application_token" }, commands: helper_commands(spec, %w[curl], script))
      end

      def tag_step(spec)
        Step.new(name: "tag", image: spec[:tools] || "alpine", secrets: scm_secrets, on: :branch,
                 commands: helper_commands(spec, %w[curl], tag_script))
      end

      def release_step(name, spec)
        Step.new(name: "release", image: spec[:tools] || "alpine", secrets: scm_secrets, on: :tag,
                 commands: helper_commands(spec, %w[curl jq], release_script(name)))
      end
    end
  end
end
