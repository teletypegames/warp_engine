class RemoveTagListsFromClientConfigs < ActiveRecord::Migration[8.1]
  def change
    remove_column :client_configs, :allowed_tags, :json
    remove_column :client_configs, :denied_tags, :json
  end
end
