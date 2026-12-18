class DropFeedSettings < ActiveRecord::Migration[8.1]
  def up
    drop_table :feed_settings, if_exists: true
  end

  def down
    create_table :feed_settings, id: { type: :bigint, unsigned: true } do |t|
      t.string :feed_key, limit: 32, null: false
      t.string :publish_mode, limit: 16
      t.timestamps precision: 3, null: true
      t.index :feed_key, unique: true, name: "idx_feed_settings_feed"
    end
  end
end
