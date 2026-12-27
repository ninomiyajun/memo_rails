#!/usr/bin/env bash
# harness-copy: source=home/agents/skills/project-harness-init/assets/parts/rails-harness/assets/stack-adapter.sh
# harness-copy: version=rules-2026.12.27-99
# harness-copy: sha256=59623e1b750bb5350444f71c9189aafd165d00abfd3e121888d77776a30a3dd6
# harness-copy: この 4 行と本体は手で変えない。正本を直して project-harness-init の「導入済みのプロジェクトの更新」で置き換える
# Rails の定期点検の段を列挙し、走査から準備と各段を実行する。
set -euo pipefail

stages=(lint security audit schemacheck dbcheck test)
ci_stages=(lint security)
brakeman=(brakeman --quiet --no-pager --exit-on-warn --exit-on-error)
ci=false
if [ "${GITHUB_ACTIONS:-}" = true ]; then ci=true; fi

local_error() {
  printf '%s\n' "$1" >&2
  exit 2
}

enter_root() {
  local root
  root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)" || return 2
  cd -- "$root" || return 2
}

check_local() {
  local project="${DRIFT_SCAN_RAILS_PROJECT:-}" state="${DRIFT_SCAN_RAILS_STATE_DIR:-}" parent
  if [ "$(uname -s)" != Darwin ] || [ ! -f bin/app-docker ] || [ -L bin/app-docker ]; then
    local_error '手元の点検には macOS の rails-docker と bin/app-docker が必要です。'
  fi
  local invalid='DRIFT_SCAN_RAILS_PROJECT に試験専用名、DRIFT_SCAN_RAILS_STATE_DIR に初期化済みの状態の親を指定してください。'
  [[ "$project" =~ ^[a-z0-9][a-z0-9-]*-drift-neg-test$ && ${#project} -le 55 ]] || local_error "$invalid"
  [[ "$state" == /* && -d "$state" ]] || local_error "$invalid"
  parent="$(cd -- "$state" && pwd -P)" || local_error "$invalid"
  while [ -n "$parent" ]; do
    [[ "$parent" -ef . ]] && local_error "$invalid"
    parent="${parent%/*}"
  done
}

app_docker() {
  bash bin/app-docker test "$DRIFT_SCAN_RAILS_PROJECT" "$DRIFT_SCAN_RAILS_STATE_DIR" "$1"
}

usage() {
  printf '%s\n' '使い方: stack-adapter.sh {stages|prepare|run-stage <名前>|script <名前>}' >&2
  exit 4
}

ci_command() {
  case "$2" in
    lint)
      if [ "$1" = script ]; then printf '%s\n' 'bin/rubocop'; else bin/rubocop; fi ;;
    security)
      if [ "$1" = script ]; then printf '%s\n' "bundle exec ${brakeman[*]}"; else bundle exec "${brakeman[@]}"; fi ;;
  esac
}

case "${1:-}" in
  stages)
    [ "$#" -eq 1 ] || usage
    printf 'SCRIPT\t%s\n' "${stages[@]}"
    if [ "$ci" = true ]; then
      printf 'STAGE\t%s\n' "${ci_stages[@]}"
    else
      printf 'STAGE\t%s\n' "${stages[@]}"
      printf 'PREPARE\tprepare\n'
    fi
    ;;
  prepare)
    [ "$#" -eq 1 ] && [ "$ci" = false ] || usage
    enter_root
    check_local
    rc=0
    app_docker build </dev/null >/dev/null 2>&1 || rc=$?
    if [ "$rc" -ne 0 ]; then
      printf '試験イメージの build に失敗しました（終了コード %s）。\n' "$rc" >&2
      exit "$rc"
    fi
    ;;
  run-stage|script)
    [ "$#" -eq 2 ] || usage
    case "$2" in lint|security|audit|schemacheck|dbcheck|test) ;; *) usage ;; esac
    if [ "$ci" = true ]; then
      case "$2" in
        lint|security)
          if [ "$1" = run-stage ]; then enter_root; fi
          ci_command "$1" "$2"
          exit $? ;;
        *) [ "$1" = script ] || usage ;;
      esac
    fi
    if [ "$1" = script ]; then
      printf 'bash bin/app-docker test "$DRIFT_SCAN_RAILS_PROJECT" "$DRIFT_SCAN_RAILS_STATE_DIR" %s\n' "$2"
    else
      [ "${DRIFT_SCAN_STACK_PREPARED:-}" = 1 ] ||
        local_error '先に drift-scan.sh から準備を実行してください。'
      enter_root
      check_local
      app_docker "$2"
    fi
    ;;
  *) usage ;;
esac
