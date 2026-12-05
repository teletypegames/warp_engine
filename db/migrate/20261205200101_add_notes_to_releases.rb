class AddNotesToReleases < ActiveRecord::Migration[8.1]
  def change
    add_column :releases, :notes, :text
  end
end
