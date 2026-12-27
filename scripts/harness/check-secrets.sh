#!/usr/bin/env bash
# harness-copy: source=home/agents/skills/project-harness-init/assets/parts/rails-harness/assets/check-secrets.sh
# harness-copy: version=rules-2026.12.27-99
# harness-copy: sha256=9fd181f0853d760dc2321ea9f37766377c0ce27437c3b7f1fa15504ab66bfa80
# harness-copy: この 4 行と本体は手で変えない。正本を直して project-harness-init の「導入済みのプロジェクトの更新」で置き換える
# 公開前の報告 1 ファイルを調べる。
set -euo pipefail

if [ "$#" -ne 2 ] || [ "$1" != --file ] || [[ "$2" != /* ]]; then
  printf '%s\n' '報告ファイルの絶対パスが必要です。' >&2
  exit 2
fi
if [ ! -f "$2" ] || [ -L "$2" ] || [ ! -r "$2" ]; then
  printf '%s\n' '報告の秘密検査を実行できません。' >&2
  exit 2
fi

# node-secrets/assets/check-secrets.mjs の SIMPLE_PATTERNS と対応する。
# 変更時は project-harness-init-engine-acceptance.sh で両方を確認する。
rc=0
LC_ALL=C grep -aE \
  -e 'gh[pousr]_[A-Za-z0-9]{36,}' \
  -e 'github_pat_[A-Za-z0-9_]{22,}' \
  -e 'sk-ant-[a-z0-9]+-[A-Za-z0-9_-]{20,}' \
  -e '(^|[^A-Za-z0-9_])sk-[A-Za-z0-9_-]{20,}' \
  -e 'AKIA[0-9A-Z]{16}' \
  -e 'xox[abposr]-[A-Za-z0-9-]{10,}' \
  -e 'AIza[0-9A-Za-z_-]{35}' \
  -e 'npm_[A-Za-z0-9]{36}' \
  -e 'BEGIN [A-Z ]*PRIVATE KEY' \
  -- "$2" >/dev/null 2>&1 || rc=$?
case "$rc" in
  0) printf '%s\n' '既知の秘密の形を検出しました。' >&2; exit 1 ;;
  1) exit 0 ;;
  *) printf '%s\n' '報告の秘密検査を実行できません。' >&2; exit 2 ;;
esac
