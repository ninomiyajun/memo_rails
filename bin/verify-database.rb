require "timeout"

environment = ENV.fetch("RAILS_ENV")
database = ENV.fetch("MEMO_DATABASE")
username = ENV.fetch("MEMO_DB_USER")
uuid = ENV.fetch("MEMO_EXPECTED_UUID")
configurations = ActiveRecord::Base.configurations.configurations

abort "Expected one Rails database configuration." unless configurations.size == 1

configuration = configurations.fetch(0)
settings = configuration.configuration_hash
expected = { adapter: "mysql2", host: "db", port: 3306, database: database, username: username }
identity_matches = configuration.env_name == environment && configuration.name == "primary"
abort "Rails database configuration does not match the selected environment." unless identity_matches && settings.slice(*expected.keys) == expected

begin
  row = Timeout.timeout(15) do
    ActiveRecord::Base.connection.select_one("SELECT DATABASE() AS db, CURRENT_USER() AS account, @@server_uuid AS uuid")
  end
rescue ActiveRecord::ActiveRecordError, Mysql2::Error, Timeout::Error
  abort "Rails database authentication or connection failed before running the requested command."
end

unless row == { "db" => database, "account" => "#{username}@%", "uuid" => uuid }
  abort "Rails connected to an unexpected database, account, or MySQL server UUID."
end

puts "Verified #{environment} database #{database} and MySQL server UUID #{uuid}."
