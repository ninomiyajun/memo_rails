class CreateMemos < ActiveRecord::Migration[8.1]
  def change
    create_table :memos, charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci" do |t|
      t.text :title, size: :long, null: false
      t.text :body, size: :long
      t.timestamps

      t.index [ :created_at, :id ]
    end
  end
end
