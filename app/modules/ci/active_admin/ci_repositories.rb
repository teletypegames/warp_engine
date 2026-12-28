ActiveAdmin.register WarpEngine::Ci::Repository, as: "CI Repository" do
  actions :index, :show, :edit, :update

  permit_params :platform, :software_id

  menu parent: WarpEngine::Admin::Menu.parent(:platform), label: proc { WarpEngine::Admin.t("ci_repositories.menu") }

  config.sort_order = "repo_name_asc"
  config.batch_actions = false

  scope :all, default: true
  scope(:active)   { |s| s.where(active: true) }
  scope(:inactive) { |s| s.where(active: false) }

  WarpEngine::Platform.all.each do |platform|
    scope(platform.label) { |s| s.where(platform: platform.name) }
  end

  index do
    id_column
    column :repo_owner
    column :repo_name
    column :platform
    column(WarpEngine::Admin.t("common.software")) { |r| r.software ? link_to(r.software.title, admin_software_path(r.software)) : "-" }
    column(:active) { |r| status_tag(r.active ? "active" : "inactive", class: r.active ? "yes" : "no") }
    column(WarpEngine::Admin.t("ci_repositories.last_run")) { |r|
      if r.last_pipeline_status
        status_tag r.last_pipeline_status,
                   class: r.last_pipeline_status == "success" ? "yes" : "no"
      else
        "-"
      end
    }
    column :last_pipeline_at
    actions defaults: true do |repository|
      if repository.active && WarpEngine.ci.configured? && authorized?(:trigger, repository)
        item WarpEngine::Admin.t("ci_repositories.trigger"), trigger_admin_ci_repository_path(repository), method: :post, class: "member_link"
      end
    end
  end

  filter :repo_name
  filter :platform, as: :select, collection: -> { WarpEngine::Platform.names }
  filter :active

  form do |f|
    f.inputs do
      f.input :platform, as: :select, collection: -> { WarpEngine::Platform.names }
      f.input :software_id, as: :select,
              collection: WarpEngine::Catalog::SoftwareRepository.by_title.map { |s| [ s.title, s.id ] },
              include_blank: WarpEngine::Admin.t("ci_repositories.none"),
              hint: WarpEngine::Admin.t("ci_repositories.software_hint")
    end
    f.actions
  end

  sidebar :details, only: :show do
    attributes_table_for resource do
      row :id
      row(WarpEngine::Admin.t("ci_repositories.repo_id")) { |r| r.remote_repo_id }
      row :repo_owner
      row :repo_name
      row :platform
      row(WarpEngine::Admin.t("common.software")) { |r| r.software ? link_to(r.software.title, admin_software_path(r.software)) : "-" }
      row(:active) { |r| status_tag(r.active ? "active" : "inactive", class: r.active ? "yes" : "no") }
      row :last_pipeline_status
      row :last_pipeline_at
      row :created_at
      row :updated_at
    end
  end

  show do
    panel WarpEngine::Admin.t("ci_repositories.runs") do
      if !WarpEngine.ci.configured?
        para WarpEngine::Admin.t("ci_repositories.no_provider"),
             class: "we-muted"
      elsif !resource.active
        para WarpEngine::Admin.t("ci_repositories.inactive"), class: "we-muted"
      else
        begin
          runs = WarpEngine::Ci::RepositoryService.new.runs(resource, page: 1)
          if runs.any?
            table_for runs.first(10) do
              column(WarpEngine::Admin.t("ci_repositories.number")) { |r| r.number }
              column(WarpEngine::Admin.t("common.status")) { |r| status_tag r.status, class: r.success? ? "yes" : "no" }
              column(WarpEngine::Admin.t("ci_repositories.branch")) { |r| r.branch }
              column(WarpEngine::Admin.t("common.message")) { |r| r.message&.truncate(60) }
              column(WarpEngine::Admin.t("ci_repositories.created")) { |r| r.created_at ? r.created_at.strftime("%Y-%m-%d %H:%M") : "-" }
            end
          else
            para WarpEngine::Admin.t("ci_repositories.no_runs"), class: "we-muted"
          end
        rescue => e
          para WarpEngine::Admin.t("ci_repositories.runs_failed", error: e.message), style: "color:red;"
        end
      end
    end
  end

  member_action :trigger, method: :post do
    repository = WarpEngine::Ci::CiRepositoryRepository.find(params[:id])
    WarpEngine::Ci::RepositoryService.new.trigger(repository)
    redirect_to resource_path(repository), notice: WarpEngine::Admin.t("ci_repositories.triggered", name: repository.full_name)
  rescue => e
    redirect_to resource_path(repository), alert: WarpEngine::Admin.t("ci_repositories.trigger_failed", error: e.message)
  end

  collection_action :sync, method: [ :get, :post ] do
    if request.get?
      redirect_to collection_path
      return
    end
    result = WarpEngine::Ci::RepositorySyncService.new.sync_all
    redirect_to collection_path,
      notice: WarpEngine::Admin.t("ci_repositories.synced", created: result[:created].size, updated: result[:updated].size, deactivated: result[:deactivated].size)
  rescue => e
    redirect_to collection_path, alert: WarpEngine::Admin.t("ci_repositories.sync_failed", error: e.message)
  end

  action_item :sync_repos, only: :index do
    if WarpEngine.ci.configured? && authorized?(:sync, WarpEngine::Ci::Repository)
      link_to WarpEngine::Admin.t("ci_repositories.sync_from", ci: WarpEngine.ci.name), sync_admin_ci_repositories_path, method: :post
    end
  end

  controller do
    def scoped_collection # steep:ignore UndeclaredMethodDefinition
      super.kept.includes(:software) # steep:ignore FallbackAny
    end
  end
end
