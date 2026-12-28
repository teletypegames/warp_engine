ActiveAdmin.register WarpEngine::Catalog::PlatformLink, as: "Platform Link" do
  permit_params :name, :url, :platform, :position

  menu parent: WarpEngine::Admin::Menu.parent(:catalog), label: proc { WarpEngine::Admin.t("platform_links.menu") }

  config.sort_order = "platform_asc"

  scope :all, default: true
  WarpEngine::Platform.all.each do |platform|
    scope(platform.label) { |scope| scope.where(platform: platform.name) }
  end

  batch_action :destroy, confirm: proc { WarpEngine::Admin.t("common.delete_selected") }, if: proc { authorized?(:destroy, WarpEngine::Catalog::PlatformLink) } do |ids|
    scoped_collection.where(id: ids).find_each(&:soft_delete!)
    redirect_to collection_path, notice: WarpEngine::Admin.t("common.deleted")
  end

  controller do
    # @implements CatalogAdmin::Controller

    def scoped_collection
      super.kept
    end

    def destroy
      resource.soft_delete!
      redirect_to collection_path, notice: WarpEngine::Admin.t("common.deleted")
    end
  end

  index do
    selectable_column
    id_column
    column :platform
    column :name
    column(:url) { |pl| link_to pl.url, pl.url, target: "_blank" }
    column :position
    column :created_at
    actions
  end

  filter :platform, as: :select, collection: WarpEngine::Platform.names
  filter :name

  form do |form|
    form.inputs do
      form.input :platform, as: :select, collection: WarpEngine::Platform.names
      form.input :name
      form.input :url
      form.input :position, as: :number, input_html: { min: 0 }
    end
    form.actions
  end

  show do
    attributes_table do
      row :id
      row :platform
      row :name
      row(:url) { |pl| link_to pl.url, pl.url, target: "_blank" }
      row :position
      row :created_at
      row :updated_at
    end
  end
end
