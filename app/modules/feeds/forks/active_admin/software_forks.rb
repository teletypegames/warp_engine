ActiveAdmin.register WarpEngine::Feeds::Forks::SoftwareFork, as: "Software Fork" do
  actions :index, :show, :destroy

  menu parent: WarpEngine::Admin::Menu.parent(:feeds), label: proc { WarpEngine::Admin.t("forks.menu") },
       if: -> { (WarpEngine::Feeds::Forks.accept_announcements? || WarpEngine::Feeds::Forks::SoftwareForkRepository.any_kept?) && authorized?(:read, WarpEngine::Feeds::Forks::SoftwareFork) }

  config.sort_order = "created_at_desc"
  config.batch_actions = false

  scope :all, default: true
  scope(:pending) { |scope| scope.where(status: "pending") }
  scope(:visible) { |scope| scope.where(status: "visible") }
  scope(:hidden)  { |scope| scope.where(status: "hidden") }
  scope(:gone)    { |scope| scope.where(status: "gone") }

  controller do
    def scoped_collection # steep:ignore UndeclaredMethodDefinition
      super.kept.includes(:software) # steep:ignore FallbackAny
    end

    def destroy # steep:ignore UndeclaredMethodDefinition
      resource.soft_delete! # steep:ignore NoMethod
      redirect_to collection_path, notice: WarpEngine::Admin.t("common.deleted") # steep:ignore NoMethod
    end
  end

  member_action :moderate, method: :post do
    status = params[:status].to_s
    if WarpEngine::Feeds::Forks::SoftwareFork::STATUSES.include?(status)
      resource.update!(status: status)
      redirect_back fallback_location: resource_path(resource), notice: "#{resource.name}: #{status}"
    else
      redirect_back fallback_location: resource_path(resource), alert: WarpEngine::Admin.t("forks.unknown_status", status: status)
    end
  end

  index do
    id_column
    column :created_at
    column(WarpEngine::Admin.t("common.software")) { |link| link.software ? link_to(link.software.name, admin_software_path(link.software)) : "—" }
    column(WarpEngine::Admin.t("forks.fork")) { |link| link_to(link.title.presence || link.name, link.engine_url, target: "_blank", rel: "noopener") }
    column(:engine_url)
    column(WarpEngine::Admin.t("common.status")) { |link| status_tag link.status, class: { "visible" => "yes", "gone" => "no" }[link.status] }
    column :checked_at
    column(WarpEngine::Admin.t("forks.moderate")) do |link|
      next unless authorized?(:moderate, link)

      safe_join((%w[visible hidden] - [ link.status ]).map do |status|
        link_to(status == "visible" ? WarpEngine::Admin.t("forks.show") : WarpEngine::Admin.t("forks.hide"), moderate_admin_software_fork_path(link, status: status), method: :post)
      end, " · ")
    end
    actions
  end

  filter :software, as: :select, collection: -> { WarpEngine::Catalog::SoftwareRepository.by_name.map { |software| [ software.name, software.id ] } }
  filter :status, as: :select, collection: WarpEngine::Feeds::Forks::SoftwareFork::STATUSES
  filter :engine_url_cont, label: proc { WarpEngine::Admin.t("forks.engine") }
  filter :created_at

  show title: proc { |link| link.title.presence || link.name } do
    attributes_table do
      row :id
      row :software
      row :engine_url
      row :name
      row :title
      row :status
      row :checked_at
      row :last_error
      row :created_at
      row :updated_at
    end
    next unless authorized?(:moderate, resource)

    para do
      safe_join((%w[visible hidden] - [ resource.status ]).map do |status|
        link_to(status == "visible" ? WarpEngine::Admin.t("forks.show_on_page") : WarpEngine::Admin.t("forks.hide"), moderate_admin_software_fork_path(resource, status: status), method: :post)
      end, " · ")
    end
  end
end
