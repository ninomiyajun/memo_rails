# The complete Compose configuration that bin/app-docker allows. Input: `docker compose config --format json`.
# Output: "ok" when the input equals the expected configuration; otherwise the paths that differ (never their values).
# When compose.yaml or compose.development.yaml changes on purpose, change this file in the same commit.
def secret($name; $file): {name: "\($project)_\($name)", file: $file};
def mounted($name): {source: $name, target: "/run/secrets/\($name)"};
def owned: {labels: {"local.app.owner": $owner}};

def db: owned + {
  command: ["--skip-log-bin"], entrypoint: null,
  image: $mysql_image,
  environment: {
    MYSQL_DATABASE: $db, MYSQL_USER: $db
  },
  secrets: [mounted("db_password")],
  volumes: [{type: "volume", source: "mysql-data", target: "/var/lib/mysql", volume: {}}],
  networks: {database: null},
  healthcheck: {
    test: ["CMD", "bash", "-c", "result=$$(mysql --defaults-extra-file=<(printf '[client]\\npassword=\"%s\"\\n' \"$$(cat /run/secrets/db_password)\") --protocol=TCP --host=127.0.0.1 --port=3306 --connect-timeout=3 --user=\"$$MYSQL_USER\" --database=\"$$MYSQL_DATABASE\" --batch --skip-column-names --execute='SELECT 1, DATABASE(), CURRENT_USER()' 2>/dev/null) && [ \"$$result\" = \"$$(printf '1\\t%s\\t%s@%%' \"$$MYSQL_DATABASE\" \"$$MYSQL_USER\")\" ]"],
    interval: "2s", timeout: "5s", retries: 45, start_period: "10s"
  }
};

def app: owned + {
  command: null, entrypoint: null,
  image: $image,
  environment: {RAILS_ENV: $mode, APP_DATABASE: $db, APP_DB_USER: $db},
  secrets: [mounted("rails_password")],
  networks: {database: null},
  depends_on: {db: {condition: "service_healthy", required: true}}
} + if $mode == "development" then {
  command: ["bin/rails", "server", "-b", "0.0.0.0", "-p", "3000"],
  environment: {RAILS_ENV: $mode, APP_DATABASE: $db, APP_DB_USER: $db, APP_EXPECTED_UUID: ""},
  ports: [{mode: "ingress", host_ip: "127.0.0.1", target: 3000, published: "3000", protocol: "tcp"}],
  healthcheck: {
    test: ["CMD", "ruby", "-rnet/http", "-e", "exit(Net::HTTP.get_response(URI('http://127.0.0.1:3000/up')).code == '200' ? 0 : 1)"],
    interval: "2s", timeout: "3s", retries: 10, start_period: "1m0s"
  }
} else {} end;

def expected: {
  name: $project,
  services: {db: db, app: app},
  networks: {database: ({name: "\($project)_database", driver: "bridge", ipam: {}} + owned)},
  volumes: {"mysql-data": {name: "\($project)_mysql-data", external: true}},
  secrets: {
    db_password: secret("db_password"; $password),
    rails_password: secret("rails_password"; $rails_password)
  }
};

def leaves: [paths as $p | getpath($p) | select((type != "object" and type != "array") or length == 0) | {key: ($p | map(tostring) | join(".")), value: .}] | from_entries;
. as $actual | expected as $expected |
if $actual == $expected then "ok" else
  ($actual | leaves) as $a | ($expected | leaves) as $e |
  "differs at:", ($a + $e | keys[] as $k | select([$a, $e | has($k)] != [true, true] or $a[$k] != $e[$k]) | "  \($k)")
end
