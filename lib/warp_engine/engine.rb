module WarpEngine
  # The Rails engine. It isolates the WarpEngine namespace, appends its
  # migrations to the host's, loads the ActiveAdmin resources of +app/admin+
  # when ActiveAdmin is present together with their stylesheet and script
  # (<tt>warp_engine/admin.css</tt>, <tt>warp_engine/admin.js</tt>; registered on
  # ActiveAdmin 3, linked by the host on ActiveAdmin 4, which has no registry),
  # validates the feeds and the sync, fork and ActivityPub settings (and the
  # MCP dependency when enabled) after boot and logs the configuration's
  # deprecations. It turns every <tt>warp_engine.publish</tt>,
  # <tt>warp_engine.remove</tt> and <tt>warp_engine.software_images</tt>
  # notification into a WarpEngine::CatalogEvent for
  # WarpEngine::Feeds.dispatch (the static feeds are refreshed, the pushing
  # feeds queue their deliveries; a failure is logged, the publish stands),
  # and after a publish queues the preview comment of a development build
  # and the check of a new source link. It registers the
  # <tt>application/wasm</tt> MIME type the runtimes' files need, unless the
  # host did.
  class Engine < ::Rails::Engine
    isolate_namespace WarpEngine

    initializer "warp_engine.mime_types" do
      Mime::Type.register "application/wasm", :wasm unless Mime::Type.lookup_by_extension(:wasm)
    end

    initializer "warp_engine.ignore_admin_dir", before: :setup_main_autoloader do
      Rails.autoloaders.main.ignore(Engine.root.join("app/admin"))
    end

    initializer "warp_engine.portable_migrations" do
      require "warp_engine/portable_migrations"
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
      WarpEngine::AdminApi::Mcp.ensure_available! if WarpEngine.config.admin_api.mcp?
      WarpEngine::Feeds.validate!
      WarpEngine::Sync.config.validate!.each { |warning| Rails.logger.warn("[WarpEngine] #{warning}") }
      WarpEngine::Forks.config.validate!.each { |warning| Rails.logger.warn("[WarpEngine] #{warning}") }
      WarpEngine::ActivityPub.config.validate!.each { |warning| Rails.logger.warn("[WarpEngine] #{warning}") }
      Array(WarpEngine.config.deprecations).each { |warning| Rails.logger.warn("[WarpEngine] DEPRECATION: #{warning}") }
    end

    initializer "warp_engine.feeds" do
      WarpEngine::CatalogEvent::NOTIFICATIONS.each do |name|
        ActiveSupport::Notifications.subscribe(name) do |*, payload|
          event = WarpEngine::CatalogEvent.from_notification(name, payload)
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
          WarpEngine::PreviewCommentJob.perform_later(release.id)
        end
        software = payload[:software]
        WarpEngine::SourceVerifyJob.perform_later(software.source.id) if software.is_a?(WarpEngine::Software) && software.source&.public.nil?
      rescue StandardError => e
        Rails.logger.error("[WarpEngine] after publish: #{e.class}: #{e.message}")
      end
    end

    initializer "warp_engine.active_admin" do |app|
      if defined?(ActiveAdmin)
        admin_dir = Engine.root.join("app/admin").to_s
        ActiveAdmin.application.load_paths << admin_dir

        app.config.watchable_dirs[admin_dir] = [ :rb ]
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
