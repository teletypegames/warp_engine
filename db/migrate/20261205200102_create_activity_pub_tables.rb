class CreateActivityPubTables < ActiveRecord::Migration[8.1]
  def change
    create_table :ap_actors, id: { type: :bigint, unsigned: true } do |t|
      t.string :kind, limit: 16, null: false, default: "software"
      t.bigint :software_id, unsigned: true
      t.string :handle, limit: 64, null: false
      t.boolean :enabled, null: false, default: true
      t.text :public_key
      t.text :private_key
      t.datetime :deleted_at, precision: 3
      t.timestamps precision: 3, null: true
      t.index :handle, unique: true, name: "idx_ap_actors_handle"
      t.index :software_id, unique: true, name: "idx_ap_actors_software"
    end
    add_foreign_key :ap_actors, :softwares, name: "fk_softwares_ap_actors", on_delete: :cascade

    create_table :ap_followers, id: { type: :bigint, unsigned: true } do |t|
      t.bigint :ap_actor_id, unsigned: true, null: false
      t.string :actor_uri, limit: 512, null: false
      t.string :inbox, limit: 512, null: false
      t.string :shared_inbox, limit: 512
      t.string :domain, limit: 255, null: false
      t.timestamps precision: 3, null: true
      t.index [ :ap_actor_id, :actor_uri ], unique: true, name: "idx_ap_followers_actor_uri"
      t.index :domain, name: "idx_ap_followers_domain"
    end
    add_foreign_key :ap_followers, :ap_actors, name: "fk_ap_actors_ap_followers", on_delete: :cascade

    create_table :ap_notes, id: { type: :bigint, unsigned: true } do |t|
      t.bigint :ap_actor_id, unsigned: true, null: false
      t.bigint :release_id, unsigned: true, null: false
      t.datetime :published_at, precision: 3, null: false
      t.boolean :delivered, null: false, default: false
      t.integer :likes_count, null: false, default: 0
      t.integer :announces_count, null: false, default: 0
      t.datetime :deleted_at, precision: 3
      t.timestamps precision: 3, null: true
      t.index [ :ap_actor_id, :release_id ], unique: true, name: "idx_ap_notes_actor_release"
      t.index [ :ap_actor_id, :published_at ], name: "idx_ap_notes_actor_published"
      t.index :release_id, name: "idx_ap_notes_release"
    end
    add_foreign_key :ap_notes, :ap_actors, name: "fk_ap_actors_ap_notes", on_delete: :cascade

    create_table :ap_reactions, id: { type: :bigint, unsigned: true } do |t|
      t.bigint :ap_note_id, unsigned: true, null: false
      t.string :kind, limit: 16, null: false
      t.string :actor_uri, limit: 512, null: false
      t.string :activity_uri, limit: 512
      t.timestamps precision: 3, null: true
      t.index [ :ap_note_id, :kind, :actor_uri ], unique: true, name: "idx_ap_reactions_unique"
      t.index :actor_uri, name: "idx_ap_reactions_actor"
    end
    add_foreign_key :ap_reactions, :ap_notes, name: "fk_ap_notes_ap_reactions", on_delete: :cascade

    create_table :ap_deliveries, id: { type: :bigint, unsigned: true } do |t|
      t.bigint :ap_actor_id, unsigned: true
      t.string :activity_type, limit: 32, null: false
      t.string :activity_uri, limit: 512
      t.string :inbox, limit: 512, null: false
      t.text :payload, null: false
      t.string :status, limit: 16, null: false, default: "queued"
      t.integer :http_status
      t.string :message, limit: 512
      t.integer :attempts, null: false, default: 0
      t.datetime :delivered_at, precision: 3
      t.timestamps precision: 3, null: true
      t.index :status, name: "idx_ap_deliveries_status"
      t.index :created_at, name: "idx_ap_deliveries_created"
    end

    create_table :ap_remote_actors, id: { type: :bigint, unsigned: true } do |t|
      t.string :uri, limit: 512, null: false
      t.string :key_id, limit: 512
      t.text :public_key
      t.string :inbox, limit: 512
      t.string :shared_inbox, limit: 512
      t.string :handle, limit: 255
      t.datetime :fetched_at, precision: 3
      t.timestamps precision: 3, null: true
      t.index :uri, unique: true, name: "idx_ap_remote_actors_uri"
      t.index :key_id, name: "idx_ap_remote_actors_key"
    end

    create_table :ap_blocked_domains, id: { type: :bigint, unsigned: true } do |t|
      t.string :domain, limit: 255, null: false
      t.string :reason, limit: 255
      t.timestamps precision: 3, null: true
      t.index :domain, unique: true, name: "idx_ap_blocked_domains_domain"
    end

    create_table :ap_remote_follows, id: { type: :bigint, unsigned: true } do |t|
      t.string :actor_uri, limit: 512, null: false
      t.string :handle, limit: 255
      t.string :inbox, limit: 512
      t.string :engine_url, limit: 255
      t.string :status, limit: 16, null: false, default: "pending"
      t.string :follow_uri, limit: 512
      t.string :last_error, limit: 512
      t.datetime :deleted_at, precision: 3
      t.timestamps precision: 3, null: true
      t.index :actor_uri, unique: true, name: "idx_ap_remote_follows_actor"
    end

    create_table :ap_remote_releases, id: { type: :bigint, unsigned: true } do |t|
      t.bigint :ap_remote_follow_id, unsigned: true, null: false
      t.string :object_uri, limit: 512, null: false
      t.string :actor_uri, limit: 512
      t.string :software_name, limit: 128, null: false
      t.string :title, limit: 255
      t.string :version, limit: 64, null: false
      t.string :channel, limit: 16
      t.string :platform, limit: 128
      t.string :page_url, limit: 512
      t.string :play_url, limit: 512
      t.string :image_url, limit: 512
      t.text :notes
      t.json :assets
      t.datetime :published_at, precision: 3
      t.boolean :hidden, null: false, default: false
      t.datetime :deleted_at, precision: 3
      t.timestamps precision: 3, null: true
      t.index :object_uri, unique: true, name: "idx_ap_remote_releases_object"
      t.index [ :ap_remote_follow_id, :published_at ], name: "idx_ap_remote_releases_follow"
    end
    add_foreign_key :ap_remote_releases, :ap_remote_follows, name: "fk_ap_remote_follows_ap_remote_releases", on_delete: :cascade
  end
end
