class CreateRoleAssignments < ActiveRecord::Migration[8.1]
  def change
    create_table :role_assignments, id: { type: :bigint, unsigned: true } do |t|
      t.string :subject_type, limit: 128, null: false
      t.bigint :subject_id, unsigned: true, null: false
      t.string :role, limit: 64, null: false
      t.string :granted_by_type, limit: 128
      t.bigint :granted_by_id, unsigned: true
      t.timestamps precision: 3, null: true
      t.index [ :subject_type, :subject_id, :role ], unique: true, name: "idx_role_assignments_subject_role"
    end
  end
end
