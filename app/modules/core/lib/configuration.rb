module WarpEngine
  # The engine's settings, held once per process in WarpEngine.config and
  # written by WarpEngine.configure (directly or through
  # WarpEngine::Configuration::DSL). Every attribute has a working default.
  class Configuration
    # The plain settings, each readable and writable:
    #
    # [site_url]                      base URL of the host site; the admin links a software to its public page
    #                                 from here (default +nil+: no link)
    # [file_container_path]           directory the build artifacts live under (default
    #                                 <tt>ENV["FILE_CONTAINER_PATH"]</tt> or <tt>/softwares</tt>)
    # [update_secret]                 shared secret for the <tt>/build/*</tt> endpoints (default
    #                                 <tt>ENV["UPDATE_SECRET"]</tt>; +nil+ rejects every request)
    # [application_token_source]      +:env+ (the shared secret) or +:database+ (WarpEngine::Access::ApplicationToken
    #                                 records) as the <tt>/build/*</tt> authentication (default +:env+)
    # [application_token_owner_class] class name of the owner every database application token belongs to
    # [max_upload_size]               upload size cap in bytes (default 500 MB)
    # [enforce_software_ownership]    when +true+, a database token may only upload or publish softwares of its
    #                                 own owner (default +false+)
    # [ci_adapter]                    the CI adapter: +:woodpecker+ (default, from ENV), +:gitlab+, +:none+ or
    #                                 an adapter object (see WarpEngine::Ci.adapter)
    # [image_class_name]              class name of the host's image model (default <tt>"Image"</tt>)
    # [image_adapter]                 the image adapter; +nil+ uses WarpEngine::Catalog::Images::HostModel
    # [storage_adapter]               the storage adapter: +:local+ (default) or an adapter object
    # [access_policy]                 the access policy: +:open+ (default) or a policy object
    # [access_token_owner_class]      class name of the client sign-in subject; +nil+ (default) disables sign-in
    # [subject_resolver]              callable taking the request and returning the session subject, or +nil+
    # [identity_verification_url]     the page a user approves a device code on
    # [tool_verification_url]         the page an administrator approves a tool's
    #                                 device code on (default: the admin's tool sign-in)
    # [device_code_ttl]               device code lifetime in seconds (default 600)
    # [device_code_interval]          minimum polling interval for device codes in seconds (default 5)
    # [ignored_user_agents]           user agent patterns (strings with <tt>*</tt> wildcards or regexps) the
    #                                 download statistics leave out (default empty)
    # [catalog_page_size]             catalog page size when the client names none (default 48)
    # [catalog_max_page_size]         the largest catalog page a client may ask for (default 200)
    # [sys_info_live_checks]          whether the SysInfo page may call the CI server (default +true+; +false+
    #                                 turns the live checks off for good)
    # [dev_release_ttl_days]          a development build not updated for this many days is removed by
    #                                 WarpEngine::Publish::DevReleasePruneJob (default 30)
    # [dev_release_keep_branches]     the branches whose newest development build is never removed for its
    #                                 age, e.g. <tt>%w[develop]</tt> (default empty)
    # [additional_resources]          the WarpEngine::Feeds::AdditionalResource list (default empty)
    # [feeds]                       the feed definitions, directories among them, as hashes with +key+,
    #                                 +type+ and the type's options (see WarpEngine::Feeds; default empty)
    # [feed_types]                  the feed types the host registered: a Hash of type name to class name
    #                                 (default empty)
    # [singleton_feeds]             the +feed+ lines of the feeds that exist once (WarpEngine::Feeds::SINGLETONS):
    #                                 a Hash of type name to <tt>{ key:, options: }</tt> (default empty)
    # [deprecations]                  the deprecation warnings the configuration gave, logged after boot
    #                                 (default empty)
    # [blocked_domains]               domains the public receiving feeds refuse, their subdomains too
    #                                 (WarpEngine::Feeds::Inbound; default empty)
    # [store_name]                    the display name of this catalog in the store registry (default +nil+:
    #                                 the host name of its address)
    # [sync_transports]               the sync transports the host registered: a Hash of key to class name
    #                                 (see WarpEngine::Feeds::Sync::Transports; default empty)
    # [store_registry]                what <tt>GET /api/stores</tt> lists: +:own+ (default, this catalog alone), an
    #                                 Array of +name+/+catalog_url+ Hashes and +:own+, +:none+, or an adapter
    #                                 object (see WarpEngine::Clients::StoreRegistry)
    # [profile]                       what kind of engine this is, told to the developer tools by
    #                                 <tt>GET /.well-known/warp-engine</tt>: +:server+ (default, a catalog people
    #                                 sign in to) or +:local+ (one developer's machine, signed in with a token file)
    # [sync_target]                   the address of the engine this one means to sync to, told to the developer
    #                                 tools so they can offer the pairing; +nil+ (default) for none
    attr_accessor :site_url,
                  :file_container_path,
                  :update_secret,
                  :application_token_source,
                  :application_token_owner_class,
                  :max_upload_size,
                  :enforce_software_ownership,
                  :ci_adapter,
                  :image_class_name,
                  :image_adapter,
                  :storage_adapter,
                  :access_policy,
                  :access_token_owner_class,
                  :subject_resolver,
                  :identity_verification_url,
                  :tool_verification_url,
                  :device_code_ttl,
                  :device_code_interval,
                  :ignored_user_agents,
                  :catalog_page_size,
                  :catalog_max_page_size,
                  :sys_info_live_checks,
                  :dev_release_ttl_days,
                  :dev_release_keep_branches,
                  :additional_resources,
                  :feeds,
                  :feed_types,
                  :singleton_feeds,
                  :deprecations,
                  :blocked_domains,
                  :store_name,
                  :store_registry,
                  :sync_transports,
                  :sync_target

    # The profile, +:server+ or +:local+ (see PROFILES); the writer refuses anything else.
    attr_reader :profile

    # The values #profile may take.
    PROFILES = %i[server local].freeze

    # Replaces the WarpEngine::Admin::Api::Configuration returned by #admin_api.
    attr_writer :admin_api

    # Replaces the WarpEngine::Feeds::Sync::Configuration returned by #sync.
    attr_writer :sync

    # Replaces the WarpEngine::Local::Configuration returned by #local.
    attr_writer :local

    # Replaces the WarpEngine::Feeds::Forks::Configuration returned by #forks.
    attr_writer :forks

    # Replaces the WarpEngine::Feeds::ActivityPub::Configuration returned by #activity_pub.
    attr_writer :activity_pub

    # Replaces the WarpEngine::Feeds::Indie2go::Configuration returned by #indie2go.
    attr_writer :indie2go

    # The registered non-builtin platforms: a Hash of name to
    # WarpEngine::Platform::Registration, filled by #register_platform.
    attr_reader :platforms

    # The runtimes the host registered: a Hash of name to
    # WarpEngine::Platform::Runtime::Definition, filled by #register_runtime.
    attr_reader :runtimes

    # The runtime versions the host chose: a Hash of runtime name to version,
    # filled by #runtime. A runtime without an entry uses its newest version.
    attr_reader :runtime_versions

    # The host's changes to the platforms' web bindings: a Hash of platform
    # name to a list of option Hashes, filled by #platform_web.
    attr_reader :platform_web_changes

    # The host's tooling of the platforms for the developer tools: a Hash of
    # platform name to a Hash of values, filled by #platform_tooling.
    attr_reader :platform_toolings

    # The SCM the engine creates repositories on: a Hash with +type+ and the
    # adapter's options, set by #scm; +nil+ for none.
    attr_reader :scm_settings

    # The named tags: a Hash of tag key to WarpEngine::Catalog::Tags::Tag in
    # declaration order, the builtin +status+ and +category+ first (declared by
    # #initialize, a host may replace or remove them), then what the host
    # declared with #tag.
    attr_reader :tags

    # The audience rules declared in code: a Hash of audience key
    # (WarpEngine::Catalog::Audiences::KEYS) to WarpEngine::Catalog::TagRule,
    # set by #audience; an audience not in it has the engine's default
    # (WarpEngine::Catalog::Audiences.default_rule); WarpEngine::Catalog::Audiences.rule
    # answers the rule in force. Only the initializer sets them.
    attr_reader :audiences

    # The store engines' own listing rules: a Hash of WarpEngine::Clients key to
    # WarpEngine::Catalog::TagRule, set by #client_rule; an engine not in it lists
    # what the +clients+ audience lets through.
    attr_reader :client_rules

    # The base URLs of the stores somewhere else the softwares may have a page
    # in (default empty; WarpEngine::Catalog::ExternalStores).
    attr_reader :external_stores

    # The names of the #external_stores that were given one: a Hash of base URL
    # to name (WarpEngine::Catalog::ExternalStores.name_of).
    attr_reader :external_store_names

    # Sets #external_stores and #external_store_names from +base_urls+: base
    # URLs, and Hashes of base URL to the store's name. The slash at the end of
    # an address is dropped. Raises ArgumentError for one that is no http(s) address.
    def external_stores=(base_urls)
      pairs = [ base_urls ].flatten.flat_map { |entry| entry.is_a?(Hash) ? entry.to_a : [ [ entry, nil ] ] }
      names = {} #: Hash[String, String]
      pairs.each do |base_url, name|
        raise ArgumentError, "external store #{base_url.inspect} is not an http(s) address" unless base_url.to_s.match?(Catalog::ExternalStores::ADDRESS)

        names[base_url.to_s.chomp("/")] = name.to_s
      end
      @external_stores = names.keys
      @external_store_names = names.reject { |_base_url, name| name.empty? }
    end

    # The languages of the catalog's words (the texts of #tag) and of the admin,
    # as codes, the default first; <tt>["en"]</tt> by default.
    attr_reader :locales

    # Sets #locales from +codes+ (<tt>%w[en hu]</tt>), the default language
    # first. Call it before #tag, which refuses a text in another language.
    # Raises ArgumentError for an empty list or a malformed code.
    def locales=(codes)
      @locales = Languages.checked(Array(codes))
    end

    # Creates a configuration with every setting at its default.
    def initialize
      @site_url                      = nil
      @file_container_path           = ENV.fetch("FILE_CONTAINER_PATH", "/softwares")
      @update_secret                 = ENV["UPDATE_SECRET"]
      @application_token_source      = :env
      @application_token_owner_class = nil
      @max_upload_size               = 500 * 1024 * 1024
      @enforce_software_ownership    = false
      @ci_adapter                    = :woodpecker
      @image_class_name              = "Image"
      @image_adapter                 = nil
      @storage_adapter               = :local
      @access_policy                 = :open
      @access_token_owner_class      = nil
      @subject_resolver              = nil
      @identity_verification_url     = nil
      @tool_verification_url         = nil
      @device_code_ttl               = 600
      @device_code_interval          = 5
      @ignored_user_agents           = []
      @catalog_page_size             = 48
      @catalog_max_page_size         = 200
      @sys_info_live_checks          = true
      @dev_release_ttl_days          = 30
      @dev_release_keep_branches     = []
      @additional_resources          = []
      @feeds                       = []
      @feed_types                  = {}
      @singleton_feeds               = {}
      @deprecations                  = []
      @blocked_domains               = []
      @store_name                    = nil
      @store_registry                = :own
      @sync_transports               = {}
      @profile                       = :server
      @sync_target                   = nil
      @platforms                     = {}
      @runtimes                      = {}
      @runtime_versions              = {}
      @platform_web_changes          = {}
      @platform_toolings             = {}
      @scm_settings                = nil
      @tags                          = {}
      @audiences                     = {}
      @client_rules                  = {}
      @external_stores               = []
      @external_store_names          = {}
      @locales                       = Languages::SHIPPED.first(1)
      declare_builtin_tags
    end

    # Registers (or replaces) a platform the engine does not ship. With a block,
    # the block is the WarpEngine::Platform::Builder DSL, the same the builtin
    # platforms are declared with:
    #
    #   config.register_platform "amiga" do
    #     label "Amiga"
    #     kind :package, ext: ".adf", required: true
    #     ci template: Rails.root.join("ci/amiga.yaml.erb")
    #   end
    #
    # Without a block (deprecated, the pre-1.12 form) +service+ names a class
    # built from WarpEngine::Publish::Updatable.
    #
    # [name]           the platform name; must match WarpEngine::Platform::FORMAT
    # [service]        legacy: class (or class name) of the platform service
    # [built_kinds]    legacy: the asset kinds the platform's CI pipeline builds
    # [templates]      legacy: CI pipeline templates as a Hash of adapter name to template path
    # [version_source] shell command printing the source version in CI, or +nil+ for the default
    #
    # Returns the stored WarpEngine::Platform::Definition (or legacy
    # WarpEngine::Platform::Registration). Raises ArgumentError when the name is
    # malformed, or when neither a block nor a +service+ is given.
    def register_platform(name, service: nil, built_kinds: [], templates: {}, version_source: nil, &block)
      name = name.to_s
      raise ArgumentError, "platform name #{name.inspect} must match #{Platform::FORMAT.inspect}" unless name.match?(Platform::FORMAT)
      raise ArgumentError, "register_platform #{name.inspect} needs a block (or a legacy service:)" unless block || service

      @platforms[name] = block ? platform_definition(name, version_source, &block) : Platform::Registration.new(
        name:           name,
        service:        service.to_s,
        built_kinds:    Array(built_kinds).map(&:to_s),
        templates:      legacy_templates(templates),
        version_source: version_source&.to_s
      )
    end

    # Registers (or replaces) a runtime the engine does not ship; the block is
    # the WarpEngine::Platform::Runtime::Builder DSL:
    #
    #   config.register_runtime "ruffle" do
    #     label "Ruffle"
    #     source :upload
    #     files "ruffle.js", "*.wasm"
    #     template Rails.root.join("runtimes/ruffle.html")
    #   end
    #
    # Returns the WarpEngine::Platform::Runtime::Definition. Raises ArgumentError for a
    # malformed name or definition.
    def register_runtime(name, &block)
      builder = Platform::Runtime::Builder.new(name)
      builder.instance_eval(&block) if block
      @runtimes[name.to_s] = builder.build
    end

    # Chooses the version +version+ of the runtime +name+ for the new
    # releases; see WarpEngine::Platform::Runtime#chosen_version. Returns the version.
    def runtime(name, version:)
      @runtime_versions[name.to_s] = version.to_s
    end

    # Changes the web bindings of the platform +platform+: a binding keyed
    # +as+ (default: +runtime+) that exists gets the +options+ merged in (a
    # WarpEngine::Platform::WebBinding attribute or a runtime parameter),
    # otherwise a new binding to +runtime+ is added. Calling it again for
    # the same key replaces the earlier change.
    #
    #   config.platform_web :c64, :emulatorjs, as: :fast, core: "vice_x64"   # adds a binding
    #   config.platform_web :c64, :fast, default: true                       # makes it the default
    #   config.platform_web :c64, :emulatorjs, enabled: false                # switches one off
    #
    # Returns the platform's change list.
    def platform_web(platform, runtime, **options)
      change = { runtime: runtime.to_s, **options }
      key = (change[:as] || change[:runtime]).to_s
      list = @platform_web_changes.fetch(platform.to_s, []).reject { |other| (other[:as] || other[:runtime]).to_s == key }
      @platform_web_changes[platform.to_s] = list + [ change ]
    end

    # Sets what the developer tools get to know of the platform +platform+
    # besides its definition: free-form +values+ the host chooses (where the
    # project template is, a demo, documentation links), served by
    # <tt>GET /build/platforms</tt> under +tooling+. Calling it again merges
    # into the earlier values.
    #
    #   config.platform_tooling :c64, template: "https://git.example/build/c64-tools",
    #                                 docs: "https://wiki.example/c64"
    #
    # Returns the platform's tooling Hash.
    def platform_tooling(platform, **values)
      none = {} #: Hash[Symbol, untyped]
      @platform_toolings[platform.to_s] = @platform_toolings.fetch(platform.to_s, none).merge(values)
    end

    # Chooses the SCM new softwares get their repository on
    # (WarpEngine::Publish::ScaffoldService): +type+ (+:gitea+, which Forgejo answers
    # too) and the adapter's options (see WarpEngine::Ci::Scm::Gitea).
    #
    #   config.scm :gitea, url: "https://git.example", token: ENV["GITEA_TOKEN"], owner: "games"
    #
    # Returns the settings Hash.
    def scm(type, **options)
      @scm_settings = { type: type.to_s, **options }
    end

    # Declares (or replaces) the named tag +key+ (see WarpEngine::Catalog::Tags):
    # its +label+, an optional +description+, and in the block its values, each
    # with WarpEngine::Catalog::Tags::Builder#value. A software carries at most
    # one value of a tag.
    #
    #   config.tag :content, label: "Content" do
    #     value :ai_generated, label: "AI-generated content", badge_label: "AI-generated", abbr: "AI"
    #     value :handwritten,  label: "Handwritten content",  badge_label: "Handmade",     abbr: "HAND"
    #   end
    #
    # A text (+label+, +description+, a value's +label+ and +badge_label+) is a
    # String, in the default language, or a Hash of language to text for the
    # languages of #locales: <tt>label: { en: "Origin", hu: "Eredet" }</tt>. A
    # language left out reads the default one.
    #
    # [required] a software cannot be saved without a value (default +false+;
    #            the engine's own +status+ is required)
    # [default]  the value key a new software gets when it names none, or +nil+
    # [internal] the tag is the host's own business (which partner store a
    #            title goes to, say): the admin, the publish metadata and the
    #            feeds' tag rules see it, the catalog API, its filters and the
    #            public feeds do not (default +false+)
    #
    # A tag of a builtin key (+status+, +category+) replaces the engine's
    # declaration in its place; #remove_tag takes one away.
    #
    # Returns the WarpEngine::Catalog::Tags::Tag. Raises ArgumentError for a
    # malformed key, a text too long, a tag without values or a +default+
    # that is not one of its values.
    def tag(key, label:, description: nil, required: false, default: nil, internal: false, &block)
      key = Catalog::Tags.checked_key(key, "tag")
      builder = Catalog::Tags::Builder.new(key, locales)
      builder.instance_eval(&block) if block
      raise ArgumentError, "the tag #{key} has no values" if builder.values.empty?

      default = default&.to_s
      raise ArgumentError, "the default of #{key} (#{default}) is not one of its values" if default && builder.values.none? { |value| value.key == default }

      existing = @tags[key]
      position = existing ? existing.position : @tags.size + 1
      labels = LocalizedText.build(label, "the label of #{key}", locales) || LocalizedText.new(texts: { locales.first.to_s => key })
      descriptions = LocalizedText.build(description, "the description of #{key}", locales)
      @tags[key] = Catalog::Tags::Tag.new(key: key, labels: labels, descriptions: descriptions, position: position,
                                          values: builder.values.freeze, required: required == true, default: default,
                                          internal: internal == true)
    end

    # Removes the named tag +key+, a builtin one (+status+, +category+)
    # included: a catalog without a status or a category. The rows of its
    # values stay in the database but are served nowhere (see
    # <tt>rake warp_engine:tags:check</tt>). Returns the removed
    # WarpEngine::Catalog::Tags::Tag, or +nil+.
    #
    #   config.remove_tag :category
    def remove_tag(key)
      removed = @tags.delete(key.to_s)
      @tags.each_value.with_index(1) { |tag, position| @tags[tag.key] = tag.with(position: position) }
      removed
    end

    # Declares (or replaces) the rule of the audience +key+ (one of
    # WarpEngine::Catalog::Audiences::KEYS): which softwares it lets through,
    # as WarpEngine::Catalog::TagRule +allow+ and +deny+ lists of
    # <tt>tag:value</tt> entries. +public+ gates the public feeds, +clients+
    # the default list of the store engines and the vocabulary's
    # +defaultVisible+. The engine's default denies <tt>status:development</tt>
    # (while the catalog has that status).
    #
    #   config.audience :public, deny: %w[status:demo]
    #
    # Returns the WarpEngine::Catalog::TagRule. Raises ArgumentError for
    # another key or a malformed entry.
    def audience(key, allow: [], deny: [])
      key = key.to_s
      raise ArgumentError, "audience must be one of #{Catalog::Audiences::KEYS.join(', ')}, not #{key.inspect}" unless Catalog::Audiences::KEYS.include?(key)

      @audiences[key] = Catalog::TagRule.build(allow: allow, deny: deny)
    end

    # Declares (or replaces) the listing rule of the store engine +key+ (a
    # WarpEngine::Clients key): the softwares it lists, as WarpEngine::Catalog::TagRule
    # +allow+ and +deny+ lists of <tt>tag:value</tt> entries, in place of the
    # +clients+ audience.
    #
    #   config.client_rule :batocera, allow: %w[status:released status:archived]
    #
    # Returns the WarpEngine::Catalog::TagRule. Raises ArgumentError for a key
    # that is no store engine or a malformed entry.
    def client_rule(key, allow: [], deny: [])
      key = key.to_s
      raise ArgumentError, "client_rule takes a store engine (#{Clients.keys.join(', ')}), not #{key.inspect}" unless Clients.keys.include?(key)

      @client_rules[key] = Catalog::TagRule.build(allow: allow, deny: deny)
    end

    # Sets #profile. Raises ArgumentError for a value not in PROFILES.
    def profile=(value)
      profile = value.to_s.to_sym
      raise ArgumentError, "profile must be one of #{PROFILES.join(', ')}, not #{value.inspect}" unless PROFILES.include?(profile)

      @profile = profile
    end

    # Returns whether #profile is +:local+.
    def local? = profile == :local

    # Returns the WarpEngine::Admin::Api::Configuration, creating it with its
    # defaults on first use.
    def admin_api
      @admin_api ||= Admin::Api::Configuration.new
    end

    # Returns the WarpEngine::Access::Control: the roles and what they may do.
    # Off until the host has an +access_control+ block.
    def access_control
      @access_control ||= Access::Control.new
    end

    # Replaces the WarpEngine::Access::Control returned by #access_control.
    attr_writer :access_control

    # Returns the WarpEngine::Feeds::Sync::Configuration, creating it with its
    # defaults on first use.
    def sync
      @sync ||= Feeds::Sync::Configuration.new
    end

    # Returns the WarpEngine::Local::Configuration, creating it with its
    # defaults on first use.
    def local
      @local ||= Local::Configuration.new
    end

    # Returns the WarpEngine::Feeds::Forks::Configuration, creating it with its
    # defaults on first use.
    def forks
      @forks ||= Feeds::Forks::Configuration.new
    end

    # Returns the WarpEngine::Feeds::ActivityPub::Configuration, creating it with its
    # defaults on first use.
    def activity_pub
      @activity_pub ||= Feeds::ActivityPub::Configuration.new
    end

    # Returns the WarpEngine::Feeds::Indie2go::Configuration, creating it with its
    # defaults on first use.
    def indie2go
      @indie2go ||= Feeds::Indie2go::Configuration.new
    end

    # Returns +true+ when the user agent string +ua+ matches one of
    # #ignored_user_agents (wildcard strings match case-insensitively and in
    # full); +false+ for a blank +ua+.
    def ignored_user_agent?(ua)
      return false if ua.blank?

      patterns = @_ignored_ua_patterns ||= Array(@ignored_user_agents).map do |pattern|
        pattern.is_a?(Regexp) ? pattern : Regexp.new("\\A#{Regexp.escape(pattern).gsub("\\*", ".*")}\\z", Regexp::IGNORECASE)
      end

      patterns.any? { |re| re.match?(ua) }
    end

    # Sets the ignored user agent patterns and drops the compiled pattern cache.
    def ignored_user_agents=(value)
      @ignored_user_agents = value
      @_ignored_ua_patterns = nil
    end

    private

    def declare_builtin_tags
      in_shipped_languages do
        tag :status, label: { en: "Status", hu: "Állapot" }, description: { en: "Where the software is in its life", hu: "Hol tart a szoftver az életében" }, required: true, default: :development do
          value :released,    label: { en: "Released", hu: "Kiadott" },       abbr: "REL",  badge: "released"
          value :demo,        label: { en: "Demo", hu: "Demó" },           abbr: "DEMO", badge: "demo"
          value :development, label: { en: "In development", hu: "Fejlesztés alatt" }, badge_label: { en: "Development", hu: "Fejlesztés" }, abbr: "DEV", badge: "development"
          value :archived,    label: { en: "Archived", hu: "Archivált" },       abbr: "ARCH"
        end
        tag :category, label: { en: "Category", hu: "Kategória" }, description: { en: "What kind of software it is", hu: "Milyen fajta szoftver" } do
          value :game, label: { en: "Game", hu: "Játék" }, abbr: "GAME"
          value :tool, label: { en: "Tool", hu: "Eszköz" }, abbr: "TOOL"
          value :app,  label: { en: "App", hu: "Alkalmazás" },  abbr: "APP"
        end
      end
    end

    def in_shipped_languages
      catalog_locales = @locales
      @locales = Languages::SHIPPED
      begin
        yield
      ensure
        @locales = catalog_locales
      end
    end

    def legacy_templates(templates)
      templates.to_h.to_h do |adapter, path|
        [ adapter.to_sym, Pathname.new(path.to_s) ] #: [Symbol, Pathname]
      end
    end

    def platform_definition(name, version_source, &block)
      builder = Platform::Builder.new(name)
      builder.version_source(version_source) if version_source
      builder.instance_eval(&block)
      builder.build
    end
  end
end
