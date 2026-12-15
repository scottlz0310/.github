#!/bin/sh
# mise.toml の版と、Git で追跡している Dockerfile のイメージの版が一致するかを検査する。
# --staged は index の内容。違反は終了コード 1。
# ツールを差し替える場合は、このファイルと version.js を変更する。
set -eu

LINTER_IMAGE="oven/bun:1.4.5-alpine@sha256:da816670775f4c2b4e990b6b1847cf5540dcdc721a42033dd331ce7a88ba6a3b"

# shellcheck source=lint/common.sh
. "$(dirname "$0")/common.sh"

script="$(host_path "$(dirname "$0")")/version.js"

lint_path() {
  dir=$1
  shift
  docker run --rm --network none \
    -v "$(host_path "$dir"):/repo:ro" -v "$script:/lint/version.js:ro" -w /repo \
    "$LINTER_IMAGE" bun /lint/version.js "$@"
}

if [ ! -f "$lint_root/mise.toml" ] && [ ! -f "$lint_root/.mise.toml" ]; then
  echo "検査対象の mise.toml がありません。"
  exit 0
fi

list="$canary_root/files"
git -c core.quotepath=false ls-files -- \
  ':(glob)**/Dockerfile' ':(glob)**/Dockerfile.*' ':(glob)**/*.Dockerfile' ':(glob)**/Containerfile' >"$list"

set --
while IFS= read -r file; do
  case "$file" in *.dockerignore) continue ;; esac
  # 追跡中でも作業ツリーから削除されたファイルは対象外にする。
  [ -f "$lint_root/$file" ] || continue
  set -- "$@" "$file"
done <"$list"
if [ "$#" -eq 0 ]; then
  echo "検査対象の Dockerfile がありません。"
  exit 0
fi

canary_config() {
  mkdir -p "$canary_root/$1"
  printf '[tools]\nnode = "26.1.0"\n' >"$canary_root/$1/mise.toml"
}

canary_config same-version
expect_exit 0 same-version Dockerfile <<'EOF'
FROM node:26.1.0-alpine
EOF

canary_config other-version
expect_exit 1 other-version Dockerfile <<'EOF'
FROM node:26.0.0-alpine
EOF

lint_path "$lint_root" "$@"
