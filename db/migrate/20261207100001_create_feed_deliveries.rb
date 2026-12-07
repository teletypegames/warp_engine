class CreateFeedDeliveries < ActiveRecord::Migration[8.1]
  def change
    create_table :feed_deliveries, id: { type: :bigint, unsigned: true } do |t|
      t.string :feed_key, limit: 32, null: false
      t.string :direction, limit: 16, null: false, default: "outbound"
      t.string :recipient, limit: 512
      t.bigint :software_id, unsigned: true
      t.bigint :release_id, unsigned: true
      t.string :subject, limit: 255
      t.string :status, limit: 16, null: false, default: "queued"
      t.integer :http_status
      t.string :message, limit: 512
      t.integer :attempts, null: false, default: 0
      t.timestamps precision: 3, null: true
      t.index [ :feed_key, :created_at ], name: "idx_feed_deliveries_feed_created"
      t.index :created_at, name: "idx_feed_deliveries_created"
    end
  end
end
