class AddProductToSoftwares < ActiveRecord::Migration[8.1]
  def change
    add_column :softwares, :product, :string, limit: 128
    add_index :softwares, :product, name: "idx_softwares_product"
  end
end
