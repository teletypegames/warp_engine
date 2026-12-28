ActiveAdmin.register WarpEngine::Catalog::SoftwareLink, as: "Link" do
  permit_params do
    params[:action] == "create" ? %i[software_id label url] : %i[label url]
  end

  menu false

  batch_action :destroy, confirm: proc { WarpEngine::Admin.t("common.delete_selected") }, if: proc { authorized?(:destroy, WarpEngine::Catalog::SoftwareLink) } do |ids|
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
    column :label
    column(:store) { |link| link.store_base_url }
    column(:url) { |link| link_to link.url, link.url, target: "_blank" }
    column :created_at
    actions
  end

  form do |form|
    form.inputs do
      form.input :label, required: false, hint: WarpEngine::Admin.t("software_links.label_hint")
      form.input :url
    end
    form.actions
  end

  show do
    attributes_table do
      row :id
      row :label
      row(:store) { |link| link.store_base_url }
      row(:carried_release) { |link| link.carried_release && link_to(link.carried_release.version, admin_release_path(link.carried_release)) }
      row :carried_at
      row(:url) { |link| link_to link.url, link.url, target: "_blank" }
      row :created_at
      row :updated_at
    end
  end
end
