require "test_helper"

class DatabaseEnvironmentTest < ActiveSupport::TestCase
  test "Rails connects to the test database" do
    connection = ActiveRecord::Base.connection

    assert_equal "memo_test", connection.select_value("SELECT DATABASE()")
  end
end
