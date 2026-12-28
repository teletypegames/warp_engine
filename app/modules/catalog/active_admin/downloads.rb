ActiveAdmin.register WarpEngine::Catalog::Download, as: "Download" do
  actions :index, :show

  menu parent: WarpEngine::Admin::Menu.parent(:catalog), label: proc { WarpEngine::Admin.t("downloads.menu") }

  scope :all, default: true
  scope(:today)           { |scope| scope.where("downloads.created_at >= ?", Date.current.beginning_of_day) }
  scope(:this_week)       { |scope| scope.where("downloads.created_at >= ?", 1.week.ago) }
  scope(:this_month)      { |scope| scope.where("downloads.created_at >= ?", 1.month.ago) }
  scope(:with_release)    { |scope| scope.where.not(release_id: nil) }
  scope(:without_release) { |scope| scope.where(release_id: nil) }

  config.sort_order = "created_at_desc"

  sidebar :summary, only: :index do
    summary = WarpEngine::Catalog::DownloadStatsService.new.summary
    dl style: "display:grid;grid-template-columns:1fr auto;gap:6px 12px;margin:0;" do
      dt { strong WarpEngine::Admin.t("common.total") }
      dd { b summary[:total].to_s }

      dt { strong WarpEngine::Admin.t("common.today") }
      dd { b summary[:today].to_s }

      dt { strong WarpEngine::Admin.t("downloads.this_week") }
      dd { b summary[:week].to_s }

      dt { strong WarpEngine::Admin.t("downloads.this_month") }
      dd { b summary[:month].to_s }
    end
  end

  sidebar :top_10_files, only: :index do
    table_for WarpEngine::Catalog::DownloadStatsService.new.top_files(limit: 10) do
      column(WarpEngine::Admin.t("common.file")) { |row| span row[:file_path].split("/").last, style: "font-family:monospace;font-size:11px;" }
      column(WarpEngine::Admin.t("common.dl")) { |row| row[:downloads] }
    end
  end

  sidebar :top_5_software, only: :index do
    rows = WarpEngine::Catalog::DownloadStatsService.new.top_softwares(limit: 5)
    if rows.any?
      table_for rows do
        column(WarpEngine::Admin.t("common.software")) { |row| row[:title] }
        column(WarpEngine::Admin.t("common.dl")) { |row| row[:downloads] }
      end
    else
      para WarpEngine::Admin.t("downloads.no_data"), class: "we-muted"
    end
  end

  index do
    id_column
    column(:file_path) { |download| span download.file_path.truncate(50), style: "font-family:monospace;font-size:12px;" }
    column(WarpEngine::Admin.t("common.software")) { |download| download.release&.software ? link_to(download.release.software.title, admin_software_path(download.release.software)) : "–" }
    column(WarpEngine::Admin.t("common.release"))  { |download| download.release&.version || "–" }
    column :ip_address
    column(WarpEngine::Admin.t("downloads.user_agent")) { |download| download.user_agent&.truncate(40) }
    column(WarpEngine::Admin.t("downloads.referer"))    { |download| download.referer&.truncate(40) }
    column(WarpEngine::Admin.t("common.feed"))     { |download| download.feed || "–" }
    column :created_at
  end

  filter :file_path_cont, label: proc { WarpEngine::Admin.t("downloads.file_path") }
  filter :release_software_title_cont, label: proc { WarpEngine::Admin.t("common.software") }
  filter :ip_address_cont, label: proc { WarpEngine::Admin.t("downloads.ip_address") }
  filter :user_agent_cont, label: proc { WarpEngine::Admin.t("downloads.user_agent") }
  filter :referer_cont, label: proc { WarpEngine::Admin.t("downloads.referer") }
  filter :feed, as: :select, collection: -> { WarpEngine::Catalog::DownloadRepository.feeds }
  filter :client_id_cont, label: proc { WarpEngine::Admin.t("downloads.client_id") }
  filter :created_at

  show do
    attributes_table do
      row :id
      row(:file_path) { |download| span download.file_path, style: "font-family:monospace;" }
      row(WarpEngine::Admin.t("common.software")) do |download|
        if download.release&.software
          link_to download.release.software.title, admin_software_path(download.release.software)
        else
          "–"
        end
      end
      row(WarpEngine::Admin.t("common.release")) do |download|
        if download.release
          link_to download.release.version, admin_software_release_path(download.release.software, download.release)
        else
          "–"
        end
      end
      row :ip_address
      row :user_agent
      row :referer
      row(:feed) { |download| download.feed || "–" }
      row(WarpEngine::Admin.t("downloads.client_id")) { |download| download.client_id || "–" }
      row :created_at
      row :updated_at
    end
  end

  controller do
    # @implements CatalogAdmin::Controller

    def scoped_collection
      super.kept.includes(release: :software)
    end
  end
end
