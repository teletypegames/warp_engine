class DropAudienceRules < ActiveRecord::Migration[8.1]
  def up
    drop_table :audience_rules, if_exists: true
  end

  def down
    create_table :audience_rules, id: { type: :bigint, unsigned: true } do |t|
      t.string :key, limit: 32, null: false
      t.json :allow
      t.json :deny
      t.timestamps precision: 3, null: true
      t.index :key, unique: true, name: "idx_audience_rules_key"
    end
  end
end
