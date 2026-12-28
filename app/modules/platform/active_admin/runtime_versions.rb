ActiveAdmin.register WarpEngine::Platform::RuntimeVersion, as: "Runtime" do
  actions :index, :show

  menu parent: WarpEngine::Admin::Menu.parent(:platform), label: proc { WarpEngine::Admin.t("runtimes.menu") }

  config.sort_order = "name_asc"
  config.batch_actions = false

  controller do
    def scoped_collection # steep:ignore UndeclaredMethodDefinition
      super.kept.includes(:runtime_components) # steep:ignore FallbackAny
    end
  end

  index do
    id_column
    column :name
    column :version
    column :source
    column(WarpEngine::Admin.t("runtimes.components")) { |version| version.runtime_components.map { |component| "#{component.kind} #{component.key}" }.join(", ") }
    column(WarpEngine::Admin.t("common.size")) { |version| number_to_human_size(version.size_bytes) }
    column(WarpEngine::Admin.t("runtimes.releases")) { |version| version.releases.count }
    column(WarpEngine::Admin.t("runtimes.platforms")) { |version| version.runtime&.platforms&.join(", ") }
    column :created_at
    actions
  end

  filter :name
  filter :version
  filter :source, as: :select, collection: -> { WarpEngine::Platform::RuntimeVersion::SOURCES }

  show do
    attributes_table do
      row :name
      row :version
      row :source
      row :path
      row(WarpEngine::Admin.t("common.size")) { |version| number_to_human_size(version.size_bytes) }
      row(WarpEngine::Admin.t("runtimes.components")) { |version| version.runtime_components.map { |component| "#{component.kind} #{component.key}" }.join(", ") }
      row(WarpEngine::Admin.t("runtimes.platforms")) { |version| version.runtime&.platforms&.join(", ") }
      row :created_at
      row :updated_at
    end

    panel WarpEngine::Admin.t("runtimes.files") do
      table_for resource.file_digests.sort.map { |file, digest| { file: file, digest: digest } } do
        column(WarpEngine::Admin.t("common.file")) { |entry| entry[:file] }
        column("SHA-256") { |entry| content_tag(:code, entry[:digest]) }
      end
    end

    panel WarpEngine::Admin.t("runtimes.releases") do
      table_for resource.releases.includes(:software).order(created_at: :desc) do
        column(WarpEngine::Admin.t("common.software")) { |release| link_to(release.software.title, admin_software_path(release.software)) }
        column :version
        column :web_binding
      end
    end
  end
end
