#!/bin/sh
# commit 時の hook が、作業ツリーではなく commit される内容を検査することを確認する。
set -eu

source_root=$(cd "$(dirname "$0")/.." && pwd)
repo=$(mktemp -d)
trap 'rm -rf "$repo"' EXIT
cd "$repo"
git init -q
git config core.autocrlf false

failed=0
# expect <期待する終了コード> <hook> <説明>
expect() {
  status=0
  output=$(sh "$source_root/.lefthook/pre-commit/$2.sh" 2>&1) || status=$?
  if [ "$status" -ne "$1" ]; then
    printf '%s\n' "$output" >&2
    echo "NG: $3（終了コード $status、期待値 $1）" >&2
    failed=1
  else
    echo "OK: $3"
  fi
}

reset_repo() {
  git rm -rqf --cached --ignore-unmatch . >/dev/null
  rm -rf .github data.json
  mkdir -p .github/workflows
}

workflow() {
  printf 'on: push\njobs:\n  a:\n%s    runs-on: ubuntu-latest\n    steps:\n      - run: echo\n' "${1:-}"
}

reset_repo
expect 0 data-lint "対象が staged に無ければ終了する"

echo '{ "a": 1,, }' >data.json
git add data.json
echo '{ "a": 1 }' >data.json
expect 1 data-lint "staged の壊れた JSON は、作業ツリーを直しても拒否する"

echo '{ "a": 1 }' >data.json
git add data.json
echo '{ "a": 1,, }' >data.json
expect 0 data-lint "作業ツリーだけの破損は、commit を止めない"

reset_repo
workflow '    needs: nosuchjob
' >.github/workflows/caller.yml
git add .github
workflow >.github/workflows/caller.yml
expect 1 workflow-lint "staged の壊れたワークフローは、作業ツリーを直しても拒否する"

reset_repo
printf 'on: push\njobs:\n  a:\n    uses: ./.github/workflows/callee.yml\n' >.github/workflows/caller.yml
git add .github/workflows/caller.yml
printf 'on: workflow_call\njobs:\n  b:\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo\n' >.github/workflows/callee.yml
expect 1 workflow-lint "未追跡の呼び出し先は、存在しないものとして扱う"

git add .github/workflows/callee.yml
expect 0 workflow-lint "呼び出し先を staged にすれば通る"

exit "$failed"
