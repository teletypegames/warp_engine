module WarpEngine
  class Configuration
    # The block form of WarpEngine.configure: <tt>WarpEngine.configure do ... end</tt>
    # without a block parameter runs here. Every call writes the same settings
    # the <tt>c.setting = value</tt> form does, so the rest of the engine reads one
    # Configuration either way. The collections (feeds, extras, platforms,
    # ignored user agents) are keyed, so a block that runs again on a reload
    # replaces its entries instead of adding them twice.
    class DSL
      # The settings that map one to one onto a WarpEngine::Configuration
      # writer; each gets a DSL method of the same name taking the value.
      SETTINGS = %i[site_url file_container_path update_secret max_upload_size enforce_software_ownership
                    image_adapter access_policy access_token_owner_class identity_verification_url tool_verification_url
                    device_code_ttl device_code_interval catalog_page_size catalog_max_page_size
                    sys_info_live_checks dev_release_ttl_days dev_release_keep_branches store_name store_registry
                    profile sync_target].freeze

      # Evaluates +block+ against a new DSL writing into +config+ and returns
      # +config+.
      def self.apply(config, &block)
        new(config).instance_eval(&block)
        config
      end

      # Creates a DSL writing into the WarpEngine::Configuration +config+.
      def initialize(config)
        @config = config
      end

      SETTINGS.each do |name|
        define_method(name) do |value|
          # @type self: DSL
          @config.public_send(:"#{name}=", value)
        end
      end

      # Sets the <tt>/build/*</tt> authentication source.
      #
      # [from]  +:env+ (the shared update secret) or +:database+ (application tokens)
      # [owner] class name of the owner database tokens belong to
      def application_tokens(from:, owner: nil)
        @config.application_token_source      = from
        @config.application_token_owner_class = owner&.to_s
      end

      # Sets the languages of the catalog's words and of the admin, the default
      # first; see WarpEngine::Configuration#locales.
      #
      #   locales :en, :hu
      def locales(*codes) = @config.locales = codes

      # Sets the class name of the host's image model.
      def image_class(name) = @config.image_class_name = name.to_s

      # Sets the storage adapter: +:local+ or an adapter object (see WarpEngine::Storage).
      def storage(adapter) = @config.storage_adapter = adapter

      # Sets the callable (or the block) that takes a request and returns the
      # subject of its session, for callers without a bearer token.
      def subject_resolver(callable = nil, &block)
        resolver = callable || block #: (Object & _SubjectResolver)?
        @config.subject_resolver = resolver
      end

      # Adds user agent patterns the download statistics leave out; strings may
      # use <tt>*</tt> as a wildcard. Duplicates are dropped.
      def ignore_user_agents(*patterns)
        @config.ignored_user_agents = (Array(@config.ignored_user_agents) + patterns.flatten).uniq
      end

      # Defines a directory (a feed of the type +directory+, see
      # WarpEngine::Feeds::Directory for the options) for +platform+, under
      # +key+ (the platform name by default). A feed with the same key is
      # replaced.
      #
      #   directory :c64, kind: "package", path: "directories/C64", extension: ".PRG"
      #   directory :dos, key: :apps, kinds: %w[package win_x86], layout: "folders", path: "directories/APPS"
      def directory(platform, key: platform, **options)
        feed(key, type: :directory, platform: platform.to_s, **options)
      end

      # Defines a feed under +key+ of the type +type+ (see WarpEngine::Feeds),
      # its options as keywords. A feed with the same key is replaced.
      #
      # For a feed that exists once (+sync+, +forks+, +activity_pub+; see
      # WarpEngine::Feeds::SINGLETONS) the line names its key and its
      # options (+origins+), and +block+ is evaluated on its settings with
      # the type's settings DSL (SyncDSL, ForksDSL, ActivityPubDSL).
      #
      #   feed :assembly64, type: :assembly64, platforms: %w[c64], hosts: %w[a64.example.org]
      #   feed :sync, type: :sync do
      #     outbound { enabled true }
      #   end
      #   feed :fediverse, type: :activity_pub, origins: %w[ci] do
      #     enabled true
      #   end
      def feed(key, type:, **options, &block)
        return singleton_feed(key, type.to_s, options, &block) if Feeds::SINGLETONS.key?(type.to_s)

        definition = { key: key.to_s, type: type.to_s, **options }
        @config.feeds = Array(@config.feeds).reject { |other| other.to_h.symbolize_keys[:key].to_s == key.to_s } + [ definition ]
      end

      # Sets the domains every public receiving feed refuses (forks,
      # ActivityPub; their subdomains too), besides the ones blocked in the
      # admin (WarpEngine::Feeds::Inbound).
      #
      #   blocked_domains "spam.example", "bad.example"
      def blocked_domains(*names) = @config.blocked_domains = names.flatten.map { |name| name.to_s.downcase }.uniq

      # Registers the feed type +name+ with the class named +class_name+, a
      # WarpEngine::Feeds::Base subclass.
      def register_feed_type(name, class_name)
        @config.feed_types = @config.feed_types.merge(name.to_s => class_name.to_s)
      end

      # Registers a platform; see WarpEngine::Configuration#register_platform.
      def register_platform(name, **options, &) = @config.register_platform(name, **options, &)

      # Registers a runtime; see WarpEngine::Configuration#register_runtime.
      def register_runtime(name, &) = @config.register_runtime(name, &)

      # Declares a named tag of the catalog; see WarpEngine::Configuration#tag.
      #
      #   tag :origin, label: "Origin" do
      #     value :original,   label: "Original idea"
      #     value :adaptation, label: "Adaptation"
      #   end
      def tag(key, **options, &) = @config.tag(key, **options, &) # steep:ignore InsufficientKeywordArguments

      # Removes a named tag, a builtin one included; see WarpEngine::Configuration#remove_tag.
      #
      #   remove_tag :category
      def remove_tag(key) = @config.remove_tag(key)

      # Declares the rule of an audience; see WarpEngine::Configuration#audience.
      #
      #   audience :public, deny: %w[status:demo]
      def audience(key, **options) = @config.audience(key, **options)

      # Lists the external stores by their base URL, with a name when the host
      # name is not good enough; a software link under one is a store link, and
      # takes the name for its label. See WarpEngine::Catalog::ExternalStores.
      #
      #   external_stores "https://itch.io", "https://plus4world.com" => "Plus4World"
      def external_stores(*base_urls) = @config.external_stores = base_urls.flatten

      # Sets a store engine's own listing rule; see WarpEngine::Configuration#client_rule.
      #
      #   client_rule :batocera, allow: %w[status:released status:archived]
      def client_rule(key, **options) = @config.client_rule(key, **options)

      # Chooses a runtime version; see WarpEngine::Configuration#runtime.
      #
      #   runtime :emulatorjs, version: "4.2.3"
      def runtime(name, version:) = @config.runtime(name, version: version)

      # Changes a platform's web bindings; see WarpEngine::Configuration#platform_web.
      #
      #   platform_web :c64, :emulatorjs, enabled: false
      def platform_web(platform, runtime, **options) = @config.platform_web(platform, runtime, **options)

      # Sets a platform's tooling for the developer tools; see
      # WarpEngine::Configuration#platform_tooling.
      #
      #   platform_tooling :c64, template: "https://git.example/build/c64-tools"
      def platform_tooling(platform, **values) = @config.platform_tooling(platform, **values)

      # Chooses the SCM new softwares get their repository on; see
      # WarpEngine::Configuration#scm.
      #
      #   scm :gitea, url: "https://git.example", token: ENV["GITEA_TOKEN"], owner: "games"
      def scm(type, **options) = @config.scm(type, **options)

      # Evaluates +block+ with a WarpEngine::Configuration::AdminApiDSL on the
      # admin API settings.
      def admin_api(&block)
        AdminApiDSL.new(@config.admin_api).instance_eval(&block)
      end

      # Declares the roles and what they may do in the admin and the Admin API;
      # see WarpEngine::Configuration::AccessControlDSL. Without it everyone who
      # gets in may do everything.
      def access_control(&block) = @config.access_control = AccessControlDSL.build(&block)

      # Registers the sync transport +key+ with the class named +class_name+, a
      # WarpEngine::Feeds::Sync::Transport subclass (see WarpEngine::Feeds::Sync::Transports).
      #
      #   register_sync_transport :rsync, "MyStudio::RsyncTransport"
      def register_sync_transport(key, class_name)
        @config.sync_transports = @config.sync_transports.merge(key.to_s => class_name.to_s)
      end

      # Evaluates +block+ with a WarpEngine::Configuration::SyncDSL on the
      # sync settings (WarpEngine::Feeds::Sync). Deprecated: use
      # <tt>feed :sync, type: :sync do ... end</tt>; removed in 10.0.
      def sync(&block)
        deprecated("sync do ... end", "feed :sync, type: :sync do ... end")
        SyncDSL.new(@config.sync).instance_eval(&block)
      end

      # Evaluates +block+ with a WarpEngine::Configuration::ForksDSL on the
      # fork settings (WarpEngine::Feeds::Forks). Deprecated: use
      # <tt>feed :forks, type: :forks do ... end</tt>; removed in 10.0.
      def forks(&block)
        deprecated("forks do ... end", "feed :forks, type: :forks do ... end")
        ForksDSL.new(@config.forks).instance_eval(&block)
      end

      # Evaluates +block+ with a WarpEngine::Configuration::ActivityPubDSL on
      # the ActivityPub settings (WarpEngine::Feeds::ActivityPub). Deprecated: use
      # <tt>feed :activity_pub, type: :activity_pub do ... end</tt>; removed in 10.0.
      def activity_pub(&block)
        deprecated("activity_pub do ... end", "feed :activity_pub, type: :activity_pub do ... end")
        ActivityPubDSL.new(@config.activity_pub).instance_eval(&block)
      end

      # Evaluates +block+ on the WarpEngine::Local::Configuration (see
      # WarpEngine::Configuration::LocalDSL): the git server and CI this engine
      # may start beside itself.
      def local_providers(&block)
        LocalDSL.new(@config.local).instance_eval(&block)
      end

      # Adds host fields to an engine admin page.
      #
      # [association] the host association on the engine model
      # [on]          the engine resource it hangs on, e.g. +:software+
      # [label]       the fieldset title
      # [multiple]    +false+ for a +has_one+ association
      #
      # The block runs with a WarpEngine::Configuration::AdditionalResourceDSL.
      # An entry with the same subject and association is replaced.
      def additional_resource(association, on:, label:, multiple: true, &block)
        builder = AdditionalResourceDSL.new(association, subject: on, label: label, multiple: multiple)
        builder.instance_eval(&block) if block
        resource = builder.build

        @config.additional_resources = Array(@config.additional_resources).reject do |other|
          other.subject == resource.subject && other.association == resource.association
        end + [ resource ]
      end

      # Sets the CI adapter: <tt>ci :none</tt>, <tt>ci :woodpecker</tt> (from ENV),
      # <tt>ci SomeAdapter.new</tt>, or <tt>ci :woodpecker do ... end</tt> to name the
      # server and its platforms here (see WarpEngine::Configuration::CIDSL).
      def ci(adapter, &block)
        @config.ci_adapter = block ? CIDSL.build(adapter, &block) : adapter # steep:ignore ArgumentTypeMismatch
      end

      private

      SINGLETON_DSLS = { "sync" => [ :sync, "SyncDSL" ], "forks" => [ :forks, "ForksDSL" ],
                         "activity_pub" => [ :activity_pub, "ActivityPubDSL" ], "indie2go" => [ :indie2go, "Indie2goDSL" ] }.freeze #: Hash[String, [Symbol, String]]
      private_constant :SINGLETON_DSLS

      def singleton_feed(key, type_name, options, &block)
        entry = { key: key.to_s, options: options } #: singleton_feed
        @config.singleton_feeds = @config.singleton_feeds.merge(type_name => entry)
        return if block.nil?

        settings, dsl = SINGLETON_DSLS.fetch(type_name)
        Configuration.const_get(dsl).new(@config.public_send(settings)).instance_eval(&block)
      end

      def deprecated(old, new)
        @config.deprecations = (Array(@config.deprecations) + [ "#{old} is deprecated, use #{new} (removed in 10.0)" ]).uniq
      end
    end
  end
end
