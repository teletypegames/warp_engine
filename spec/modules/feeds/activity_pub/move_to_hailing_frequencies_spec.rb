require "rails_helper"
require_relative "../../../support/activity_pub_helpers"
require WarpEngine::Engine.root.join("db/migrate/20261216230000_move_activity_pub_to_hailing_frequencies.rb").to_s

RSpec.describe MoveActivityPubToHailingFrequencies do
  include ActivityPubHelpers

  self.use_transactional_tests = false

  let(:connection) { ActiveRecord::Base.connection }
  let(:key) { OpenSSL::PKey::RSA.generate(2048) }

  before do
    configure_activity_pub
    create_old_tables
  end

  after do
    described_class::OLD_TABLES.each { |table| connection.drop_table(table, if_exists: true) }
    %i[hf_reactions hf_deliveries hf_followers hf_followings hf_inbounds hf_items hf_blocks hf_actors].each { |table| connection.execute("DELETE FROM #{table}") }
  end

  def create_old_tables
    connection.create_table(:ap_actors) do |t|
      t.bigint :software_id
      t.string :kind, null: false, default: "software"
      t.string :handle, null: false
      t.boolean :enabled, null: false, default: true
      t.text :public_key
      t.text :private_key
      t.datetime :deleted_at
      t.timestamps null: true
    end
    connection.create_table(:ap_followers) do |t|
      t.bigint :ap_actor_id, null: false
      t.string :actor_uri, :inbox, :domain, null: false
      t.string :shared_inbox
      t.timestamps null: true
    end
    connection.create_table(:ap_notes) do |t|
      t.bigint :ap_actor_id, :release_id, null: false
      t.datetime :published_at, null: false
      t.boolean :delivered, null: false, default: false
      t.integer :likes_count, :announces_count, null: false, default: 0
      t.datetime :deleted_at
      t.timestamps null: true
    end
    connection.create_table(:ap_reactions) do |t|
      t.bigint :ap_note_id, null: false
      t.string :kind, :actor_uri, null: false
      t.string :activity_uri
      t.timestamps null: true
    end
    connection.create_table(:ap_deliveries) do |t|
      t.bigint :ap_actor_id
      t.string :activity_type, :inbox, null: false
      t.string :activity_uri, :message
      t.text :payload, null: false
      t.string :status, null: false, default: "queued"
      t.integer :attempts, null: false, default: 0
      t.integer :http_status
      t.datetime :delivered_at
      t.timestamps null: true
    end
    connection.create_table(:ap_remote_actors) { |t| t.string :uri, null: false }
    connection.create_table(:ap_blocked_domains) do |t|
      t.string :domain, null: false
      t.string :reason
      t.timestamps null: true
    end
    connection.create_table(:ap_remote_follows) do |t|
      t.string :actor_uri, null: false
      t.string :engine_url, :follow_uri, :handle, :inbox, :last_error
      t.string :status, null: false, default: "pending"
      t.datetime :deleted_at
      t.timestamps null: true
    end
    connection.create_table(:ap_remote_releases) do |t|
      t.bigint :ap_remote_follow_id, null: false
      t.string :object_uri, :software_name, :version, null: false
      t.string :actor_uri, :title, :channel, :platform, :play_url, :image_url, :page_url
      t.json :assets
      t.text :notes
      t.boolean :hidden, null: false, default: false
      t.datetime :published_at, :deleted_at
      t.timestamps null: true
    end
  end

  def insert(table, **row)
    columns = row.keys.map { |column| connection.quote_column_name(column) }.join(", ")
    values = row.values.map { |value| connection.quote(value.is_a?(Hash) ? value.to_json : value) }.join(", ")
    connection.execute("INSERT INTO #{table} (#{columns}) VALUES (#{values})")
  end

  def seed_old_rows
    sealed = WarpEngine::Feeds::Sync::SecretBox.encrypt(key.to_pem)
    insert(:ap_actors, id: 7, kind: "instance", handle: "catalog", public_key: key.public_key.to_pem, private_key: sealed)
    insert(:ap_actors, id: 12, kind: "software", software_id: 3, handle: "ariadne", public_key: key.public_key.to_pem, private_key: sealed)
    insert(:ap_followers, ap_actor_id: 12, actor_uri: "https://social.example/users/bob", inbox: "https://social.example/users/bob/inbox",
                          shared_inbox: "https://social.example/inbox", domain: "social.example")
    insert(:ap_notes, id: 40, ap_actor_id: 12, release_id: 9, published_at: Time.current, delivered: true, likes_count: 1)
    insert(:ap_reactions, ap_note_id: 40, kind: "like", actor_uri: "https://social.example/users/bob", activity_uri: "https://social.example/l/1")
    insert(:ap_deliveries, ap_actor_id: 12, activity_type: "Create", inbox: "https://social.example/inbox", payload: "{}", status: "succeeded",
                           http_status: 202, delivered_at: Time.current)
    insert(:ap_deliveries, ap_actor_id: 12, activity_type: "Update", inbox: "https://social.example/inbox", payload: "{}", status: "queued")
    insert(:ap_blocked_domains, domain: "spam.example", reason: "spam")
    insert(:ap_remote_follows, id: 2, actor_uri: "https://other.example/ap/actors/1", inbox: "https://other.example/ap/inbox", status: "accepted")
    insert(:ap_remote_releases, ap_remote_follow_id: 2, object_uri: "https://other.example/ap/notes/5", software_name: "maze", version: "2.0.0",
                                actor_uri: "https://other.example/ap/actors/3", title: "Maze", assets: { "package" => "https://other.example/m.zip" },
                                hidden: true, published_at: Time.current)
  end

  it "moves the rows into the tables of hailing_frequencies at their old addresses, then drops the old tables" do
    seed_old_rows
    described_class.new.migrate(:up)

    expect(described_class::OLD_TABLES.none? { |table| connection.table_exists?(table) }).to be(true)
    actor = WarpEngine::Feeds::ActivityPub::ActorRepository.find_for_software(3)
    expect(actor).to have_attributes(handle: "ariadne", uri: "https://games.example/ap/actors/12", kind: "software", software_id: 3)
    expect(actor.private_key_pem).to eq(key.to_pem)
    instance = WarpEngine::Feeds::ActivityPub::ActorRepository.find_instance!
    expect(instance.uri).to eq("https://games.example/ap/actors/7")
    expect(actor.followers.pluck(:uri)).to eq([ "https://social.example/users/bob" ])

    note = WarpEngine::Feeds::ActivityPub::NoteRepository.find_kept_by_uri("https://games.example/ap/notes/40")
    expect(note).to have_attributes(release_id: 9, likes_count: 1, delivered: true, actor_id: actor.id)
    expect(WarpEngine::Feeds::ActivityPub::ReactionRepository.of_note(note, kind: "like", actor_uri: "https://social.example/users/bob").count).to eq(1)

    statuses = HailingFrequencies::Delivery.order(:id).map { |delivery| WarpEngine::Feeds::ActivityPub::DeliveryStatus.of(delivery.status) }
    expect(statuses).to eq(%w[succeeded failed])
    expect(WarpEngine::Feeds::ActivityPub::BlockedDomainRepository.domains).to eq([ "spam.example" ])

    follow = WarpEngine::Feeds::ActivityPub::RemoteFollowRepository.find_by_actor("https://other.example/ap/actors/1")
    expect(follow).to have_attributes(status: "accepted", actor_id: instance.id)
    release = follow.remote_releases.first
    expect(release).to have_attributes(software_name: "maze", version: "2.0.0", hidden: true, assets: { "package" => "https://other.example/m.zip" })

    new_actor = WarpEngine::Feeds::ActivityPub::Actor.for_software_id(99, "maze").tap(&:save!)
    expect(new_actor.uri).not_to eq(actor.uri)
    expect(new_actor.uri).not_to eq(instance.uri)
  end

  it "only drops the old tables when they hold nothing" do
    described_class.new.migrate(:up)

    expect(connection.table_exists?(:ap_actors)).to be(false)
    expect(HailingFrequencies::Actor.count).to eq(0)
  end

  it "stops before anything changes when a handle is taken" do
    seed_old_rows
    HailingFrequencies::Actor.create!(domain: "games.example", handle: "ariadne")

    expect { described_class.new.migrate(:up) }.to raise_error(/ariadne@games.example is taken/)
    expect(connection.table_exists?(:ap_actors)).to be(true)
  end
end
