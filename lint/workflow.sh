#!/bin/sh
# .github/workflows を検査する（--staged は index の内容）。違反は終了コード 1。
# ツールを差し替える場合はこのファイルだけを変更する。
set -eu

LINTER_IMAGE="rhysd/actionlint:1.7.12@sha256:b1934ee5f1c509618f2508e6eb47ee0d3520686341fec936f3b79331f9315667"

# shellcheck source=lint/common.sh
. "$(dirname "$0")/common.sh"

# actionlint はリポジトリ内の全 workflow を検査するため、file の指定は使わない。
lint_path() {
  in_container "$1"
}

# actionlint はワークフローが無いと失敗するため、先に終了する。
if ! ls "$lint_root"/.github/workflows/*.yml >/dev/null 2>&1 &&
  ! ls "$lint_root"/.github/workflows/*.yaml >/dev/null 2>&1; then
  echo "検査対象のワークフローがありません。"
  exit 0
fi

expect_exit 0 valid .github/workflows/canary.yml <<'EOF'
on: push
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - run: echo "${{ github.sha }}"
EOF

expect_exit 1 undefined-context .github/workflows/canary.yml <<'EOF'
on: push
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - run: echo "${{ nosuchcontext.value }}"
EOF

expect_exit 1 unknown-needs .github/workflows/canary.yml <<'EOF'
on: push
jobs:
  build:
    needs: nosuchjob
    runs-on: ubuntu-latest
    steps:
      - run: echo ok
EOF

lint_path "$lint_root"
