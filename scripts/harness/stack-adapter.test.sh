#!/usr/bin/env bash
# harness-copy: source=home/agents/skills/project-harness-init/assets/parts/rails-harness/assets/stack-adapter.test.sh
# harness-copy: version=rules-2026.12.27-99
# harness-copy: sha256=15b90984d4b6da2c36ed652d61e48752b296d46738d8d493d87f7bfbdcb8b42c
# harness-copy: この 4 行と本体は手で変えない。正本を直して project-harness-init の「導入済みのプロジェクトの更新」で置き換える
# アダプターの試験。作業ツリーのアプリは呼ばない。
set -euo pipefail
export LC_ALL=C
unset DRIFT_SCAN_RAILS_PROJECT DRIFT_SCAN_RAILS_STATE_DIR DRIFT_SCAN_STACK_PREPARED GITHUB_ACTIONS

here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
tmp="$(cd -- "$tmp" && pwd -P)"
root="$tmp/app"
adapter="$root/scripts/harness/stack-adapter.sh"
secrets="$root/scripts/harness/check-secrets.sh"
mkdir -p "$root/scripts/harness" "$root/bin" "$tmp/bin" "$tmp/state dir"
cp "$here/stack-adapter.sh" "$here/check-secrets.sh" "$root/scripts/harness/"
export CALLS="$tmp/calls"
: > "$CALLS"
cat > "$tmp/bin/uname" <<'STUB'
#!/bin/bash
printf '%s\n' "${TEST_OS:-Darwin}"
STUB
cat > "$root/bin/app-docker" <<'STUB'
#!/bin/bash
printf '%s\t%s\t%s\t%s\n' "$@" >> "$CALLS"
printf 'private stdout\n'
printf 'private stderr\n' >&2
exit "${APP_RC:-0}"
STUB
cat > "$root/bin/rubocop" <<'STUB'
#!/bin/bash
printf '%s\n' 'bin/rubocop' >> "$CALLS"
exit 7
STUB
cat > "$tmp/bin/bundle" <<'STUB'
#!/bin/bash
printf 'bundle %s\n' "$*" >> "$CALLS"
STUB
chmod +x "$tmp/bin/uname" "$tmp/bin/bundle" "$root/bin/rubocop"
export PATH="$tmp/bin:$PATH"
unset TEST_OS APP_RC

passed=0 failed=0 rc=0
run() {
  rc=0
  "$@" > "$tmp/out" 2> "$tmp/err" || rc=$?
}
check() {
  local label="$1" expected="$2"; shift 2
  if [ "$rc" -eq "$expected" ] && "$@"; then
    passed=$((passed + 1))
  else
    printf 'NG: %s（終了コード %s、期待 %s）\n' "$label" "$rc" "$expected" >&2
    failed=$((failed + 1))
  fi
}
quiet() { [ ! -s "$CALLS" ]; }
names=(lint security audit schemacheck dbcheck test)
printf 'SCRIPT\t%s\n' "${names[@]}" > "$tmp/scripts"
{ cat "$tmp/scripts"; printf 'STAGE\t%s\n' "${names[@]}"; printf 'PREPARE\tprepare\n'; } > "$tmp/local"
run bash "$adapter" stages
check "口 stages: 手元の全段と準備を列挙する" 0 cmp -s "$tmp/out" "$tmp/local"
run bash "$adapter" script test
check "口 script: コマンドを展開せず表示する" 0 grep -qxF 'bash bin/app-docker test "$DRIFT_SCAN_RAILS_PROJECT" "$DRIFT_SCAN_RAILS_STATE_DIR" test' "$tmp/out"
run bash "$adapter" run-stage lint
check "口 run-stage: 準備済みの印を要求する" 2 quiet
export DRIFT_SCAN_RAILS_PROJECT=sample-drift-neg-test DRIFT_SCAN_RAILS_STATE_DIR="$tmp/state dir"
run env -u DRIFT_SCAN_RAILS_PROJECT bash "$adapter" prepare
check "口 prepare: 専用名が必要" 2 quiet
run env -u DRIFT_SCAN_RAILS_STATE_DIR bash "$adapter" prepare
check "口 prepare: 状態の親が必要" 2 quiet
run env DRIFT_SCAN_RAILS_PROJECT=sample-dev bash "$adapter" prepare
check "口 prepare: 開発名を拒む" 2 quiet
run env DRIFT_SCAN_RAILS_STATE_DIR=relative bash "$adapter" prepare
check "口 prepare: 相対パスを拒む" 2 quiet
run env DRIFT_SCAN_RAILS_STATE_DIR="$root/bin" bash "$adapter" prepare
check "口 prepare: 作業ツリー内を拒む" 2 quiet
run env TEST_OS=Linux bash "$adapter" prepare
check "口 prepare: macOS が必要" 2 quiet
mv "$root/bin/app-docker" "$tmp/app-docker"
run bash "$adapter" prepare
check "口 prepare: 専用の入口が必要" 2 quiet
mv "$tmp/app-docker" "$root/bin/app-docker"
run env APP_RC=8 bash "$adapter" prepare
check "口 prepare: build の終了コードを返す" 8 grep -qF 'build に失敗' "$tmp/err"
check "口 prepare: 下位コマンドの出力を捨てる" 8 test ! -s "$tmp/out"
: > "$CALLS"
run bash "$adapter" prepare
check "口 prepare: build を実行する" 0 test ! -s "$tmp/err"
for stage in "${names[@]}"; do
  run env DRIFT_SCAN_STACK_PREPARED=1 bash "$adapter" run-stage "$stage"
  check "口 run-stage: $stage を実行する" 0 true
done
for stage in build "${names[@]}"; do
  printf 'test\t%s\t%s\t%s\n' "$DRIFT_SCAN_RAILS_PROJECT" "$DRIFT_SCAN_RAILS_STATE_DIR" "$stage"
done > "$tmp/expected"
check "口 run-stage: 全呼び出しが同じ試験名と絶対パスを使う" 0 cmp -s "$CALLS" "$tmp/expected"
unset DRIFT_SCAN_RAILS_PROJECT DRIFT_SCAN_RAILS_STATE_DIR
export GITHUB_ACTIONS=true
: > "$CALLS"
{ cat "$tmp/scripts"; printf 'STAGE\tlint\nSTAGE\tsecurity\n'; } > "$tmp/ci"
run bash "$adapter" stages
check "口 stages: CI の実行は静的 2 段だけ" 0 cmp -s "$tmp/out" "$tmp/ci"
run bash "$adapter" prepare
check "口 prepare: CI では拒む" 4 quiet
run bash "$adapter" script dbcheck
check "口 script: CI でも対象外の手元コマンドを表示する" 0 grep -qxF 'bash bin/app-docker test "$DRIFT_SCAN_RAILS_PROJECT" "$DRIFT_SCAN_RAILS_STATE_DIR" dbcheck' "$tmp/out"
run bash "$adapter" run-stage dbcheck
check "口 run-stage: CI で DB 段を拒む" 4 quiet
run bash "$adapter" script unknown
check "口 script: 未知の段を拒む" 4 quiet
run bash "$adapter" run-stage lint
check "口 run-stage: CI で lint の終了コードを返す" 7 true
run bash "$adapter" run-stage security
printf '%s\n' 'bin/rubocop' 'bundle exec brakeman --quiet --no-pager --exit-on-warn --exit-on-error' > "$tmp/expected"
check "口 run-stage: CI のコマンドと引数は固定" 0 cmp -s "$CALLS" "$tmp/expected"

printf 'safe\n' > "$tmp/report"
run bash "$secrets" --file "$tmp/report"
check '報告の秘密検査: 所見なし' 0 test ! -s "$tmp/out"
printf '%s%s\n' 'ghp_' "$(printf 'a%.0s' {1..36})" > "$tmp/report"
run bash "$secrets" --file "$tmp/report"
check '報告の秘密検査: 所見を固定文面で出す' 1 grep -qxF '既知の秘密の形を検出しました。' "$tmp/err"
ln -s "$tmp/report" "$tmp/link"
run bash "$secrets" --file "$tmp/link"
check '報告の秘密検査: リンクを拒む' 2 test ! -s "$tmp/out"
printf 'stack-adapter.test: 合格 %s 件、不合格 %s 件\n' "$passed" "$failed"
[ "$failed" -eq 0 ]
