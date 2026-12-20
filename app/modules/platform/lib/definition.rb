module WarpEngine
  class Platform
    # One asset kind a platform publishes.
    #
    # [kind]     the WarpEngine::AssetKind
    # [kind]     the WarpEngine::AssetKind
    # [ext]      the extension of a kind without a suffix (<tt>.prg</tt>), or
    #            the alternatives it may have, the preferred first
    #            (<tt>[".prg", ".d64"]</tt>): a release carries one of them
    # [required] a publish fails without it
    # [optional] the build checks do not miss it
    # [built]    the platform's pipeline produces it (else it is a manual upload)
    # [always]   the pipeline always produces it: its upload step fails without it
    class KindSpec < ::Data.define(:kind, :ext, :required, :optional, :built, :always)
      # Returns the kind name.
      def name = kind.name

      # Returns the extensions the kind may have, the preferred first; one
      # +nil+ for a kind with a suffix of its own.
      def extensions
        list = Array(ext).compact_blank #: Array[String]
        list.empty? ? [ nil ] : list
      end

      # Returns the uploaded file name for +versioned+ (<tt>name-version</tt>)
      # with the preferred extension.
      def upload_name(versioned) = upload_names(versioned).first #: String

      # Returns the uploaded file name for +versioned+ with each of the
      # #extensions, the preferred first.
      def upload_names(versioned) = extensions.map { |extension| kind.upload_name(versioned, ext: extension) }

      # Returns the name of the asset in the file container for +versioned+
      # with the preferred extension.
      def asset_name(versioned) = asset_names(versioned).first #: String

      # Returns the asset names for +versioned+ with each of the #extensions.
      def asset_names(versioned) = extensions.map { |extension| kind.asset_name(versioned, ext: extension) }.uniq

      # Returns what follows <tt>name-version</tt> in the upload name, with the
      # preferred extension.
      def upload_suffix = upload_name("")

      # Returns what follows <tt>name-version</tt> in each upload name the
      # kind may have, the preferred first.
      def upload_suffixes = upload_names("")
    end

    # One key the CI marker of a platform may set (<tt>media: d64</tt>).
    #
    # [name]        the key
    # [values]      the values it takes; empty for a key that takes names
    # [description] what it changes, for the developer tools
    # [pattern]     the Regexp every name must match, for a key that takes
    #               names (<tt>programs: GAME GAMEW</tt>) instead of #values
    # [list]        how many names it takes at most (1: a single value)
    # [label]       the short name a form shows for it (<tt>Toolchain</tt>)
    # [group]       the part of the pipeline it changes, one of GROUPS: a
    #               form's section
    class MarkerOption < ::Data.define(:name, :values, :description, :pattern, :list, :label, :group)
      # Returns +true+ when +value+ is one of #values, or, for a key with a
      # #pattern, 1 to #list names (separated by spaces or commas) that all
      # match it.
      def allows?(value)
        return values.include?(value.to_s) unless pattern

        names = value.to_s.split(/[\s,]+/).reject(&:empty?)
        names.size.between?(1, list) && names.all? { |name| name.match?(pattern) }
      end
    end

    # The parts of the pipeline a MarkerOption changes: what is built, what is
    # checked, what is released.
    MarkerOption::GROUPS = %w[build check release].freeze

    # A file or folder a project of the platform holds, for the developer
    # tools to check (Builder#file).
    #
    # [path] the path from the project root; a folder ends in <tt>/</tt>, a
    #        <tt>*</tt> in the last segment matches any name
    # [alternatives] other paths that do as well (the project has one of
    #        them); empty for most files
    # [need] +required+, +recommended+ or +optional+
    # [why]  what it is for, in a sentence
    # [when] the CI marker values that ask for it, by option name: the
    #        marker's value of each option is one of the listed ones (+nil+:
    #        the option is not set); empty for every project
    class ProjectFile < ::Data.define(:path, :alternatives, :need, :why, :when)
      # Returns +true+ when the path names a folder.
      def folder? = path.end_with?("/")

      # Returns the file as a Hash with String keys, for a platform description.
      def to_h = { "path" => path, "alternatives" => alternatives, "folder" => folder?, "need" => need, "why" => why, "when" => self.when }
    end

    # The needs a ProjectFile may have, from the strictest.
    ProjectFile::NEEDS = %w[required recommended optional].freeze

    # The libretro core a platform's releases run on: its +key+ (the core's
    # name, e.g. +vice_x64sc+; the web runtimes load it by that name, and
    # RetroArch as <tt>key_libretro</tt>) and the human +name+.
    class LibretroCore < ::Data.define(:key, :name)
      # Returns the core's file name without the extension, as RetroArch
      # names it (<tt>vice_x64sc_libretro</tt>).
      def file = "#{key}_libretro"
    end

    # Everything the engine knows of a platform, built by a Builder.
    #
    # [name]           the platform name
    # [label]          the human-readable name
    # [kind_specs]     the KindSpec list
    # [metadata]       where a publish reads the software metadata: +:json+
    #                  (<tt>name-version.metadata.json</tt>), +:lua+ (the header
    #                  comments of <tt>name-version.lua</tt>) or a callable taking
    #                  the WarpEngine::Publish::Upload
    # [release_rule]   the CI release rule it forces (<tt>"tag"</tt>), or +nil+
    # [directory_folder]   a callable <tt>(metadata, kind)</tt> returning the folder
    #                  spec of a +folders+ directory, or +nil+
    # [ci_template]    the CI-neutral pipeline template: a builtin name or a path
    # [ci_variables]   extra variables the template sees
    # [version_source] the shell command that prints the version of the source
    # [version_file]   the file that command reads, for the tools that write the
    #                  version (a JSON file with a top-level +version+), or +nil+
    # [web_bindings]   the WebBinding list: the runtimes its releases play in
    # [variants]       the KindSpec list of each variant, by name (see
    #                  Builder#variant), the kinds every variant shares included;
    #                  empty for a platform without variants
    # [default_app]    the variant a software without an +app+ is, or +nil+
    # [app]            the variant this Definition describes (#variant), or +nil+
    # [options]        the MarkerOption list: the keys besides +platform+,
    #                  +name+, +release+ and +app+ the CI marker may set
    # [libretro]       the LibretroCore its releases run on, or +nil+: the one
    #                  place the web runtimes and the store engines take it from
    # [graphics]       the GraphicsReference that turns WarpEngine Paint on for
    #                  the platform, or +nil+ (Paint off)
    # [files]          the ProjectFile list: what a project of the platform
    #                  holds besides the files every project has
    class Definition < ::Data.define(:name, :label, :kind_specs, :metadata, :release_rule, :directory_folder,
                                   :ci_template, :ci_variables, :version_source, :web_bindings,
                                   :version_file, :variants, :default_app, :app, :options, :libretro, :graphics, :files)
      # Builds a Definition; +web_bindings+, +variants+, +options+ and +files+ default
      # to none, +version_file+, +default_app+, +app+, +libretro+ and +graphics+ to +nil+.
      def initialize(web_bindings: [], version_file: nil, variants: {}, default_app: nil, app: nil, options: [], libretro: nil,
                     graphics: nil, files: [], **attributes) = super

      # Returns the variant names, the default first; empty without variants.
      def apps = variants.keys

      # Returns +true+ when the platform has variants.
      def variants? = variants.any?

      # Returns the Definition of the variant +name+ (blank: the default one):
      # its kinds, and +app+ among the CI template variables. A platform
      # without variants returns itself for a blank +name+. Raises
      # ArgumentError for a variant the platform does not have.
      def variant(name)
        chosen = name.to_s.presence || default_app
        return self if chosen.nil? && !variants?
        raise ArgumentError, "platform #{self.name} has no app #{name}" unless variants.key?(chosen)

        with(kind_specs: variants.fetch(chosen), ci_variables: ci_variables.to_h.merge(app: chosen), app: chosen)
      end

      # Returns the names of every kind the platform publishes.
      def expected_kinds = kind_specs.map(&:name)

      # Returns the kinds a release must have.
      def required_kinds = kind_specs.select(&:required).map(&:name)

      # Returns the kinds a release may lack without counting as missing.
      def optional_kinds = kind_specs.select(&:optional).map(&:name)

      # Returns the kinds the platform's pipeline builds.
      def built_kinds = kind_specs.select(&:built).map(&:name)
    end

    # The platform DSL. WarpEngine::Platform.define (the builtin platforms) and
    # WarpEngine::Configuration#register_platform with a block (a host's own)
    # evaluate their block with it:
    #
    #   label "Amiga"
    #   kind :package, ext: ".adf", required: true
    #   kinds :html, :win_x64
    #   kind :mac_arm64, built: false
    #   libretro "puae", name: "PUAE"
    #   web :emulatorjs, core: :libretro
    #   ci template: Rails.root.join("ci/amiga.yaml.erb")
    #   file "main.asm", need: :required, why: "the program ACME assembles"
    #
    # A platform whose software comes in kinds of program that publish
    # different assets declares a #variant for each; the software's +app+
    # picks one (WarpEngine::Platform.for):
    #
    #   variant :cli, default: true do
    #     kind :cli_linux_x64, required: true
    #   end
    #   variant :gui do
    #     kind :linux_x64, required: true
    #   end
    class Builder
      # [name] the platform name
      def initialize(name)
        @name = name.to_s
        @label = @name.titleize
        @kind_specs = []
        @metadata = :json
        @ci = { template: @name, variables: {} }
        @web_bindings = []
        @variants = {}
        @options = []
        @files = []
      end

      # Sets the human-readable name (default: the titleized name).
      def label(value) = @label = value.to_s

      # Adds the asset kind +name+ (a WarpEngine::AssetKinds name).
      #
      # [ext]      the extension, for +package+ and +source+, or a list of
      #            alternatives, the preferred first
      # [required] a publish fails without it (it is then also always built)
      # [optional] the build checks do not miss it
      # [built]    the pipeline builds it (default +true+)
      # [always]   the pipeline always builds it (default: +required+)
      def kind(name, ext: nil, required: false, optional: false, built: true, always: required)
        @kind_specs << KindSpec.new(kind: AssetKinds.fetch(name), ext: ext, required: required,
                                    optional: optional, built: built, always: always)
      end

      # Adds each of +names+ with the defaults of #kind.
      def kinds(*names) = names.flatten.each { |name| kind(name) }

      # Declares the variant +name+: the #kind calls of the block are its own
      # kinds, next to the ones declared outside every variant. The first
      # variant, or the one with <tt>default: true</tt>, is the default.
      # Raises ArgumentError when the variant is declared twice.
      def variant(name, default: false, &block)
        key = name.to_s
        raise ArgumentError, "platform #{@name}: variant #{key} is declared twice" if @variants.key?(key)

        shared = @kind_specs
        begin
          @kind_specs = []
          instance_eval(&block)
          @variants[key] = @kind_specs
          @default_app = key if default || @default_app.nil?
        ensure
          @kind_specs = shared
        end
      end

      # Declares the CI marker key +name+ taking one of +values+, or with
      # +pattern+ up to +list+ names matching it; a marker with any other
      # value is refused. +description+ tells the developer tools what it
      # changes, +label+ is the short name a form shows (the key when missing),
      # +group+ the part of the pipeline it changes (MarkerOption::GROUPS).
      def option(name, description:, values: [], pattern: nil, list: 1, label: nil, group: :build)
        @options << MarkerOption.new(name: name.to_s, values: Array(values).map(&:to_s).freeze, description: description.to_s,
                                     pattern: pattern, list: list, label: (label || name).to_s, group: group.to_s)
      end

      # Declares the file or folder +path+ a project of the platform holds
      # (ProjectFile); a list of paths declares the first with the others as
      # its alternatives, the project having one of them. +need+ is +:required+, +:recommended+ or +:optional+,
      # +why+ what it is for, +when+ the marker values that ask for it, by
      # option name (+nil+ in the list: the option is not set). Raises
      # ArgumentError for an unknown need or a path declared twice.
      def file(path, why:, need: :required, **condition)
        raise ArgumentError, "platform #{@name}: file #{path} takes only when:, not #{(condition.keys - [ :when ]).join(', ')}" if (condition.keys - [ :when ]).any?

        first, *others = Array(path).map(&:to_s)
        spec = ProjectFile.new(path: first.to_s, alternatives: others.freeze, need: need.to_s, why: why.to_s, when: normalize_when(condition.fetch(:when, nil)))
        raise ArgumentError, "platform #{@name}: file #{path} needs one of #{ProjectFile::NEEDS.join(', ')}" unless ProjectFile::NEEDS.include?(spec.need)
        raise ArgumentError, "platform #{@name}: file #{path} is declared twice" if @files.any? { |other| other.path == spec.path && other.when == spec.when }

        @files << spec
      end

      # Turns WarpEngine Paint on for the platform with the graphics profile
      # +name+ (WarpEngine::Platform.graphics); +meta+ is the animation data
      # its exports add (<tt>:aseprite_json</tt>, <tt>:godot_tres</tt>,
      # <tt>:love_lua</tt>). Without this line the platform has no Paint.
      def graphics(name, meta: nil) = @graphics = GraphicsReference.new(name: name.to_s, meta: meta&.to_s)

      # Sets where the metadata is read: +:json+ (default), +:lua+ or a callable.
      def metadata(reader) = @metadata = reader

      # Forces the CI release rule (<tt>:tag</tt>).
      def release_rule(value) = @release_rule = value.to_s

      # Sets the callable that reads a +folders+ directory's folder spec from the
      # release metadata.
      def directory_folder(callable) = @directory_folder = callable

      # Sets the libretro core the platform's releases run on (LibretroCore):
      # +key+ the core's name, +name+ the human one. A #web binding takes it
      # with <tt>core: :libretro</tt>, the store engines from the platform.
      def libretro(key, name:) = @libretro = LibretroCore.new(key: key.to_s, name: name.to_s)

      # Binds the platform to the runtime +runtime+ (see WebBinding): its
      # releases play in it on the web. Call it again for more runtimes; the
      # first binding, or the one with <tt>default: true</tt>, is the default.
      #
      # [as]       the binding key, needed when two bindings use one runtime
      # [payload]  the asset kind the runtime plays (default +:package+)
      # [default]  makes this the default binding
      # [isolated] serves the page cross-origin isolated
      # [params]   the runtime parameters; <tt>core: :libretro</tt> is the
      #            core #libretro set
      #
      # Raises ArgumentError when the key is taken, or for <tt>core: :libretro</tt>
      # before #libretro.
      def web(runtime, **options)
        if options[:core] == :libretro
          core = @libretro
          raise ArgumentError, "platform #{@name}: web binding names core: :libretro before libretro" if core.nil?

          options = options.merge(core: core.key)
        end
        binding = WebBinding.build(runtime, **options)
        raise ArgumentError, "platform #{@name}: web binding #{binding.key} is declared twice" if @web_bindings.any? { |other| other.key == binding.key }

        @web_bindings << binding
      end

      # Sets the shell command that prints the version of the source, and the
      # +file+ it reads when that is a JSON file with a top-level +version+ (so
      # a tool releasing the software knows where to write the new version).
      def version_source(command, file: nil)
        @version_source = command.to_s
        @version_file = file&.to_s
      end

      # Sets the pipeline: the CI-neutral +template+ (a builtin name or a path;
      # default the platform name) and extra template +variables+.
      def ci(template: nil, **variables)
        @ci[:template] = template if template
        @ci[:variables] = variables
      end

      # Returns the Definition; with variants it describes the default one.
      # Raises ArgumentError when a #file asks for an option the platform does
      # not declare.
      def build
        check_files
        variants = @variants.transform_values { |specs| (@kind_specs + specs).freeze }
        variants = variants.slice(@default_app).merge(variants).freeze #: Hash[String, Array[KindSpec]]
        base = Definition.new(name: @name, label: @label, kind_specs: @kind_specs.freeze, metadata: @metadata,
                              release_rule: @release_rule, directory_folder: @directory_folder, ci_template: @ci[:template],
                              ci_variables: @ci[:variables], version_source: @version_source, version_file: @version_file,
                              web_bindings: Platform.with_default(@web_bindings).freeze, variants: variants,
                              default_app: @default_app, options: @options.freeze, libretro: @libretro, graphics: @graphics,
                              files: @files.freeze)
        base.variants? ? base.variant(nil) : base
      end

      private

      def normalize_when(value)
        value.to_h.to_h do |option, values|
          [ option.to_s, Array(values).map { |item| item&.to_s }.freeze ] #: [String, Array[String?]]
        end.freeze
      end

      def check_files
        known = @options.map(&:name)
        @files.each do |spec|
          unknown = spec.when.keys - known
          raise ArgumentError, "platform #{@name}: file #{spec.path} asks for the undeclared option #{unknown.join(', ')}" if unknown.any?
        end
      end
    end
  end
end
