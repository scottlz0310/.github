#!/bin/sh
# Git で追跡している JSON / YAML の構文と lint を検査する（整形は見ない。--staged は index の内容）。
# 違反は終了コード 1。
# ツールを差し替える場合は、このファイルと biome.sh を変更する。
set -eu

# shellcheck source=lint/biome.sh
. "$(dirname "$0")/biome.sh"
# shellcheck source=lint/common.sh
. "$(dirname "$0")/common.sh"

lint_path() {
  dir=$1
  shift
  in_container "$dir" check --formatter-enabled=false --assist-enabled=false \
    --no-errors-on-unmatched --files-ignore-unknown=true \
    --files-max-size="$BIOME_FILES_MAX_SIZE" "$@"
}

expect_exit 0 valid-json canary.json <<'EOF'
{ "a": 1 }
EOF

expect_exit 0 valid-yaml canary.yml <<'EOF'
a: 1
EOF

expect_exit 1 broken-json canary.json <<'EOF'
{ "a": 1,, }
EOF

expect_exit 1 broken-yaml canary.yml <<'EOF'
a:
	- b: : :
EOF

list="$canary_root/files"
git -c core.quotepath=false ls-files -- '*.json' '*.jsonc' '*.yml' '*.yaml' >"$list"

# Windows のコマンドライン長の上限を超えないように分割する。
result=0
set --
while IFS= read -r file; do
  # 追跡中でも作業ツリーから削除されたファイルは対象外にする。
  [ -f "$lint_root/$file" ] || continue
  set -- "$@" "$file"
  if [ "$#" -ge 100 ]; then
    lint_path "$lint_root" "$@" || result=$?
    set --
  fi
done <"$list"
if [ "$#" -gt 0 ]; then
  lint_path "$lint_root" "$@" || result=$?
fi
exit "$result"
