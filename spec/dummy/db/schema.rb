# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_14_190002) do
  create_table "ap_actors", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: 3
    t.datetime "deleted_at", precision: 3
    t.boolean "enabled", default: true, null: false
    t.string "handle", limit: 64, null: false
    t.string "kind", limit: 16, default: "software", null: false
    t.text "private_key"
    t.text "public_key"
    t.bigint "software_id", unsigned: true
    t.datetime "updated_at", precision: 3
    t.index ["handle"], name: "idx_ap_actors_handle", unique: true
    t.index ["software_id"], name: "idx_ap_actors_software", unique: true
  end

  create_table "ap_blocked_domains", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: 3
    t.string "domain", null: false
    t.string "reason"
    t.datetime "updated_at", precision: 3
    t.index ["domain"], name: "idx_ap_blocked_domains_domain", unique: true
  end

  create_table "ap_deliveries", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "activity_type", limit: 32, null: false
    t.string "activity_uri", limit: 512
    t.bigint "ap_actor_id", unsigned: true
    t.integer "attempts", default: 0, null: false
    t.datetime "created_at", precision: 3
    t.datetime "delivered_at", precision: 3
    t.integer "http_status"
    t.string "inbox", limit: 512, null: false
    t.string "message", limit: 512
    t.text "payload", null: false
    t.string "status", limit: 16, default: "queued", null: false
    t.datetime "updated_at", precision: 3
    t.index ["created_at"], name: "idx_ap_deliveries_created"
    t.index ["status"], name: "idx_ap_deliveries_status"
  end

  create_table "ap_followers", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "actor_uri", limit: 512, null: false
    t.bigint "ap_actor_id", null: false, unsigned: true
    t.datetime "created_at", precision: 3
    t.string "domain", null: false
    t.string "inbox", limit: 512, null: false
    t.string "shared_inbox", limit: 512
    t.datetime "updated_at", precision: 3
    t.index ["ap_actor_id", "actor_uri"], name: "idx_ap_followers_actor_uri", unique: true
    t.index ["domain"], name: "idx_ap_followers_domain"
  end

  create_table "ap_notes", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "announces_count", default: 0, null: false
    t.bigint "ap_actor_id", null: false, unsigned: true
    t.datetime "created_at", precision: 3
    t.datetime "deleted_at", precision: 3
    t.boolean "delivered", default: false, null: false
    t.integer "likes_count", default: 0, null: false
    t.datetime "published_at", precision: 3, null: false
    t.bigint "release_id", null: false, unsigned: true
    t.datetime "updated_at", precision: 3
    t.index ["ap_actor_id", "published_at"], name: "idx_ap_notes_actor_published"
    t.index ["ap_actor_id", "release_id"], name: "idx_ap_notes_actor_release", unique: true
    t.index ["release_id"], name: "idx_ap_notes_release"
  end

  create_table "ap_reactions", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "activity_uri", limit: 512
    t.string "actor_uri", limit: 512, null: false
    t.bigint "ap_note_id", null: false, unsigned: true
    t.datetime "created_at", precision: 3
    t.string "kind", limit: 16, null: false
    t.datetime "updated_at", precision: 3
    t.index ["actor_uri"], name: "idx_ap_reactions_actor"
    t.index ["ap_note_id", "kind", "actor_uri"], name: "idx_ap_reactions_unique", unique: true
  end

  create_table "ap_remote_actors", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: 3
    t.datetime "fetched_at", precision: 3
    t.string "handle"
    t.string "inbox", limit: 512
    t.string "key_id", limit: 512
    t.text "public_key"
    t.string "shared_inbox", limit: 512
    t.datetime "updated_at", precision: 3
    t.string "uri", limit: 512, null: false
    t.index ["key_id"], name: "idx_ap_remote_actors_key"
    t.index ["uri"], name: "idx_ap_remote_actors_uri", unique: true
  end

  create_table "ap_remote_follows", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "actor_uri", limit: 512, null: false
    t.datetime "created_at", precision: 3
    t.datetime "deleted_at", precision: 3
    t.string "engine_url"
    t.string "follow_uri", limit: 512
    t.string "handle"
    t.string "inbox", limit: 512
    t.string "last_error", limit: 512
    t.string "status", limit: 16, default: "pending", null: false
    t.datetime "updated_at", precision: 3
    t.index ["actor_uri"], name: "idx_ap_remote_follows_actor", unique: true
  end

  create_table "ap_remote_releases", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "actor_uri", limit: 512
    t.bigint "ap_remote_follow_id", null: false, unsigned: true
    t.json "assets"
    t.string "channel", limit: 16
    t.datetime "created_at", precision: 3
    t.datetime "deleted_at", precision: 3
    t.boolean "hidden", default: false, null: false
    t.string "image_url", limit: 512
    t.text "notes"
    t.string "object_uri", limit: 512, null: false
    t.string "page_url", limit: 512
    t.string "platform", limit: 128
    t.string "play_url", limit: 512
    t.datetime "published_at", precision: 3
    t.string "software_name", limit: 128, null: false
    t.string "title"
    t.datetime "updated_at", precision: 3
    t.string "version", limit: 64, null: false
    t.index ["ap_remote_follow_id", "published_at"], name: "idx_ap_remote_releases_follow"
    t.index ["object_uri"], name: "idx_ap_remote_releases_object", unique: true
  end

  create_table "application_tokens", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: 3
    t.datetime "deleted_at", precision: 3
    t.datetime "expires_at", precision: 3
    t.datetime "last_used_at", precision: 3
    t.string "name", limit: 128, null: false
    t.bigint "owner_id", null: false, unsigned: true
    t.string "owner_type", limit: 128, null: false
    t.json "scopes"
    t.string "token_digest", limit: 64, null: false
    t.string "token_prefix", limit: 12, null: false
    t.boolean "unrestricted", default: false, null: false
    t.datetime "updated_at", precision: 3
    t.index ["deleted_at"], name: "idx_application_tokens_deleted_at"
    t.index ["owner_type", "owner_id"], name: "idx_application_tokens_owner"
    t.index ["token_digest"], name: "idx_application_tokens_token_digest", unique: true
  end

  create_table "audience_rules", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.json "allow"
    t.datetime "created_at", precision: 3
    t.json "deny"
    t.string "key", limit: 32, null: false
    t.datetime "updated_at", precision: 3
    t.index ["key"], name: "idx_audience_rules_key", unique: true
  end

  create_table "ci_repositories", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.datetime "created_at", precision: 3
    t.datetime "deleted_at", precision: 3
    t.datetime "last_pipeline_at", precision: 3
    t.string "last_pipeline_status", limit: 32
    t.string "platform", limit: 32, null: false
    t.string "repo_name", limit: 128, null: false
    t.string "repo_owner", limit: 128, null: false
    t.bigint "software_id", unsigned: true
    t.datetime "updated_at", precision: 3
    t.bigint "woodpecker_repo_id", null: false, unsigned: true
    t.index ["deleted_at"], name: "idx_ci_repositories_deleted"
    t.index ["repo_owner", "repo_name"], name: "idx_ci_repositories_owner_name", unique: true
    t.index ["software_id"], name: "idx_ci_repositories_software"
    t.index ["woodpecker_repo_id"], name: "idx_ci_repositories_wp_id", unique: true
  end

  create_table "client_configs", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.json "allowed_tags"
    t.string "client", limit: 32, null: false
    t.datetime "created_at", precision: 3
    t.json "denied_tags"
    t.json "logo_urls"
    t.string "name"
    t.string "pinned_version", limit: 64
    t.string "software_name", limit: 128
    t.string "store_key", limit: 64
    t.string "subfolder", limit: 128
    t.datetime "updated_at", precision: 3
    t.index ["client"], name: "idx_client_configs_client", unique: true
  end

  create_table "device_grants", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "application_token_id", unsigned: true
    t.datetime "approved_at", precision: 3
    t.string "client_name", limit: 128
    t.datetime "created_at", precision: 3
    t.datetime "denied_at", precision: 3
    t.string "device_code", limit: 64, null: false
    t.datetime "expires_at", precision: 3, null: false
    t.string "issued_token", limit: 64
    t.json "scopes"
    t.bigint "subject_id", unsigned: true
    t.string "subject_type", limit: 128
    t.datetime "updated_at", precision: 3
    t.string "user_code", limit: 16, null: false
    t.index ["device_code"], name: "idx_device_grants_device_code", unique: true
    t.index ["expires_at"], name: "idx_device_grants_expires_at"
    t.index ["user_code"], name: "idx_device_grants_user_code", unique: true
  end

  create_table "downloads", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "client_id", limit: 100
    t.datetime "created_at", precision: 3
    t.datetime "deleted_at", precision: 3
    t.string "feed", limit: 32
    t.string "file_path", null: false
    t.string "ip_address"
    t.string "referer", limit: 500
    t.bigint "release_id", unsigned: true
    t.datetime "updated_at", precision: 3
    t.string "user_agent", limit: 500
    t.index ["deleted_at"], name: "idx_downloads_deleted_at"
    t.index ["feed"], name: "index_downloads_on_feed"
    t.index ["file_path"], name: "index_downloads_on_file_path"
    t.index ["release_id"], name: "index_downloads_on_release_id"
  end

  create_table "feed_deliveries", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "attempts", default: 0, null: false
    t.datetime "created_at", precision: 3
    t.string "direction", limit: 16, default: "outbound", null: false
    t.string "event", limit: 24
    t.string "feed_key", limit: 32, null: false
    t.integer "http_status"
    t.string "message", limit: 512
    t.string "recipient", limit: 512
    t.bigint "release_id", unsigned: true
    t.bigint "software_id", unsigned: true
    t.string "status", limit: 16, default: "queued", null: false
    t.string "subject"
    t.datetime "updated_at", precision: 3
    t.index ["created_at"], name: "idx_feed_deliveries_created"
    t.index ["feed_key", "created_at"], name: "idx_feed_deliveries_feed_created"
    t.index ["feed_key", "status", "software_id"], name: "idx_feed_deliveries_feed_status_software"
  end

  create_table "feed_publications", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: 3
    t.string "feed_key", limit: 32, null: false
    t.datetime "published_at", precision: 3
    t.bigint "release_id", unsigned: true
    t.string "remote_id", limit: 128
    t.string "remote_status", limit: 32
    t.string "remote_url", limit: 512
    t.bigint "software_id", null: false, unsigned: true
    t.datetime "updated_at", precision: 3
    t.string "version", limit: 64
    t.index ["feed_key", "software_id"], name: "idx_feed_publications_feed_software", unique: true
  end

  create_table "feed_settings", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: 3
    t.string "feed_key", limit: 32, null: false
    t.string "publish_mode", limit: 16
    t.datetime "updated_at", precision: 3
    t.index ["feed_key"], name: "idx_feed_settings_feed", unique: true
  end

  create_table "feed_software_metadata", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: 3
    t.json "data"
    t.string "feed_key", limit: 32, null: false
    t.bigint "software_id", null: false, unsigned: true
    t.datetime "updated_at", precision: 3
    t.index ["feed_key", "software_id"], name: "idx_feed_software_metadata_feed_software", unique: true
  end

  create_table "images", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "content_type", default: "application/octet-stream", null: false
    t.datetime "created_at", null: false
    t.datetime "deleted_at", precision: 3
    t.string "filename", null: false
    t.string "original_filename", null: false
    t.datetime "updated_at", null: false
    t.index ["deleted_at"], name: "idx_images_deleted_at"
  end

  create_table "local_providers", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: 3, null: false
    t.string "key", limit: 64, null: false
    t.text "last_error"
    t.string "role", limit: 32, null: false
    t.text "secrets"
    t.json "settings"
    t.string "state", limit: 16, default: "off", null: false
    t.datetime "updated_at", precision: 3, null: false
    t.index ["key"], name: "idx_local_providers_key", unique: true
  end

  create_table "local_tasks", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: 3, null: false
    t.text "error"
    t.string "kind", limit: 16, null: false
    t.json "result"
    t.string "state", limit: 16, default: "queued", null: false
    t.json "steps"
    t.string "target", limit: 128, null: false
    t.datetime "updated_at", precision: 3, null: false
    t.index ["created_at"], name: "idx_local_tasks_created"
  end

  create_table "platform_links", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: 3
    t.datetime "deleted_at", precision: 3
    t.string "name", limit: 128
    t.string "platform", limit: 128
    t.integer "position", default: 0, null: false
    t.datetime "updated_at", precision: 3
    t.string "url"
    t.index ["deleted_at"], name: "idx_platform_links_deleted_at"
    t.index ["platform"], name: "idx_platform_links_platform"
  end

  create_table "release_assets", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: 3, null: false
    t.datetime "deleted_at", precision: 3
    t.string "kind", limit: 32, null: false
    t.string "path", null: false
    t.bigint "release_id", null: false, unsigned: true
    t.datetime "updated_at", precision: 3, null: false
    t.index ["deleted_at"], name: "idx_release_assets_deleted_at"
    t.index ["path"], name: "idx_release_assets_path"
    t.index ["release_id", "kind"], name: "idx_release_assets_release_kind", unique: true
  end

  create_table "releases", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "channel", limit: 16, default: "stable", null: false
    t.string "commit_sha", limit: 64
    t.datetime "created_at", precision: 3
    t.datetime "deleted_at", precision: 3
    t.text "notes"
    t.string "origin", limit: 8, default: "ci", null: false
    t.bigint "runtime_version_id", unsigned: true
    t.bigint "software_id", unsigned: true
    t.bigint "sync_peer_id", unsigned: true
    t.datetime "updated_at", precision: 3
    t.string "version", limit: 64
    t.string "web_binding", limit: 32
    t.json "web_options"
    t.index ["channel"], name: "idx_releases_channel"
    t.index ["commit_sha"], name: "idx_releases_commit_sha"
    t.index ["deleted_at"], name: "idx_releases_deleted_at"
    t.index ["runtime_version_id"], name: "idx_releases_runtime_version_id"
    t.index ["software_id"], name: "idx_releases_software_id"
  end

  create_table "runtime_components", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: 3
    t.string "key", limit: 64, null: false
    t.string "kind", limit: 32, null: false
    t.bigint "runtime_version_id", null: false, unsigned: true
    t.datetime "updated_at", precision: 3
    t.index ["runtime_version_id", "kind", "key"], name: "idx_runtime_components_version_kind_key", unique: true
  end

  create_table "runtime_versions", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: 3
    t.datetime "deleted_at", precision: 3
    t.json "files"
    t.string "name", limit: 32, null: false
    t.string "path", null: false
    t.bigint "size_bytes", default: 0, null: false
    t.string "source", limit: 16, null: false
    t.datetime "updated_at", precision: 3
    t.string "version", limit: 64, null: false
    t.index ["deleted_at"], name: "idx_runtime_versions_deleted_at"
    t.index ["name", "version"], name: "idx_runtime_versions_name_version", unique: true
  end

  create_table "software_forks", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "checked_at", precision: 3
    t.datetime "created_at", precision: 3
    t.datetime "deleted_at", precision: 3
    t.string "engine_url", null: false
    t.string "last_error", limit: 512
    t.string "name", limit: 128, null: false
    t.bigint "software_id", null: false, unsigned: true
    t.string "status", limit: 16, default: "pending", null: false
    t.string "title"
    t.datetime "updated_at", precision: 3
    t.index ["software_id", "engine_url", "name"], name: "idx_software_forks_engine_name", unique: true
    t.index ["status"], name: "idx_software_forks_status"
  end

  create_table "software_images", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "image_id", null: false
    t.boolean "is_default", default: false, null: false
    t.string "origin", limit: 8, default: "local", null: false
    t.integer "position", default: 0, null: false
    t.bigint "software_id", null: false, unsigned: true
    t.datetime "updated_at", null: false
    t.index ["image_id"], name: "fk_rails_a456fbc278"
    t.index ["software_id", "image_id"], name: "index_software_images_on_software_id_and_image_id", unique: true
    t.index ["software_id", "position"], name: "index_software_images_on_software_id_and_position"
  end

  create_table "software_links", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: 3
    t.datetime "deleted_at", precision: 3
    t.string "kind", limit: 16, default: "link", null: false
    t.string "label", limit: 128
    t.bigint "software_id", unsigned: true
    t.string "storefront", limit: 32
    t.datetime "updated_at", precision: 3
    t.string "url"
    t.index ["deleted_at"], name: "idx_software_links_deleted_at"
    t.index ["software_id", "storefront"], name: "idx_software_links_software_storefront"
    t.index ["software_id"], name: "idx_software_links_software_id"
  end

  create_table "software_sources", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: 3
    t.datetime "deleted_at", precision: 3
    t.boolean "public"
    t.string "ref"
    t.bigint "software_id", null: false, unsigned: true
    t.datetime "updated_at", precision: 3
    t.string "url"
    t.datetime "verified_at", precision: 3
    t.string "verify_error", limit: 512
    t.index ["deleted_at"], name: "idx_software_sources_deleted_at"
    t.index ["software_id"], name: "idx_software_sources_software_id"
  end

  create_table "software_taggings", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: 3
    t.bigint "software_id", null: false, unsigned: true
    t.string "tag_key", limit: 32, null: false
    t.datetime "updated_at", precision: 3
    t.string "value_key", limit: 32, null: false
    t.index ["software_id", "tag_key"], name: "idx_software_taggings_software_tag", unique: true
    t.index ["tag_key", "value_key"], name: "idx_software_taggings_tag_value"
  end

  create_table "softwares", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "app", limit: 16
    t.string "author"
    t.datetime "created_at", precision: 3
    t.datetime "deleted_at", precision: 3
    t.text "desc"
    t.string "directory_name", limit: 32
    t.json "disabled_kinds"
    t.string "fork_of_engine"
    t.string "fork_of_name", limit: 128
    t.string "fork_of_repo", limit: 512
    t.string "fork_of_version", limit: 64
    t.boolean "forks_allowed", default: true, null: false
    t.boolean "highlighted", default: false
    t.string "license", limit: 128
    t.string "name", limit: 128
    t.bigint "owner_id", unsigned: true
    t.string "owner_type", limit: 128
    t.string "platform", limit: 128
    t.string "site"
    t.text "story"
    t.boolean "sync_enabled"
    t.string "title"
    t.datetime "updated_at", precision: 3
    t.index ["deleted_at"], name: "idx_softwares_deleted_at"
    t.index ["fork_of_engine", "fork_of_name"], name: "idx_softwares_fork_of"
    t.index ["name"], name: "idx_softwares_name", unique: true
    t.index ["owner_type", "owner_id"], name: "idx_softwares_owner"
  end

  create_table "sync_events", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "attempt"
    t.bigint "bytes"
    t.datetime "created_at", precision: 3
    t.string "direction", limit: 16, null: false
    t.integer "duration_ms"
    t.integer "files_count"
    t.integer "http_status"
    t.text "message"
    t.string "platform", limit: 32
    t.bigint "release_id", unsigned: true
    t.bigint "software_id", unsigned: true
    t.string "software_name"
    t.string "status", limit: 16, null: false
    t.string "step"
    t.bigint "sync_peer_id", unsigned: true
    t.string "token_prefix", limit: 12
    t.datetime "updated_at", precision: 3
    t.string "version", limit: 128
    t.index ["created_at"], name: "idx_sync_events_created_at"
    t.index ["software_id", "created_at"], name: "idx_sync_events_software_id_created"
    t.index ["software_name", "created_at"], name: "idx_sync_events_software_created"
    t.index ["sync_peer_id", "created_at"], name: "idx_sync_events_peer_created"
  end

  create_table "sync_peers", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.json "allowed_channels"
    t.datetime "created_at", precision: 3
    t.bigint "created_by_id", unsigned: true
    t.string "created_by_type", limit: 128
    t.datetime "deleted_at", precision: 3
    t.boolean "inbound_enabled", default: true, null: false
    t.bigint "inbound_token_id", unsigned: true
    t.string "label", limit: 128, null: false
    t.text "last_error"
    t.datetime "last_synced_at", precision: 3
    t.boolean "outbound_enabled", default: true, null: false
    t.text "secret"
    t.string "secret_prefix", limit: 12
    t.string "transport", limit: 32, default: "http", null: false
    t.json "transport_options"
    t.datetime "updated_at", precision: 3
    t.index ["created_by_type", "created_by_id"], name: "idx_sync_peers_created_by"
    t.index ["deleted_at"], name: "idx_sync_peers_deleted_at"
  end

  create_table "test_owners", id: { type: :bigint, unsigned: true }, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.datetime "created_at", precision: 3
    t.string "name", limit: 128
    t.datetime "updated_at", precision: 3
  end

  add_foreign_key "ap_actors", "softwares", name: "fk_softwares_ap_actors", on_delete: :cascade
  add_foreign_key "ap_followers", "ap_actors", name: "fk_ap_actors_ap_followers", on_delete: :cascade
  add_foreign_key "ap_notes", "ap_actors", name: "fk_ap_actors_ap_notes", on_delete: :cascade
  add_foreign_key "ap_reactions", "ap_notes", name: "fk_ap_notes_ap_reactions", on_delete: :cascade
  add_foreign_key "ap_remote_releases", "ap_remote_follows", name: "fk_ap_remote_follows_ap_remote_releases", on_delete: :cascade
  add_foreign_key "ci_repositories", "softwares", name: "fk_ci_repositories_software", on_delete: :nullify
  add_foreign_key "downloads", "releases", name: "fk_downloads_release", on_delete: :nullify
  add_foreign_key "release_assets", "releases", name: "fk_releases_release_assets", on_delete: :cascade
  add_foreign_key "releases", "runtime_versions", name: "fk_runtime_versions_releases", on_delete: :nullify
  add_foreign_key "releases", "softwares", name: "fk_softwares_releases", on_delete: :cascade
  add_foreign_key "runtime_components", "runtime_versions", name: "fk_runtime_versions_components", on_delete: :cascade
  add_foreign_key "software_forks", "softwares", name: "fk_softwares_software_forks", on_delete: :cascade
  add_foreign_key "software_images", "images"
  add_foreign_key "software_images", "softwares", on_delete: :cascade
  add_foreign_key "software_links", "softwares", name: "fk_softwares_software_links", on_delete: :cascade
  add_foreign_key "software_sources", "softwares", name: "fk_softwares_software_sources", on_delete: :cascade
  add_foreign_key "sync_events", "sync_peers", name: "fk_sync_peers_events", on_delete: :nullify
end
