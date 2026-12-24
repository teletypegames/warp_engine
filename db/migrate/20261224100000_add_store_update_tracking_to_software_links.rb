class AddStoreUpdateTrackingToSoftwareLinks < ActiveRecord::Migration[8.1]
  def change
    add_column :software_links, :track_updates, :boolean, null: false, default: false
    add_column :software_links, :carried_release_id, :bigint, unsigned: true
    add_column :software_links, :carried_at, :datetime, precision: 3
    add_index :software_links, :track_updates, name: "idx_software_links_track_updates"
  end
end
