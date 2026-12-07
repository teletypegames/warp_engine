module WarpEngine
  # The Rails engine. It isolates the WarpEngine namespace, appends its
  # migrations to the host's, loads the modules' layers into their namespaces and the ActiveAdmin
  # resources of every module's +active_admin+ layer
  # when ActiveAdmin is present together with their stylesheet and script
  # (<tt>warp_engine/admin.css</tt>, <tt>warp_engine/admin.js</tt>; registered on
  # ActiveAdmin 3, linked by the host on ActiveAdmin 4, which has no registry),
  # validates the feeds and the sync, fork and ActivityPub settings (and the
  # MCP dependency when enabled) after boot and logs the configuration's
  # deprecations. It turns every <tt>warp_engine.publish</tt>,
  # <tt>warp_engine.remove</tt> and <tt>warp_engine.software_images</tt>
  # notification into a WarpEngine::Catalog::Event for
  # WarpEngine::Feeds.dispatch (the static feeds are refreshed, the pushing
  # feeds queue their deliveries; a failure is logged, the publish stands),
  # and after a publish queues the preview comment of a development build
  # and the check of a new source link. It registers the
  # <tt>application/wasm</tt> MIME type the runtimes' files need, unless the
  # host did.
  class Engine < ::Rails::Engine
    # Returns the gem's directory as the engine's root: the class is defined
    # in <tt>app/modules/core/lib</tt>, where Rails would look for it.
    def self.find_root(_from) = Pathname.new(File.expand_path("../../../..", __dir__)).realpath

    isolate_namespace WarpEngine

    paths["app"].skip_eager_load!
    paths["app"].skip_autoload!
    paths["app"].skip_autoload_once!

    initializer "warp_engine.mime_types" do
      Mime::Type.register "application/wasm", :wasm unless Mime::Type.lookup_by_extension(:wasm)
    end

    initializer "warp_engine.modules", before: :setup_main_autoloader do
      Engine.layer_dirs.each do |dir, namespace|
        Rails.autoloaders.main.push_dir(dir, namespace: namespace)
      end
    end

    # Returns each reloadable layer directory of the modules
    # (<tt>app/modules/MODULE/LAYER</tt>, WarpEngine::RELOADABLE_LAYERS) with
    # the namespace it loads into: the module's (e.g. WarpEngine::Sync), or
    # WarpEngine itself for +core+.
    def self.layer_dirs
      Dir.glob(File.join(WarpEngine::MODULES_DIR, "*", "{#{WarpEngine::RELOADABLE_LAYERS.join(',')}}")).sort.map do |dir|
        mod = File.basename(File.dirname(dir))
        [ dir, mod == "core" ? WarpEngine : WarpEngine.const_get(WarpEngine.loader.inflector.camelize(mod, dir)) ]
      end
    end

    # Returns the ActiveAdmin directories of the modules
    # (<tt>app/modules/MODULE/active_admin</tt>).
    def self.active_admin_dirs
      Dir.glob(File.join(WarpEngine::MODULES_DIR, "*", WarpEngine::ACTIVE_ADMIN_LAYER)).sort
    end

    initializer "warp_engine.portable_migrations" do
      ActiveSupport.on_load(:active_record_sqlite3adapter) { WarpEngine::PortableMigrations.install(self) }
      ActiveSupport.on_load(:active_record_postgresqladapter) { WarpEngine::PortableMigrations.install(self) }
    end

    initializer "warp_engine.append_migrations" do |app|
      unless app.root.to_s.start_with?(root.to_s)
        config.paths["db/migrate"].expanded.each do |path|
          app.config.paths["db/migrate"] << path
        end
      end
    end

    config.after_initialize do
      WarpEngine::Admin::Api::Mcp.ensure_available! if WarpEngine.config.admin_api.mcp?
      WarpEngine::Feeds.validate!
      WarpEngine::Sync.config.validate!.each { |warning| Rails.logger.warn("[WarpEngine] #{warning}") }
      WarpEngine::Forks.config.validate!.each { |warning| Rails.logger.warn("[WarpEngine] #{warning}") }
      WarpEngine::ActivityPub.config.validate!.each { |warning| Rails.logger.warn("[WarpEngine] #{warning}") }
      Array(WarpEngine.config.deprecations).each { |warning| Rails.logger.warn("[WarpEngine] DEPRECATION: #{warning}") }
    end

    initializer "warp_engine.feeds" do
      WarpEngine::Catalog::Event::NOTIFICATIONS.each do |name|
        ActiveSupport::Notifications.subscribe(name) do |*, payload|
          event = WarpEngine::Catalog::Event.from_notification(name, payload)
          WarpEngine::Feeds.dispatch(event) if event
        rescue StandardError => e
          Rails.logger.error("[WarpEngine::Feeds] #{name}: #{e.class}: #{e.message}")
        end
      end
    end

    initializer "warp_engine.publish_hooks" do
      ActiveSupport::Notifications.subscribe("warp_engine.publish") do |*, payload|
        release = payload[:release]
        if release.respond_to?(:dev?) && release.dev? && WarpEngine.scm.configured?
          WarpEngine::Ci::PreviewCommentJob.perform_later(release.id)
        end
        software = payload[:software]
        WarpEngine::Catalog::SourceVerifyJob.perform_later(software.source.id) if software.is_a?(WarpEngine::Catalog::Software) && software.source&.public.nil?
      rescue StandardError => e
        Rails.logger.error("[WarpEngine] after publish: #{e.class}: #{e.message}")
      end
    end

    initializer "warp_engine.active_admin" do |app|
      if defined?(ActiveAdmin)
        Engine.active_admin_dirs.each do |admin_dir|
          ActiveAdmin.application.load_paths << admin_dir
          app.config.watchable_dirs[admin_dir] = [ :rb ]
        end
        app.config.assets.precompile += %w[warp_engine/admin.css warp_engine/admin.js] if app.config.respond_to?(:assets)
      end
    end

    config.after_initialize do
      if defined?(ActiveAdmin) && ActiveAdmin.application.respond_to?(:register_stylesheet)
        ActiveAdmin.application.register_stylesheet "warp_engine/admin.css"
        ActiveAdmin.application.register_javascript "warp_engine/admin.js"
      end
    end
  end
end
