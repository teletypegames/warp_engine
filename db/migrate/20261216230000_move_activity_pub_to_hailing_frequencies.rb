require "securerandom"

class MoveActivityPubToHailingFrequencies < ActiveRecord::Migration[8.1]
  OLD_TABLES = %i[ap_remote_releases ap_remote_follows ap_reactions ap_notes ap_followers ap_deliveries ap_remote_actors
                  ap_blocked_domains ap_actors].freeze

  STATUSES = { "queued" => "failed", "succeeded" => "sent", "failed" => "failed", "skipped" => "failed" }.freeze

  def up
    return unless table_exists?(:ap_actors)

    transaction { move_rows } if moving_needed?
    OLD_TABLES.each { |table| drop_table table, if_exists: true }
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end

  private

  def moving_needed?
    %i[ap_actors ap_blocked_domains].any? { |table| select_value("SELECT COUNT(*) FROM #{quote_table_name(table)}").to_i.positive? }
  end

  def move_rows
    unless table_exists?(:hf_actors) && column_exists?(:hf_actors, :uri) && column_exists?(:hf_inbounds, :data)
      raise "The tables of hailing_frequencies 0.3 are missing: run bin/rails hailing_frequencies:install:migrations, then db:migrate"
    end

    @now = Time.current
    @base = WarpEngine::Feeds::ActivityPub.base_url
    @domain = WarpEngine::Feeds::ActivityPub.domain
    if select_value("SELECT COUNT(*) FROM ap_actors").to_i.positive? && (@base.blank? || @domain.blank?)
      raise "The ActivityPub actors need their address: set activity_pub base_url or site_url before migrating"
    end

    actors = move_actors
    notes = move_notes(actors)
    move_followers(actors)
    move_reactions(notes)
    move_deliveries(actors)
    move_blocks
    move_remote(actors)
  end

  def model(table) = Class.new(ActiveRecord::Base) { self.table_name = table }

  def rows(table) = select_all("SELECT * FROM #{quote_table_name(table)} ORDER BY id").to_a

  def time(value) = value || @now

  def move_actors
    hf = model(:hf_actors)
    rows(:ap_actors).to_h do |row|
      if hf.exists?(domain: @domain, handle: row["handle"])
        raise "The handle #{row['handle']}@#{@domain} is taken in hf_actors: rename one of them before migrating"
      end

      record = hf.create!(domain: @domain, handle: row["handle"], actor_type: row["kind"] == "instance" ? "Application" : "Service",
                          owner_ref: row["kind"] == "instance" ? "warp_engine:instance" : "warp_engine:software:#{row['software_id']}",
                          enabled: ActiveModel::Type::Boolean.new.cast(row["enabled"]), public_key: row["public_key"].to_s,
                          private_key: reseal(row), uri: "#{@base}/ap/actors/#{row['id']}", discoverable: true,
                          deleted_at: row["deleted_at"], created_at: time(row["created_at"]), updated_at: time(row["updated_at"]))
      [ row["id"], record.id ]
    end
  end

  def reseal(row)
    pem = WarpEngine::Feeds::Sync::SecretBox.decrypt(row["private_key"])
    if pem.blank?
      raise "The key of the actor #{row['handle']} does not open: the sync secret changed?" if row["deleted_at"].nil?

      pem = OpenSSL::PKey::RSA.generate(2048).to_pem
    end
    HailingFrequencies.config.key_sealer.seal(pem)
  end

  def move_notes(actors)
    hf = model(:hf_items)
    rows(:ap_notes).filter_map do |row|
      actor_id = actors[row["ap_actor_id"]] or next
      record = hf.create!(actor_id: actor_id, key: "warp_engine:release:#{row['release_id']}", object_type: "Note", visibility: "public",
                          uri: "#{@base}/ap/notes/#{row['id']}", delivered: ActiveModel::Type::Boolean.new.cast(row["delivered"]),
                          likes_count: row["likes_count"].to_i, announces_count: row["announces_count"].to_i, replies_count: 0,
                          published_at: row["published_at"], deleted_at: row["deleted_at"],
                          created_at: time(row["created_at"]), updated_at: time(row["updated_at"]))
      [ row["id"], record.id ]
    end.to_h
  end

  def move_followers(actors)
    hf = model(:hf_followers)
    rows(:ap_followers).each do |row|
      actor_id = actors[row["ap_actor_id"]] or next
      next if hf.exists?(actor_id: actor_id, uri: row["actor_uri"])

      hf.create!(actor_id: actor_id, uri: row["actor_uri"], inbox: row["inbox"], shared_inbox: row["shared_inbox"], domain: row["domain"],
                 created_at: time(row["created_at"]), updated_at: time(row["updated_at"]))
    end
  end

  def move_reactions(notes)
    hf = model(:hf_reactions)
    rows(:ap_reactions).each do |row|
      item_id = notes[row["ap_note_id"]] or next

      hf.create!(item_id: item_id, kind: row["kind"], actor_uri: row["actor_uri"], activity_uri: row["activity_uri"],
                 created_at: time(row["created_at"]), updated_at: time(row["updated_at"]))
    end
  end

  def move_deliveries(actors)
    hf = model(:hf_deliveries)
    rows(:ap_deliveries).each do |row|
      actor_id = actors[row["ap_actor_id"]] or next
      status = STATUSES.fetch(row["status"].to_s, "failed")
      error = row["status"] == "queued" ? "not sent before the move to hailing_frequencies" : row["message"]
      hf.create!(actor_id: actor_id, inbox: row["inbox"], body: row["payload"], status: status, attempts: row["attempts"].to_i,
                 last_error: error.to_s[0, 500].presence, activity_type: row["activity_type"].to_s[0, 64].presence,
                 activity_uri: row["activity_uri"], http_status: row["http_status"],
                 sent_at: status == "sent" ? time(row["delivered_at"]) : nil,
                 created_at: time(row["created_at"]), updated_at: time(row["updated_at"]))
    end
  end

  def move_blocks
    hf = model(:hf_blocks)
    rows(:ap_blocked_domains).each do |row|
      domain = row["domain"].to_s.downcase
      next if domain.empty? || hf.exists?(scope: "domain", value: domain)

      hf.create!(scope: "domain", value: domain, reason: row["reason"], created_at: time(row["created_at"]), updated_at: time(row["updated_at"]))
    end
  end

  def move_remote(actors)
    instance = select_value("SELECT id FROM ap_actors WHERE kind = 'instance' AND deleted_at IS NULL ORDER BY id LIMIT 1")
    instance_id = instance && actors[instance]
    return if instance_id.nil?

    follows = rows(:ap_remote_follows).reject { |row| row["deleted_at"] || row["inbox"].blank? }
    followings = model(:hf_followings)
    follows.each do |row|
      next if followings.exists?(actor_id: instance_id, uri: row["actor_uri"])

      followings.create!(actor_id: instance_id, uri: row["actor_uri"], handle: row["handle"], inbox: row["inbox"], state: row["status"],
                         token: SecureRandom.hex(12), last_error: row["last_error"],
                         created_at: time(row["created_at"]), updated_at: time(row["updated_at"]))
    end
    move_releases(instance_id, follows.to_h { |row| [ row["id"], row["actor_uri"] ] })
  end

  def move_releases(instance_id, follows)
    inbounds = model(:hf_inbounds)
    rows(:ap_remote_releases).each do |row|
      follow_uri = follows[row["ap_remote_follow_id"]] or next
      next if inbounds.exists?(actor_id: instance_id, object_uri: row["object_uri"])

      data = %w[title version channel platform play_url image_url].to_h { |name| [ name, row[name] ] }
      data["assets"] = row["assets"].is_a?(String) ? JSON.parse(row["assets"]) : (row["assets"] || {})
      inbounds.create!(actor_id: instance_id, kind: "feed", object_uri: row["object_uri"], author_uri: row["actor_uri"].presence || follow_uri,
                       visibility: "public", key: row["software_name"], data: data, url: row["page_url"], text: row["notes"],
                       published_at: row["published_at"], deleted_at: row["deleted_at"],
                       hidden_at: ActiveModel::Type::Boolean.new.cast(row["hidden"]) ? time(row["updated_at"]) : nil,
                       created_at: time(row["created_at"]), updated_at: time(row["updated_at"]))
    end
  end
end
