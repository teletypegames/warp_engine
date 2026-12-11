class CreateSoftwareTaggings < ActiveRecord::Migration[8.1]
  def change
    create_table :software_taggings, id: { type: :bigint, unsigned: true } do |t|
      t.bigint :software_id, unsigned: true, null: false
      t.string :tag_key, limit: 32, null: false
      t.string :value_key, limit: 32, null: false
      t.timestamps precision: 3, null: true
      t.index [ :software_id, :tag_key ], unique: true, name: "idx_software_taggings_software_tag"
      t.index [ :tag_key, :value_key ], name: "idx_software_taggings_tag_value"
    end
  end
end
