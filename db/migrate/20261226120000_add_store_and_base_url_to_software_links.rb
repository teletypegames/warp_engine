class AddStoreAndBaseUrlToSoftwareLinks < ActiveRecord::Migration[8.1]
  def up
    add_column :software_links, :store, :boolean, null: false, default: false
    add_column :software_links, :base_url, :string
    execute "UPDATE software_links SET store = TRUE, base_url = SUBSTRING_INDEX(url, '/', 3) WHERE kind = 'store'"
    execute <<~SQL.squish
      UPDATE software_links
      JOIN feed_publications ON feed_publications.software_id = software_links.software_id AND feed_publications.remote_url = software_links.url
      SET software_links.carried_release_id = feed_publications.release_id, software_links.carried_at = feed_publications.published_at
      WHERE software_links.store = TRUE AND software_links.carried_release_id IS NULL
    SQL
  end

  def down
    remove_column :software_links, :base_url
    remove_column :software_links, :store
  end
end
