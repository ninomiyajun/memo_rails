#!/bin/bash
set -euo pipefail

root=$(cd -- "${BASH_SOURCE[0]%/*}/../.." && pwd -P)
test_project=memo-config-test
dev_project=memo-config-dev
owner=0123456789abcdef0123456789abcdef
isolation_error='The resolved Compose configuration violates the environment isolation rules.'

umask 077
temp_root=$(cd -- /tmp && pwd -P)
fixture=$(mktemp -d "$temp_root/memo-docker-test.XXXXXXXX")
cleanup() {
  local project state
  for project in "$test_project" "$dev_project"; do
    state="$fixture/$project"
    if [[ -d "$state" ]]; then
      rm -f -- "$state/db-password" "$state/root-password" "$state/worktree" "$state/owner"
      rmdir -- "$state"
    fi
  done
  rm -f -- "$fixture/docker" "$fixture/config.json"
  rmdir -- "$fixture"
}
trap cleanup EXIT

for project in "$test_project" "$dev_project"; do
  state="$fixture/$project"
  mkdir -- "$state"
  printf '%s\n' 'fixture-db-password' > "$state/db-password"
  printf '%s\n' 'fixture-root-password' > "$state/root-password"
  printf '%s\n' "$root" > "$state/worktree"
  printf '%s\n' "$owner" > "$state/owner"
done

cat > "$fixture/docker" <<'FAKE_DOCKER'
#!/bin/bash
set -euo pipefail

unexpected() {
  printf '%s\n' 'Unexpected call to the Docker stub.' >&2
  exit 2
}

[[ $# -ge 5 && $1 == --config && $2 == */.docker && $3 == --context && $4 == desktop-linux ]] || unexpected
config_dir=$2
shift 4
case "$1" in
  context)
    [[ $# == 5 && $2 == inspect && $3 == desktop-linux && $4 == --format &&
       $5 == '{{.Endpoints.docker.Host}}' ]] || unexpected
    printf 'unix://%s/run/docker.sock\n' "$config_dir"
    ;;
  compose)
    shift
    [[ $# -ge 10 && $1 == --project-directory && $3 == --env-file && $5 == -p &&
       $7 == -f && $8 == "$2/compose.yaml" ]] || unexpected
    root=$2
    shift 8
    if [[ $1 == -f ]]; then
      [[ $# -ge 4 && $2 == "$root/compose.development.yaml" ]] || unexpected
      shift 2
    fi
    if [[ $# == 2 && $1 == config && $2 == --quiet ]]; then
      exit 0
    fi
    [[ $# == 3 && $1 == config && $2 == --format && $3 == json ]] || unexpected
    cat -- "${0%/*}/config.json"
    ;;
  *) unexpected ;;
esac
FAKE_DOCKER
chmod u+x "$fixture/docker"

# Fixtures model the resolved JSON shape of compose.yaml and its development override.
resolved_config() {
  local mode=$1 project=$2
  jq -n --arg mode "$mode" --arg project "$project" --arg root "$root" \
    --arg state "$fixture/$project" --arg owner "$owner" --arg image "${project%-*}-app" '
    ("memo_" + $mode) as $db |
    {
      name: $project,
      services: {
        app: {
          image: $image,
          build: {context: $root, target: "app"},
          environment: {RAILS_ENV: $mode, MEMO_DATABASE: $db, MEMO_DB_USER: $db},
          depends_on: {db: {condition: "service_healthy"}},
          secrets: [{source: "rails_password"}],
          networks: {database: null}
        },
        db: {
          image: "docker.io/library/mysql:8.4.13.1@sha256:dda33f32f0a2dce4cdbf3ffc3ea4db2a99d8f3fa4f22ad41986995f5b9fa46e5",
          environment: {
            MYSQL_DATABASE: $db, MYSQL_USER: $db,
            MYSQL_PASSWORD_FILE: "/run/secrets/db_password", MYSQL_ROOT_PASSWORD_FILE: "/run/secrets/db_root_password"
          },
          secrets: [{source: "db_password"}, {source: "db_root_password"}],
          volumes: [{type: "volume", source: "mysql-data", target: "/var/lib/mysql"}],
          networks: {database: null}
        }
      },
      networks: {database: {name: ($project + "_database"), driver: "bridge", labels: {"local.memo.owner": $owner}}},
      volumes: {"mysql-data": {name: ($project + "_mysql-data"), labels: {"local.memo.owner": $owner}}},
      secrets: {
        db_password: {file: ($state + "/db-password")},
        db_root_password: {file: ($state + "/root-password")},
        rails_password: {file: ($state + "/db-password")}
      }
    } |
    if $mode == "development" then
      .services.app.environment.MEMO_EXPECTED_UUID = "" |
      .services.app.command = ["bin/rails", "server", "-b", "0.0.0.0", "-p", "3000"] |
      .services.app.ports = [{host_ip: "127.0.0.1", published: "3000", target: 3000, protocol: "tcp", mode: "ingress"}]
    else . end'
}

passed=0
failed=0
run_case() {
  local label=$1 mode=$2 project=$3 config=$4 expected_status=$5 expected_output=$6
  local output status=0
  printf '%s\n' "$config" > "$fixture/config.json"
  output=$(PATH="$fixture:$PATH" "$root/bin/memo-docker" "$mode" "$project" "$fixture" validate 2>&1) || status=$?
  if [[ $status == "$expected_status" && $output == "$expected_output" ]]; then
    printf 'ok: %s (exit %s)\n' "$label" "$status"
    passed=$((passed + 1))
  else
    printf 'FAIL: %s (exit %s, expected %s)\n  output: %s\n  expected: %s\n' \
      "$label" "$status" "$expected_status" "${output:-<empty>}" "${expected_output:-<empty>}" >&2
    failed=$((failed + 1))
  fi
}

run_rejection() {
  local label=$1 filter=$2 config
  config=$(jq "$filter" <<< "$test_config")
  run_case "$label" test "$test_project" "$config" 1 "$isolation_error"
}

test_config=$(resolved_config test "$test_project")
dev_config=$(resolved_config development "$dev_project")
run_case 'test configuration' test "$test_project" "$test_config" 0 ''
run_case 'development configuration' development "$dev_project" "$dev_config" 0 ''

# Copy allowed entries so the extra service and secret also pass the per-entry checks.
run_rejection 'extra service' '.services.extra = .services.app'
run_rejection 'extra network' '.networks.extra = (.networks.database | .name += "-extra")'
run_rejection 'extra volume' '.volumes.extra = (.volumes["mysql-data"] | .name += "-extra")'
run_rejection 'extra secret' '.secrets.extra = .secrets.db_password'
run_rejection 'extra network on app' '.services.app.networks.extra = null'

printf '%d cases: %d passed, %d failed\n' "$((passed + failed))" "$passed" "$failed"
[[ $failed == 0 ]]
