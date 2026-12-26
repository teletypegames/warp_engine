class DropStorefrontsFromSoftwareLinks < ActiveRecord::Migration[8.1]
  def change
    remove_index :software_links, column: [ :software_id, :storefront ], name: "idx_software_links_software_storefront"
    remove_index :software_links, column: :track_updates, name: "idx_software_links_track_updates"
    remove_column :software_links, :kind, :string, limit: 16, null: false, default: "link"
    remove_column :software_links, :storefront, :string, limit: 32
    remove_column :software_links, :track_updates, :boolean, null: false, default: false
  end
end
