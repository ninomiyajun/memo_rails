require "test_helper"

class MemoTest < ActiveSupport::TestCase
  test "MySQL stores memo text as utf8mb4 longtext and rejects invalid writes in strict mode" do
    Memo.with_connection do |connection|
      modes = connection.select_value("SELECT @@SESSION.sql_mode").split(",")

      assert_includes modes, "STRICT_ALL_TABLES"

      columns = connection.select_rows(<<~SQL.squish)
        SELECT COLUMN_NAME, DATA_TYPE, CHARACTER_SET_NAME, IS_NULLABLE
        FROM INFORMATION_SCHEMA.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE()
          AND TABLE_NAME = 'memos'
          AND COLUMN_NAME IN ('title', 'body')
        ORDER BY COLUMN_NAME
      SQL

      assert_equal [
        [ "body", "longtext", "utf8mb4", "YES" ],
        [ "title", "longtext", "utf8mb4", "NO" ]
      ], columns
    end
  end
end
