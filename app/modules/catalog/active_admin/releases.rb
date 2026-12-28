ActiveAdmin.register WarpEngine::Catalog::Release, as: "Release" do
  actions :index, :show

  menu false

  index do
    selectable_column
    id_column
    column(:software) { |release| link_to release.software.title, admin_software_path(release.software) }
    column :version
    column(:origin) { |release| release.synced? ? status_tag(WarpEngine::Admin.t("releases.from", peer: release.sync_peer&.label || "sync"), class: "no") : status_tag("ci", class: "yes") }
    column(:assets) { |release| release.release_assets.map(&:kind).sort.join(", ") }
    column :created_at
    actions only: [ :show ]
  end

  filter :version

  controller do
    # @implements CatalogAdmin::Controller

    def scoped_collection
      super.kept
    end
  end

  show do
    attributes_table do
      row :id
      row(:software) { |release| link_to release.software.title, admin_software_path(release.software) }
      row :version
      row(:origin) do |release|
        if release.synced?
          release.sync_peer ? link_to(WarpEngine::Admin.t("releases.from_sync", peer: release.sync_peer.label), admin_sync_peer_path(release.sync_peer)) : "sync"
        else
          WarpEngine::Admin.t("releases.published_here")
        end
      end
      row(WarpEngine::Admin.t("releases.plays_in")) do |release|
        if release.runtime_version
          link_to("#{release.web_binding} · #{release.runtime_version.label}", admin_runtime_path(release.runtime_version))
        else
          release.release_assets.any? { |asset| asset.kind == "html" } ? WarpEngine::Admin.t("releases.html_folder") : "-"
        end
      end
      row :created_at
      row :updated_at
    end

    panel WarpEngine::Admin.t("releases.assets") do
      if resource.release_assets.any?
        table_for resource.release_assets.order(:kind) do
          column :kind
          column(:path) { |asset| span asset.path, style: "font-family:monospace;font-size:12px;" }
        end
      else
        para WarpEngine::Admin.t("releases.no_assets"), class: "we-muted"
      end
    end

    if WarpEngine::Feeds::Sync.config.events? && resource.sync_events.exists?
      panel WarpEngine::Admin.t("common.sync") do
        table_for resource.sync_events.includes(:sync_peer).limit(20) do
          column(WarpEngine::Admin.t("common.when")) { |event| event.created_at }
          column(WarpEngine::Admin.t("common.peer")) { |event| event.sync_peer ? link_to(event.sync_peer.label, admin_sync_peer_path(event.sync_peer)) : "-" }
          column(WarpEngine::Admin.t("common.direction")) { |event| event.direction }
          column(WarpEngine::Admin.t("common.status")) { |event| status_tag event.status, class: event.succeeded? ? "yes" : (event.failed? ? "no" : nil) }
          column(WarpEngine::Admin.t("common.step")) { |event| event.step }
          column(WarpEngine::Admin.t("common.message")) { |event| event.message.to_s.truncate(100) }
        end
      end
    end

    panel WarpEngine::Admin.t("releases.by_file") do
      file_stats = WarpEngine::Catalog::DownloadStatsService.new.for_release(resource)

      if file_stats.any?
        div style: "margin-bottom:8px;" do
          strong WarpEngine::Admin.t("common.total_downloads")
          b file_stats.sum { |row| row[:downloads] }.to_s
        end

        table_for file_stats do
          column(WarpEngine::Admin.t("common.file")) { |row| span row[:file_path], style: "font-family:monospace;font-size:12px;" }
          column(WarpEngine::Admin.t("common.downloads")) { |row| row[:downloads] }
          column(WarpEngine::Admin.t("releases.last_download")) { |row| row[:last_download_at]&.strftime("%Y-%m-%d %H:%M") }
        end
      else
        para WarpEngine::Admin.t("releases.no_downloads"), class: "we-muted"
      end
    end
  end
end
