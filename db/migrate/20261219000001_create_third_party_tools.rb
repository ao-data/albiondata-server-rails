class CreateThirdPartyTools < ActiveRecord::Migration[7.1]
  def change
    create_table :third_party_tool_categories, charset: "utf8mb4", collation: "utf8mb4_unicode_ci" do |t|
      t.string :name, null: false
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_index :third_party_tool_categories, :name, unique: true
    add_index :third_party_tool_categories, :position

    create_table :third_party_tool_entries, charset: "utf8mb4", collation: "utf8mb4_unicode_ci" do |t|
      t.references :third_party_tool_category, null: false, foreign_key: true
      t.string :name, null: false
      t.string :url, null: false, limit: 2048
      t.text :description
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_index :third_party_tool_entries, [:third_party_tool_category_id, :position], name: "index_third_party_tool_entries_on_category_and_position"
  end
end
