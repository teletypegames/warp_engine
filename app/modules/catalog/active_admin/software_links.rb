ActiveAdmin.register WarpEngine::Catalog::SoftwareLink, as: "Link" do
  permit_params :software_id, :label, :url, :kind, :storefront, :track_updates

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
    column :kind
    column :storefront
    column(:track_updates) { |link| link.store? ? (link.track_updates? ? "yes" : "no") : "" }
    column(:url) { |link| link_to link.url, link.url, target: "_blank" }
    column :created_at
    actions
  end

  form do |f|
    f.inputs do
      f.input :label
      f.input :url
      f.input :kind, as: :select, collection: WarpEngine::Catalog::SoftwareLink::KINDS, include_blank: false
      f.input :storefront, as: :select, collection: WarpEngine::Catalog::Storefronts.all.map { |s| [ s.label, s.key ] }
      f.input :track_updates, as: :boolean, label: "Track updates (a new release is carried to this store by hand)"
    end
    f.actions
  end

  show do
    attributes_table do
      row :id
      row :label
      row :kind
      row :storefront
      row :track_updates
      row(:carried_release) { |link| link.carried_release && link_to(link.carried_release.version, admin_release_path(link.carried_release)) }
      row :carried_at
      row(:url) { |link| link_to link.url, link.url, target: "_blank" }
      row :created_at
      row :updated_at
    end
  end
end
