ActiveAdmin.register WarpEngine::Catalog::SoftwareLink, as: "Link" do
  permit_params :software_id, :label, :url, :store, :base_url

  menu false

  batch_action :destroy, confirm: "Delete the selected records?" do |ids|
    scoped_collection.where(id: ids).find_each(&:soft_delete!)
    redirect_to collection_path, notice: "Deleted."
  end

  controller do
    # @implements CatalogAdmin::Controller

    def scoped_collection
      super.kept
    end

    def destroy
      resource.soft_delete!
      redirect_to collection_path, notice: "Deleted."
    end
  end

  index do
    selectable_column
    id_column
    column :label
    column :store
    column :base_url
    column(:url) { |link| link_to link.url, link.url, target: "_blank" }
    column :created_at
    actions
  end

  form do |f|
    f.inputs do
      f.input :label
      f.input :url
      f.input :store, label: "Store page"
      f.input :base_url, label: "Store base URL", hint: "The store's home, e.g. https://csdb.dk; empty: taken from the URL"
    end
    f.actions
  end

  show do
    attributes_table do
      row :id
      row :label
      row :store
      row :base_url
      row(:carried_release) { |link| link.carried_release && link_to(link.carried_release.version, admin_release_path(link.carried_release)) }
      row :carried_at
      row(:url) { |link| link_to link.url, link.url, target: "_blank" }
      row :created_at
      row :updated_at
    end
  end
end
