ActiveAdmin.register WarpEngine::Catalog::SoftwareLink, as: "Link" do
  permit_params :software_id, :label, :url, :kind, :storefront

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
    end
    f.actions
  end

  show do
    attributes_table do
      row :id
      row :label
      row :kind
      row :storefront
      row(:url) { |link| link_to link.url, link.url, target: "_blank" }
      row :created_at
      row :updated_at
    end
  end
end
