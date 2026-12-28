module WarpEngine
  module Admin
    # Describes the engine as it runs, for the SysInfo admin page: the host's
    # configuration and what follows from it, as a tree of WarpEngine::Admin::SysInfoNode objects that
    # each carry a status, plus a few catalog numbers. It is computed on every
    # call, so it shows the running state, not a copy of the initializer.
    # Secrets are never shown, only whether they are set.
    #
    # The statuses, worst first: +error+ (needs fixing), +warn+ (works, with a
    # catch), +ok+, +info+ (a plain fact) and +off+ (switched off on purpose).
    # A branch takes the worst status below it.
    #
    # Live checks call the CI server (CI adapter +ping+); the page turns them
    # off per view, the host for good with <tt>sys_info_live_checks false</tt>.
    #
    #   info = WarpEngine::Admin::SysInfoService.new(live: false)
    #   info.tree.each { |group| puts "#{group.label}: #{group.rolled_status}" }
    class SysInfoService
      # The statuses, worst first.
      STATUSES = %w[error warn ok info off].freeze

      # The weight of each status when a branch takes the worst below it.
      RANK = { "error" => 4, "warn" => 3, "ok" => 2, "info" => 1, "off" => 0 }.freeze

      # [live] whether to run the live checks; they run only when the host has
      #        not turned them off (WarpEngine::Configuration#sys_info_live_checks)
      def initialize(live: true)
        @live = live && live_available?
        @checked_at = Time.current
      end

      # Returns +true+ when the live checks run for this page.
      def live? = @live

      # Returns the time the checks ran.
      attr_reader :checked_at

      # Returns +true+ when the host allows live checks and there is a CI
      # server to ask.
      def live_available?
        config.sys_info_live_checks != false && !WarpEngine.ci.is_a?(Ci::Null)
      end

      # Returns the groups of the tree, in page order: each a Node with an
      # +icon+, an +intro+ and its settings as children.
      def tree
        @tree ||= [ engine, publishing, adapters, identity, ci, platforms, runtimes, feeds, sync, forks, admin_api, extras ]
      end

      # Returns how many leaves of the tree have each status, as a Hash of
      # status to count with every status present.
      def counts
        none = STATUSES.to_h do |status|
          [ status, 0 ] #: [String, Integer]
        end
        none.merge(tree.flat_map(&:leaves).map(&:status).tally)
      end

      # Returns the catalog numbers, as WarpEngine::Admin::SysInfoStat objects: softwares by status,
      # releases, downloads, feeds and installed runtimes.
      def stats
        @stats ||= [ softwares_stat, releases_stat, downloads_stat, feeds_stat, runtimes_stat ]
      end

      private

      def config = WarpEngine.config

      # Returns the admin's text +key+ (WarpEngine::Admin.t).
      def t(key, **arguments) = Admin.t(key, **arguments)

      def node(key, label, value = "", status: nil, chips: nil, hint: nil, mono: nil, children: nil, links: nil)
        SysInfoNode.new(key: key, label: label, value: value.to_s, status: status, chips: chips, hint: hint, mono: mono,
                        children: children, links: links)
      end

      def group(key, label, icon:, intro:, children:) = SysInfoNode.new(key: key, label: label, icon: icon, intro: intro, children: children)

      def list(values)
        all = Array(values) #: Array[untyped]
        all.map(&:to_s)
      end

      def titles(count) = t("sys_info.titles", count: count)

      def size(bytes) = ActiveSupport::NumberHelper.number_to_human_size(bytes)

      def duration(seconds)
        parts = ActiveSupport::Duration.build(seconds.to_i).parts
        parts.map { |unit, count| t("sys_info.duration.#{unit}", count: count) }.join(t("sys_info.and"))
      end

      def ago(time, verb = "updated")
        now = Time.current #: ActiveSupport::TimeWithZone
        seconds = (now - time).round
        return t("sys_info.#{verb}.now") if seconds < 60
        return t("sys_info.#{verb}.minutes", count: seconds / 60) if seconds < 3600
        return t("sys_info.#{verb}.hours", count: seconds / 3600) if seconds < 86_400

        t("sys_info.#{verb}.days", count: seconds / 86_400)
      end

      # Returns the group intro of the parts that are on, +names+ without the
      # +nil+ ones, each the text <tt>PREFIX NAME</tt>; "Off" when none is.
      def on(names, prefix)
        parts = names.compact.map { |name| t("sys_info.#{prefix}#{name}") }
        parts.empty? ? t("common.off") : t("sys_info.on", parts: parts.join(t("sys_info.and")))
      end

      def adapter_class(object, default_class)
        object.is_a?(default_class) ? [ t("sys_info.default_adapter"), default_class.name.demodulize ] : [ t("sys_info.host_supplied"), object.class.name ]
      end

      def engine
        group("engine", t("sys_info.engine"), icon: :engine, intro: t("sys_info.engine_intro"), children: [
          node("engine.version", t("common.version"), "WarpEngine #{VERSION}", chips: [ t("sys_info.catalog_api", version: API_VERSION) ]),
          site_url,
          file_container,
          node("engine.upload", t("sys_info.largest_upload"), size(config.max_upload_size)),
          node("engine.paging", t("sys_info.catalog_page"), t("sys_info.paging", usual: config.catalog_page_size, max: config.catalog_max_page_size)),
          not_counted
        ])
      end

      def site_url
        return node("engine.site", t("sys_info.site_url"), config.site_url, status: "ok", mono: true) if config.site_url.present?

        node("engine.site", t("sys_info.site_url"), t("sys_info.not_set"), status: "warn", hint: t("sys_info.site_url_hint"))
      end

      def file_container
        path = config.file_container_path.to_s
        if !File.directory?(path)
          node("engine.container", t("sys_info.container"), path, status: "error", mono: true, chips: [ t("sys_info.missing") ],
                                                           hint: t("sys_info.container_missing"))
        elsif !File.writable?(path)
          node("engine.container", t("sys_info.container"), path, status: "error", mono: true, chips: [ t("sys_info.exists"), t("sys_info.not_writable") ],
                                                           hint: t("sys_info.container_readonly"))
        else
          node("engine.container", t("sys_info.container"), path, status: "ok", mono: true, chips: [ t("sys_info.exists"), t("sys_info.writable") ])
        end
      end

      def not_counted
        ignored = Array(config.ignored_user_agents) #: Array[String | Regexp]
        agents = ignored.map { |agent| agent.is_a?(Regexp) ? agent.inspect : agent.to_s }
        return node("engine.ignored", t("sys_info.not_counted"), t("sys_info.all_counted")) if agents.empty?

        node("engine.ignored", t("sys_info.not_counted"), "", chips: agents, hint: t("sys_info.not_counted_hint"))
      end

      def publishing
        database = config.application_token_source.to_s == "database"
        children = [ node("publishing.credentials", t("sys_info.credentials"),
                          database ? t("sys_info.credentials_database") : t("sys_info.credentials_shared"),
                          status: "ok", chips: database ? %w[scopes expiry] : []) ]
        children << if database
          node("publishing.secret", "UPDATE_SECRET", t("sys_info.secret_not_needed"), status: "off")
        elsif config.update_secret.present?
          node("publishing.secret", "UPDATE_SECRET", t("sys_info.set"), status: "ok")
        else
          node("publishing.secret", "UPDATE_SECRET", t("sys_info.not_set"), status: "error", hint: t("sys_info.secret_hint"))
        end
        children << node("publishing.owners", t("sys_info.token_owners"), config.application_token_owner_class.presence || t("common.none"), mono: true) if database
        children << if config.enforce_software_ownership
          node("publishing.ownership", t("sys_info.ownership"), t("sys_info.ownership_on"), status: "ok")
        else
          node("publishing.ownership", t("sys_info.ownership"), t("sys_info.ownership_off"))
        end
        group("publishing", t("sys_info.publishing"), icon: :key, intro: t("sys_info.publishing_intro"), children: children)
      end

      def adapters
        storage_kind, storage_class = adapter_class(WarpEngine.storage, Storage::LocalAdapter)
        images_kind, images_class = adapter_class(WarpEngine.images, Catalog::Images::HostModel)
        access = if Access::Policy.open?
          node("adapters.access", t("sys_info.access_policy"), t("sys_info.access_open"), status: "ok")
        else
          node("adapters.access", t("sys_info.access_policy"), t("sys_info.host_supplied"), status: "ok", chips: [ WarpEngine.access_policy.class.name ])
        end
        group("adapters", t("sys_info.adapters"), icon: :plug, intro: t("sys_info.adapters_intro"),
                                                        children: [
                                                          node("adapters.storage", t("sys_info.storage"), storage_kind, status: "ok", chips: [ storage_class ]),
                                                          node("adapters.images", t("sys_info.images"), images_kind, status: "ok", chips: [ images_class, t("sys_info.model", name: config.image_class_name) ]),
                                                          access,
                                                          store_registry
                                                        ])
      end

      def store_registry
        registry = Clients::StoreRegistry.current
        case registry
        when nil
          node("adapters.stores", t("sys_info.store_registry"), t("sys_info.registry_off"), status: "off")
        when Clients::StoreRegistry::Own
          name = config.store_name.presence || t("sys_info.registry_host")
          node("adapters.stores", t("sys_info.store_registry"), t("sys_info.registry_own", name: name), status: "ok")
        when Clients::StoreRegistry::Fixed
          fixed = registry #: Clients::StoreRegistry::Fixed
          node("adapters.stores", t("sys_info.store_registry"), t("sys_info.registry_fixed"), status: "ok", chips: [ t("sys_info.entries", count: fixed.entries.size) ])
        else
          node("adapters.stores", t("sys_info.store_registry"), t("sys_info.host_supplied"), status: "ok", chips: [ registry.class.name ])
        end
      end

      def identity
        intro = t("sys_info.identity_intro")
        unless WarpEngine.identity_configured?
          return group("signin", t("sys_info.identity"), icon: :user, intro: intro, children: [
            node("signin.off", t("sys_info.sign_in"), t("common.off_state"), status: "off", hint: t("sys_info.sign_in_hint"))
          ])
        end

        verification = if config.identity_verification_url.present?
          node("signin.verification", t("sys_info.verification"), config.identity_verification_url, status: "ok", mono: true)
        else
          node("signin.verification", t("sys_info.verification"), t("sys_info.not_set"), status: "warn",
                                                                      hint: t("sys_info.verification_hint"))
        end
        group("signin", t("sys_info.identity"), icon: :user, intro: intro, children: [
          node("signin.model", t("sys_info.account_model"), config.access_token_owner_class, status: "ok", mono: true),
          verification,
          node("signin.code", t("sys_info.device_code"), t("sys_info.device_code_value", ttl: duration(config.device_code_ttl), interval: duration(config.device_code_interval))),
          node("signin.browser", t("sys_info.browser"), config.subject_resolver ? t("sys_info.browser_on") : t("sys_info.browser_off"),
                                                     status: config.subject_resolver ? "ok" : "off")
        ])
      end

      def ci
        adapter = WarpEngine.ci
        if adapter.is_a?(Ci::Null)
          return group("ci", "CI", icon: :branch, intro: t("sys_info.ci_intro"), children: [
            node("ci.off", "CI", t("common.off_state"), status: "off", hint: t("sys_info.ci_off"))
          ])
        end

        children = Array(adapter.respond_to?(:settings) ? adapter.settings : []).each_with_index.map do |(label, value), index|
          text = value.to_s
          shown = text == "set" ? t("sys_info.set") : text.sub(/\Anot set/, t("sys_info.not_set"))
          node("ci.setting.#{index}", t("sys_info.ci_setting.#{label.parameterize(separator: "_")}", default: label), shown, status: text.start_with?("not set") ? "warn" : "ok", mono: text.match?(%r{\A\w+://}))
        end
        children << connection(adapter)
        children << live_check(adapter)
        children << node("ci.upload", t("sys_info.upload_to"), adapter.update_server || t("sys_info.upload_request"), mono: adapter.update_server.present?)
        built = adapter.platforms.map do |name, spec|
          chips = [ spec[:exporter].presence && t("sys_info.exporter"), spec[:web_shell].presence && t("sys_info.web_shell"), spec[:scm_release] && t("sys_info.scm_release") ].compact
          node("ci.platform.#{name}", name, spec[:builder].presence || t("sys_info.no_builder"), status: spec[:builder].present? ? "ok" : "warn", mono: true, chips: chips)
        end
        children << node("ci.platforms", t("sys_info.builds_platforms"), t("sys_info.platforms_count", count: built.size), children: built) if built.any?
        group("ci", "CI · #{adapter.name}", icon: :branch, intro: t("sys_info.ci_intro"), children: children)
      end

      def connection(adapter)
        return node("ci.configured", t("sys_info.configuration"), t("sys_info.complete"), status: "ok") if adapter.configured?

        node("ci.configured", t("sys_info.configuration"), t("sys_info.incomplete"), status: "error", hint: t("sys_info.ci_incomplete"))
      end

      def live_check(adapter)
        unless live?
          hint = config.sys_info_live_checks == false ? t("sys_info.live_for_good") : t("sys_info.live_turn_on")
          return node("ci.live", t("sys_info.live_check"), t("common.off_state"), status: "off", hint: hint)
        end

        ping = adapter.ping
        return node("ci.live", t("sys_info.live_check"), t("sys_info.no_live_check"), status: "off") if ping.nil?

        if ping.ok?
          node("ci.live", t("sys_info.live_check"), ping.detail, status: "ok", chips: [ "#{ping.ms} ms" ])
        else
          node("ci.live", t("sys_info.live_check"), ping.detail, status: "error", chips: [ "#{ping.ms} ms" ],
                                                     hint: t("sys_info.live_failed"))
        end
      end

      def platforms
        built = WarpEngine.ci.platforms
        children = Platform.all.map do |platform|
          origin = if platform.legacy? then t("sys_info.origin_legacy")
          elsif Platform.registration(platform.name) then Platform.builtin?(platform.name) ? t("sys_info.origin_replaces") : "host"
          else t("sys_info.origin_builtin")
          end
          built_here = built.key?(platform.name)
          node("platforms.#{platform.name}", "#{platform.name} · #{platform.label}", origin,
               status: built_here ? "ok" : "info", chips: built_here ? [] : [ t("sys_info.not_built_here") ],
               children: [
                 node("platforms.#{platform.name}.accepts", t("sys_info.accepts"), "", chips: list(platform.expected_kinds)),
                 node("platforms.#{platform.name}.requires", t("sys_info.requires"), list(platform.required_kinds).empty? ? t("sys_info.nothing") : "", chips: list(platform.required_kinds)),
                 node("platforms.#{platform.name}.builds", t("sys_info.pipeline_builds"), built_here ? "" : t("sys_info.not_built_here"), chips: built_here ? list(platform.built_kinds) : []),
                 node("platforms.#{platform.name}.release", t("sys_info.releases_from"), platform.release_rule || t("sys_info.marker_decides")),
                 platform_web(platform)
               ])
        end
        group("platforms", t("sys_info.platforms"), icon: :gamepad, intro: t("sys_info.platforms_intro", count: children.size), children: children)
      end

      def platform_web(platform)
        key = "platforms.#{platform.name}.web"
        bindings = platform.all_web_bindings
        return node(key, t("sys_info.plays_in"), t("sys_info.no_runtime"), status: "off") if bindings.empty?

        broken = bindings.select(&:enabled).reject(&:valid?)
        chips = bindings.map do |binding|
          [ binding.key, binding.key == binding.runtime ? nil : "(#{binding.runtime})", binding.default ? t("sys_info.chip_default") : nil,
            binding.enabled ? nil : t("common.off_state") ].compact.join(" ")
        end
        if broken.any?
          return node(key, t("sys_info.plays_in"), t("sys_info.broken", count: broken.size), status: "error", chips: chips,
                                                                             hint: broken.map { |binding| "#{binding.key}: #{binding.errors.join(', ')}" }.join("; "))
        end

        node(key, t("sys_info.plays_in"), "", status: "ok", chips: chips)
      end

      def runtimes
        installed = Platform::RuntimeVersionRepository.new.installed.to_a
        children = Platform::Runtime.all.map { |runtime| runtime_node(runtime, installed.select { |version| version.name == runtime.name }) }
        group("runtimes", t("sys_info.runtimes"), icon: :code, intro: t("sys_info.runtimes_intro"),
                                      children: children)
      end

      def runtime_node(runtime, installed)
        key = "runtimes.#{runtime.name}"
        origin = Platform::Runtime.builtin?(runtime.name) && !config.runtimes.key?(runtime.name) ? t("sys_info.origin_builtin") : "host"
        current = runtime.current_version
        node(key, "#{runtime.name} · #{runtime.label}", origin, status: current ? "ok" : "info", children: [
          runtime_version_node(key, runtime, installed, current),
          node("#{key}.source", t("sys_info.source"), runtime.download? ? t("sys_info.source_download") : t("sys_info.source_upload"),
               chips: runtime.download? ? runtime.definition.versions.keys : []),
          runtime_components_node(key, runtime, current),
          node("#{key}.platforms", t("sys_info.platforms"), runtime.platforms.empty? ? t("sys_info.none_bound") : "",
               status: runtime.platforms.empty? ? "off" : "info", chips: runtime.platforms),
          node("#{key}.size", t("sys_info.on_disk"), installed.empty? ? t("sys_info.nothing_installed") : size(installed.map(&:size_bytes).sum),
               chips: installed.map { |version| t("sys_info.version_releases", version: version.version, count: version.releases.count) }),
          runtime_verify_node(key, installed)
        ])
      end

      def runtime_version_node(key, runtime, installed, current)
        chosen = runtime.chosen_version
        label = config.runtime_versions.key?(runtime.name) ? t("sys_info.chosen") : t("sys_info.newest")
        if current
          node("#{key}.version", t("common.version"), current.version, status: "ok", chips: [ label ])
        elsif runtime.upload? && chosen.nil?
          node("#{key}.version", t("common.version"), t("sys_info.none_uploaded"), status: runtime.platforms.empty? ? "info" : "warn",
                                                            hint: t("sys_info.upload_hint"))
        else
          node("#{key}.version", t("common.version"), t("sys_info.not_installed", version: chosen), status: runtime.platforms.empty? ? "info" : "error",
                                                                       chips: installed.map(&:version),
                                                                       hint: runtime.download? ? t("sys_info.install_hint", name: runtime.name) : t("sys_info.upload_it"))
        end
      end

      def runtime_components_node(key, runtime, current)
        needed = runtime.required_components.flat_map { |kind, keys| keys.map { |component| [ kind, component ] } }
        return node("#{key}.components", t("sys_info.components"), t("sys_info.none_needed")) if needed.empty?

        missing = current ? needed.reject { |kind, component| current.component?(kind, component) } : needed
        chips = needed.map { |kind, component| "#{kind} #{component}#{" (#{t('sys_info.missing')})" if missing.include?([ kind, component ])}" }
        extra = current ? current.runtime_components.map { |component| [ component.kind, component.key ] } - needed : [] #: Array[untyped]
        chips += extra.map { |kind, component| t("sys_info.chip_unused", kind: kind, component: component) }
        return node("#{key}.components", t("sys_info.components"), "", status: "ok", chips: chips) if missing.empty?

        node("#{key}.components", t("sys_info.components"), t("sys_info.components_missing", count: missing.size), status: current ? "error" : "info", chips: chips,
                                                                             hint: t("sys_info.components_hint", name: runtime.name))
      end

      def runtime_verify_node(key, installed)
        return node("#{key}.verify", t("sys_info.files"), t("sys_info.nothing_installed"), status: "off") if installed.empty?
        return node("#{key}.verify", t("sys_info.files"), t("sys_info.not_checked"), hint: t("sys_info.files_hint")) unless live?

        service = Platform::RuntimeInstallService.new
        verified = installed.to_h do |version|
          [ version.version, service.verify(version) ] #: [String, Array[String]]
        end
        broken = verified.reject { |_, files| files.empty? }
        return node("#{key}.verify", t("sys_info.files"), t("sys_info.intact"), status: "ok") if broken.empty?

        node("#{key}.verify", t("sys_info.files"), t("sys_info.damaged", count: broken.values.map(&:size).sum), status: "error",
                                                                                          chips: broken.flat_map { |version, files| files.map { |file| "#{version}/#{file}" } })
      end

      def feeds
        intro = t("sys_info.feeds_intro")
        all = Feeds.validate!
        group("feeds", t("sys_info.feeds"), icon: :send, intro: intro, children: all.map { |feed| feed_node(feed) })
      rescue ConfigurationError => e
        group("feeds", t("sys_info.feeds"), icon: :send, intro: intro.to_s, children: [
          node("feeds.invalid", t("sys_info.configuration"), t("sys_info.invalid"), status: "error", hint: e.message)
        ])
      end

      def feed_node(feed)
        case feed
        when Feeds::Wecp
          node("feeds.wecp", "wecp", t("sys_info.dynamic"), status: "ok", chips: [ "/api", "/file", "API v#{API_VERSION}" ])
        when Feeds::Directory then directory_node(feed)
        when Feeds::Assembly64 then assembly64_node(feed)
        else node("feeds.#{feed.key}", feed.key, feed.type, status: "ok", chips: list(feed.platforms))
        end
      end

      def directory_node(directory)
        key = "feeds.#{directory.key}"
        entries, skipped = directory.plan
        names = directory.folders? ? t("sys_info.folders_of", count: directory.name_length) : t("sys_info.characters", count: directory.name_length)
        children = [
          directory_folder(directory, key),
          node("#{key}.layout", t("sys_info.layout"), directory.layout, chips: [ directory.extension.presence, names, directory.preview && t("sys_info.preview_kind", kind: directory.preview) ].compact),
          node("#{key}.rule", t("sys_info.lists"), "", chips: rule_chips(directory.selection.rule)),
          if directory.urls.any?
            node("#{key}.urls", t("sys_info.served_at"), "", status: "ok", chips: directory.urls)
          else
            node("#{key}.urls", t("sys_info.served_at"), t("sys_info.not_published"), status: "off")
          end
        ]
        left_out, elsewhere = directory.split_skipped(skipped)
        if elsewhere.any?
          children << node("#{key}.elsewhere", t("sys_info.elsewhere"), titles(elsewhere.size), status: "info",
                                                                   chips: elsewhere.map { |skip, holder| "#{skip.software.name} → #{holder}" })
        end
        if left_out.any?
          children << node("#{key}.skipped", t("sys_info.left_out"), titles(left_out.size), status: "warn",
                                                         hint: left_out.map(&:to_s).first(5).join(" · ").truncate(400))
        end
        count = directory.folders? ? t("sys_info.folders", count: entries.size) : titles(entries.size)
        node(key, directory.key, "directory · #{count}", chips: [ directory.path ], children: children)
      end

      def directory_folder(directory, key)
        directory = directory.directory
        unless File.directory?(directory)
          return node("#{key}.folder", t("sys_info.folder"), directory, status: "warn", mono: true, chips: [ t("sys_info.not_built_yet") ],
                                                            hint: t("sys_info.folder_missing"))
        end
        unless File.writable?(directory)
          return node("#{key}.folder", t("sys_info.folder"), directory, status: "error", mono: true, chips: [ t("sys_info.not_writable") ],
                                                            hint: t("sys_info.folder_readonly"))
        end

        index = File.join(directory, Feeds::Directory::IndexFile::NAME)
        return node("#{key}.folder", t("sys_info.folder"), directory, status: "warn", mono: true, chips: [ t("sys_info.no_index") ]) unless File.file?(index)

        node("#{key}.folder", t("sys_info.folder"), directory, status: "ok", mono: true, chips: [ "INDEX.TXT", ago(File.mtime(index)) ])
      end

      def assembly64_node(feed)
        key = "feeds.#{feed.key}"
        selection = begin
          count = feed.selection.items.map(&:software).uniq.size
          node("#{key}.selection", t("sys_info.selection"), titles(count), status: count.positive? ? "ok" : "warn",
                                                                                            chips: feed.platforms + feed.kinds)
        rescue StandardError => e
          node("#{key}.selection", t("sys_info.selection"), t("sys_info.unreadable"), status: "error", hint: "#{e.class}: #{e.message}".truncate(200))
        end
        node(key, feed.key, t("sys_info.dynamic"), chips: feed.hosts.presence || [ t("sys_info.any_host") ], children: [
          node("#{key}.path", t("sys_info.path"), "/#{Feeds::Assembly64::PATH}", mono: true),
          node("#{key}.repo", t("sys_info.repository"), feed.repo_name, chips: [ feed.repo ]),
          node("#{key}.clients", t("sys_info.clients"), feed.client_ids.any? ? "" : t("sys_info.any_client"), chips: feed.client_ids),
          selection
        ])
      end

      def sync
        settings = Feeds::Sync.config
        unless settings.outbound.enabled? || settings.inbound.enabled?
          return group("sync", t("sys_info.sync"), icon: :send, intro: t("sys_info.sync_off"), children: [
            node("sync.off", t("sys_info.sync"), t("common.off_state"), status: "off",
                                            hint: t("sys_info.sync_hint"))
          ])
        end

        peers = Feeds::Sync::PeerRepository.new.by_label.to_a
        children = [ sync_direction(settings.outbound, peers.select(&:outbound_enabled), "outbound"),
                     sync_direction(settings.inbound, peers.select(&:inbound_enabled), "inbound"),
                     node("sync.transports", t("sys_info.transports"), "", chips: Feeds::Sync::Transports.keys,
                                                               status: Feeds::Sync::Transports.validate!.any? ? "warn" : "ok",
                                                               hint: Feeds::Sync::Transports.validate!.join("; ").presence),
                     node("sync.events", t("sys_info.event_log"), settings.events? ? t(settings.verbose_events? ? "sys_info.events_verbose" : "sys_info.events_on", count: settings.event_retention_days) : t("common.off_state"),
                          status: settings.events? ? "ok" : "off") ]
        children << sync_failures if settings.events?
        intro = on([ ("pushes" if settings.outbound.enabled?), ("accepts" if settings.inbound.enabled?) ], "sync_")
        group("sync", t("sys_info.sync"), icon: :send, intro: intro, children: children)
      end

      def forks
        settings = Feeds::Forks.config
        own = Feeds::Forks.engine_url
        pending = Feeds::Forks::SoftwareForkRepository.new.pending_count
        sources = Catalog::SoftwareSourceRepository.new.kept
        children = [
          node("forks.engine_url", t("sys_info.engine_url"), own || t("common.none"), mono: true, status: own ? "ok" : "warn",
                                                               hint: own ? nil : t("sys_info.engine_url_hint")),
          node("forks.announce", t("sys_info.announce"), t(Feeds::Forks.announce? ? "common.on_state" : "common.off_state"),
               status: Feeds::Forks.announce? ? "ok" : "off",
               hint: settings.announce && !Feeds::Forks.announce? ? t("sys_info.announce_hint") : nil),
          node("forks.accept", t("sys_info.accept"), Feeds::Forks.accept_announcements? ? t("sys_info.on_moderation", moderation: settings.moderation) : t("common.off_state"),
               status: Feeds::Forks.accept_announcements? ? "ok" : "off"),
          node("forks.pending", t("sys_info.forks_pending"), pending.to_s, status: pending.positive? ? "warn" : "ok"),
          node("forks.sources", t("sys_info.source_links"), t("sys_info.source_links_value", count: sources.count, public: sources.where(public: true).count, unchecked: sources.where(public: nil).count))
        ]
        intro = on([ ("announces" if Feeds::Forks.announce?), ("accepts" if Feeds::Forks.accept_announcements?) ], "forks_")
        group("forks", t("sys_info.forks"), icon: :branch, intro: intro, children: children)
      end

      def sync_direction(direction, peers, name)
        return node("sync.#{name}", t("sys_info.#{name}"), t("common.off_state"), status: "off") unless direction.enabled?

        lines = peers.map do |peer|
          status = name == "outbound" ? (peer.last_error.present? ? "warn" : (peer.last_synced_at ? "ok" : "info")) : (peer.inbound_token_id ? "ok" : "warn")
          synced = peer.last_synced_at
          token = peer.inbound_token
          chips = if name == "outbound"
            [ peer.transport, synced ? ago(synced, "pushed") : t("sys_info.no_push") ]
          else
            [ token ? t("sys_info.token", prefix: token.token_prefix) : t("sys_info.no_token") ]
          end
          node("sync.#{name}.#{peer.id}", peer.label, name == "outbound" ? peer.target : "", status: status, mono: true, chips: chips,
                                                      hint: name == "outbound" ? peer.last_error.presence&.truncate(160) : nil)
        end
        filters = direction.class.lists.filter_map do |list|
          values = Array(direction.public_send(list))
          "#{list}: #{values.join(', ')}" if values.any?
        end
        filters.unshift("software_switch: #{direction.software_switch}") if direction.software_switch
        if direction.respond_to?(:protect_local?)
          inbound = direction #: Feeds::Sync::Inbound
          filters << "protect_local" if inbound.protect_local?
        end
        lines << node("sync.#{name}.filters", t("sys_info.filters"), filters.any? ? "" : t("common.none"), chips: filters)
        node("sync.#{name}", t("sys_info.#{name}"), peers.any? ? t("sys_info.peers_count", count: peers.size) : t("sys_info.no_peer"), status: peers.any? ? "ok" : "warn",
                                              children: lines)
      end

      def sync_failures
        failed = Feeds::Sync::EventRepository.new.failed_since(1.day.ago).count
        node("sync.failures", t("sys_info.sync_failures"), failed.to_s, status: failed.positive? ? "warn" : "ok")
      end

      def admin_api
        api = config.admin_api
        intro = api.enabled? ? t(api.read_only? ? "sys_info.api_read_only" : "sys_info.api_on", path: Api.url_path) : t("common.off")
        unless api.enabled?
          return group("adminapi", "Admin API", icon: :terminal, intro: intro, children: [
            node("adminapi.off", "Admin API", t("common.off_state"), status: "off")
          ])
        end

        limit = api.rate_limit ? t("sys_info.requests_per", count: api.rate_limit[:to], time: duration(api.rate_limit[:within])) : t("common.none")
        group("adminapi", "Admin API", icon: :terminal, intro: intro, children: [
          node("adminapi.resources", t("sys_info.resources"), api.resources == :all ? t("sys_info.all_resources") : "", status: "ok", chips: api.resources == :all ? [] : list(api.resources)),
          node("adminapi.owners", t("sys_info.tokens_owned"), api.owner_class_name.presence || t("sys_info.anyone"), mono: api.owner_class_name.present?),
          node("adminapi.paging", t("sys_info.page_size"), t("sys_info.page_size_value", usual: api.page_size, max: api.max_page_size)),
          node("adminapi.limit", t("sys_info.rate_limit"), limit, status: api.rate_limit ? "ok" : "warn",
                                                      hint: api.rate_limit ? nil : t("sys_info.rate_limit_hint")),
          node("adminapi.openapi", t("sys_info.openapi"), api.openapi_requires_auth? ? t("sys_info.needs_token") : t("sys_info.public"),
               links: [ { label: "openapi.json", route: :api_admin_openapi_path } ]),
          docs_node(api),
          public_docs_node(api),
          mcp_node(api)
        ])
      end

      def docs_node(api)
        return node("adminapi.docs", t("sys_info.docs_page"), t("common.off_state"), status: "off", hint: t("sys_info.docs_hint")) unless api.docs_ui?

        node("adminapi.docs", t("sys_info.docs_page"), t("sys_info.served"), status: "ok", links: [ { label: t("sys_info.open"), route: :api_admin_docs_path } ],
                                                     hint: api.openapi_requires_auth? ? t("sys_info.docs_token_hint") : nil)
      end

      def public_docs_node(api)
        return node("adminapi.public_docs", t("sys_info.public_docs"), t("sys_info.public_docs_none"), status: "off") if api.openapi_requires_auth?
        if api.public_docs_url.blank?
          return node("adminapi.public_docs", t("sys_info.public_docs"), t("sys_info.not_linked"), status: "info",
                                                                               hint: t("sys_info.public_docs_hint"))
        end

        node("adminapi.public_docs", t("sys_info.public_docs"), api.public_docs_url, status: "ok", mono: true,
                                                                             links: [ { label: t("sys_info.open"), href: api.public_docs_url } ])
      end

      def mcp_node(api)
        return node("adminapi.mcp", t("sys_info.mcp"), t("common.off_state"), status: "off") unless api.mcp?
        return node("adminapi.mcp", t("sys_info.mcp"), t("common.on_state"), status: "error", hint: t("sys_info.mcp_hint")) unless defined?(::MCP)

        version = defined?(::MCP::VERSION) ? "mcp gem #{::MCP::VERSION}" : "mcp gem"
        node("adminapi.mcp", t("sys_info.mcp"), t("common.on_state"), status: "ok", chips: [ version ] + list(api.mcp_exclude).map { |name| t("sys_info.without", name: name) })
      end

      def extras
        resources = Array(config.additional_resources) #: Array[Feeds::AdditionalResource]
        children = resources.map do |resource|
          node("extras.#{resource.subject}.#{resource.association}", "#{resource.subject} · #{resource.association}", resource.label,
               chips: [ t(resource.multiple ? "sys_info.several" : "sys_info.one"), resource.api? ? t("sys_info.in_admin_api") : nil ].compact)
        end
        children = [ node("extras.none", t("sys_info.host_records"), t("common.none"), status: "off") ] if children.empty?
        group("extras", t("sys_info.extras"), icon: :plus, intro: t("sys_info.extras_intro"), children: children)
      end

      def softwares_stat
        by_status = Catalog::SoftwareRepository.new.counts_by_status
        detail = by_status.sort_by { |_, count| -count }.map { |status, count| "#{count} #{status.presence || t("sys_info.no_status")}" }.join(" · ")
        SysInfoStat.new(label: t("sys_info.softwares"), value: Catalog::SoftwareRepository.new.kept.count, detail: detail.presence || t("sys_info.none_yet"))
      end

      def releases_stat
        releases = Catalog::ReleaseRepository.new.kept
        SysInfoStat.new(label: t("sys_info.releases"), value: releases.count, detail: t("sys_info.this_month", count: releases.where(created_at: Time.current.beginning_of_month..).count))
      end

      def downloads_stat
        downloads = Catalog::DownloadRepository.new.kept
        today = downloads.where(created_at: Time.current.beginning_of_day..).count
        month = downloads.where(created_at: 30.days.ago..).count
        SysInfoStat.new(label: t("common.downloads"), value: today, detail: t("sys_info.downloads_detail", count: ActiveSupport::NumberHelper.number_to_delimited(month)))
      end

      def runtimes_stat
        totals = Platform::RuntimeVersionRepository.new.totals
        bound = Catalog::ReleaseRepository.new.bound_to_runtime.count
        SysInfoStat.new(label: t("sys_info.runtimes"), value: totals[:versions],
                 detail: t("sys_info.runtimes_detail", runtimes: totals[:runtimes], size: size(totals[:size_bytes]), releases: bound))
      end

      def feeds_stat
        types = Feeds.validate!.map(&:type).tally
        SysInfoStat.new(label: t("sys_info.feeds"), value: types.values.sum, detail: types.map { |type, count| "#{count} #{type}" }.join(" · "))
      rescue ConfigurationError
        SysInfoStat.new(label: t("sys_info.feeds"), value: "?", detail: t("sys_info.configuration_invalid"))
      end

      def rule_chips(rule)
        chips = rule.allow.map { |entry| t("sys_info.allow", entry: entry) } + rule.deny.map { |entry| t("sys_info.deny_rule", entry: entry) }
        chips.presence || [ t("sys_info.everything") ]
      end
    end
  end
end
