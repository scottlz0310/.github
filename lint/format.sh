#!/bin/sh
# Git で追跡している Markdown / JSON / YAML の整形を検査する。--staged は index の内容、--write は整形して書き換える。
# 違反は終了コード 1。設定は format-biome.json で、利用側の biome.json は読まない。
# .gitattributes で linguist-generated を付けたファイルとシンボリックリンクは対象外。改行は LF を前提にする。
# ツールを差し替える場合は、このファイル、format-biome.json、biome.sh を変更する。
set -eu

# shellcheck source=lint/biome.sh
. "$(dirname "$0")/biome.sh"
# shellcheck source=lint/common.sh
. "$(dirname "$0")/common.sh"

config="$(host_path "$(dirname "$0")")/format-biome.json"
run_user=

# run_format <dir> <ro|rw> <biome format の引数...>
run_format() {
  repo_dir=$1
  access=$2
  shift 2
  docker run --rm --network none ${run_user:+--user "$run_user"} \
    -v "$(host_path "$repo_dir"):/repo:$access" -v "$config:/config/biome.json:ro" -w /repo \
    "$LINTER_IMAGE" format --config-path=/config --no-errors-on-unmatched --files-ignore-unknown=true \
    --files-max-size="$BIOME_FILES_MAX_SIZE" "$@"
}

lint_path() {
  target=$1
  shift
  run_format "$target" ro "$@"
}

expect_exit 0 valid-markdown canary.md <<'EOF'
# title

```json
{"code block":"is not formatted"}
```
EOF

expect_exit 1 unformatted-markdown canary.md <<'EOF'
*   item
EOF

expect_exit 1 unformatted-json canary.json <<'EOF'
{"a":1}
EOF

expect_exit 1 unformatted-yaml canary.yml <<'EOF'
a:    1
EOF

write=
if [ "${1:-}" = "--write" ]; then
  write=1
  # Linux ではコンテナが書いたファイルの所有者が root にならないようにする。Git Bash（pwd -W がある）では指定しない。
  if ! pwd -W >/dev/null 2>&1; then
    run_user="$(id -u):$(id -g)"
  fi
  lint_path() {
    target=$1
    shift
    run_format "$target" rw --write "$@"
  }
fi

# commit 時は、index の .gitattributes に従う。
cached=
if [ "${1:-}" = "--staged" ]; then
  cached=--cached
fi

list="$canary_root/files"
git -c core.quotepath=false ls-files -s -- '*.md' '*.json' '*.jsonc' '*.yml' '*.yaml' |
  sed '/^120000 /d; s/^[^	]*	//' |
  git -c core.quotepath=false check-attr ${cached:+"$cached"} --stdin linguist-generated |
  sed '/: linguist-generated: set$/d; /: linguist-generated: true$/d; s/: linguist-generated: [^:]*$//' >"$list"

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

if [ "$result" -ne 0 ] && [ -z "$write" ]; then
  echo "整形されていないファイルがあります。'lefthook run format-fix' で整形し、差分を確認して git add してください。" >&2
fi
exit "$result"
