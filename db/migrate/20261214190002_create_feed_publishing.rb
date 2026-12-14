class CreateFeedPublishing < ActiveRecord::Migration[8.1]
  def change
    add_column :feed_deliveries, :event, :string, limit: 24
    add_index :feed_deliveries, [ :feed_key, :status, :software_id ], name: "idx_feed_deliveries_feed_status_software"

    create_table :feed_settings, id: { type: :bigint, unsigned: true } do |t|
      t.string :feed_key, limit: 32, null: false
      t.string :publish_mode, limit: 16
      t.timestamps precision: 3, null: true
      t.index :feed_key, unique: true, name: "idx_feed_settings_feed"
    end

    create_table :feed_publications, id: { type: :bigint, unsigned: true } do |t|
      t.string :feed_key, limit: 32, null: false
      t.bigint :software_id, unsigned: true, null: false
      t.bigint :release_id, unsigned: true
      t.string :version, limit: 64
      t.string :remote_id, limit: 128
      t.string :remote_url, limit: 512
      t.string :remote_status, limit: 32
      t.datetime :published_at, precision: 3
      t.timestamps precision: 3, null: true
      t.index [ :feed_key, :software_id ], unique: true, name: "idx_feed_publications_feed_software"
    end

    create_table :feed_software_metadata, id: { type: :bigint, unsigned: true } do |t|
      t.string :feed_key, limit: 32, null: false
      t.bigint :software_id, unsigned: true, null: false
      t.json :data
      t.timestamps precision: 3, null: true
      t.index [ :feed_key, :software_id ], unique: true, name: "idx_feed_software_metadata_feed_software"
    end
  end
end
