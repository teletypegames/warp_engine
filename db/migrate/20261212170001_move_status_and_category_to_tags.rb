class MoveStatusAndCategoryToTags < ActiveRecord::Migration[8.1]
  def up
    create_table :audience_rules, id: { type: :bigint, unsigned: true } do |t|
      t.string :key, limit: 32, null: false
      t.json :allow
      t.json :deny
      t.timestamps precision: 3, null: true
      t.index :key, unique: true, name: "idx_audience_rules_key"
    end

    %w[status category].each { |column| copy_to_taggings(column) }
    keep_hidden_statuses
    add_column :client_configs, :allowed_tags, :json
    add_column :client_configs, :denied_tags, :json
    select_rows("SELECT id, statuses FROM client_configs WHERE statuses IS NOT NULL").each do |id, statuses|
      entries = Array(statuses.is_a?(String) ? JSON.parse(statuses) : statuses).map { |key| "status:#{key}" }
      next if entries.empty?

      execute("UPDATE client_configs SET allowed_tags = #{quote(entries.to_json)} WHERE id = #{Integer(id)}")
    end

    remove_column :client_configs, :statuses
    remove_column :softwares, :status
    remove_column :softwares, :category
    drop_table :software_statuses
    drop_table :software_categories
  end

  def down
    add_column :softwares, :status, :string, limit: 20, default: "development"
    add_column :softwares, :category, :string, limit: 64
    %w[status category].each do |column|
      execute(<<~SQL.squish)
        UPDATE softwares s JOIN software_taggings t ON t.software_id = s.id AND t.tag_key = #{quote(column)}
        SET s.#{column} = t.value_key
      SQL
      execute("DELETE FROM software_taggings WHERE tag_key = #{quote(column)}")
    end

    add_column :client_configs, :statuses, :json
    select_rows("SELECT id, allowed_tags FROM client_configs WHERE allowed_tags IS NOT NULL").each do |id, entries|
      statuses = Array(entries.is_a?(String) ? JSON.parse(entries) : entries).filter_map { |entry| entry.delete_prefix("status:") if entry.start_with?("status:") }
      execute("UPDATE client_configs SET statuses = #{quote(statuses.to_json)} WHERE id = #{Integer(id)}") if statuses.any?
    end
    remove_column :client_configs, :allowed_tags
    remove_column :client_configs, :denied_tags

    create_table :software_statuses, id: { type: :bigint, unsigned: true } do |t|
      t.string :key, limit: 32, null: false
      t.string :label, limit: 128, null: false
      t.integer :position, null: false, default: 0
      t.boolean :default_visible, null: false, default: true
      t.string :badge, limit: 32
      t.timestamps precision: 3, null: true
      t.index :key, name: "idx_software_statuses_key", unique: true
    end
    create_table :software_categories, id: { type: :bigint, unsigned: true } do |t|
      t.string :key, limit: 64, null: false
      t.string :label, limit: 128, null: false
      t.integer :position, null: false, default: 0
      t.boolean :needs_review, null: false, default: false
      t.timestamps precision: 3, null: true
      t.index :key, name: "idx_software_categories_key", unique: true
    end
    drop_table :audience_rules
  end

  private

  def copy_to_taggings(column)
    execute(<<~SQL.squish)
      INSERT INTO software_taggings (software_id, tag_key, value_key, created_at, updated_at)
      SELECT s.id, #{quote(column)}, LEFT(LOWER(TRIM(s.#{column})), 32), NOW(3), NOW(3) FROM softwares s
      WHERE s.#{column} IS NOT NULL AND TRIM(s.#{column}) <> ''
        AND NOT EXISTS (SELECT 1 FROM software_taggings t WHERE t.software_id = s.id AND t.tag_key = #{quote(column)})
    SQL
  end

  def keep_hidden_statuses
    return if select_value("SELECT COUNT(*) FROM software_statuses").to_i.zero?

    hidden = select_values("SELECT `key` FROM software_statuses WHERE default_visible = FALSE ORDER BY `key`")
    return if hidden == %w[development]

    deny = hidden.map { |key| "status:#{key}" }.to_json
    %w[public clients].each do |audience|
      execute(<<~SQL.squish)
        INSERT INTO audience_rules (`key`, allow, deny, created_at, updated_at)
        VALUES (#{quote(audience)}, '[]', #{quote(deny)}, NOW(3), NOW(3))
      SQL
    end
  end
end
