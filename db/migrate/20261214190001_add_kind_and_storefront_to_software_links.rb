class AddKindAndStorefrontToSoftwareLinks < ActiveRecord::Migration[8.1]
  def change
    add_column :software_links, :kind, :string, limit: 16, null: false, default: "link"
    add_column :software_links, :storefront, :string, limit: 32
    add_index :software_links, [ :software_id, :storefront ], name: "idx_software_links_software_storefront"
  end
end
