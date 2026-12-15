#!/bin/sh
# commit 時の hook が、作業ツリーではなく commit される内容を検査することを確認する。
set -eu

source_root=$(cd "$(dirname "$0")/.." && pwd)
repo=$(mktemp -d)
trap 'rm -rf "$repo"' EXIT
cd "$repo"
git init -q
git config core.autocrlf false
git config core.hooksPath .git/hooks
git config user.name test
git config user.email test@example.com

failed=0
# expect <期待する終了コード> <hook> <説明>
# 環境変数（GIT_INDEX_FILE など）を実際の commit とそろえるため、git commit の hook として実行する。
# 履歴を増やさないように、hook は常に commit を中止する。
expect() {
  # スクリプトの path は環境変数で渡し、hook の本文には埋め込まない（path 中の $ が展開されるため）。
  cat >.git/hooks/pre-commit <<'EOF'
#!/bin/sh
sh "$HOOK_SCRIPT" >.git/hook.log 2>&1
echo $? >.git/hook.status
exit 1
EOF
  chmod +x .git/hooks/pre-commit
  rm -f .git/hook.status .git/hook.log
  HOOK_SCRIPT="$source_root/.lefthook/pre-commit/$2.sh" git commit -q --allow-empty -m test >/dev/null 2>&1 || true
  status=$(cat .git/hook.status)
  if [ "$status" -ne "$1" ]; then
    cat .git/hook.log >&2
    echo "NG: $3（終了コード $status、期待値 $1）" >&2
    failed=1
  else
    echo "OK: $3"
  fi
}

reset_repo() {
  git rm -rqf --cached --ignore-unmatch . >/dev/null
  find . -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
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

reset_repo
link=$(printf 'target.json' | git hash-object -w --stdin)
git update-index --add --cacheinfo "120000,$link,alias.json"
echo '{ "a": 1 }' >target.json
git add target.json
expect 0 data-lint "追跡中のシンボリックリンクがあっても、検査は失敗しない"

# GitHub が受け付ける上限（100 MiB）ちょうどの大きさにする。max_size_json <内容>
max_size_json() {
  printf '%s' "$1"
  head -c "$((104857600 - ${#1}))" /dev/zero | tr '\0' ' '
}

reset_repo
max_size_json '{ "a": 1,, }' >data.json
git add data.json
expect 1 data-lint "100 MiB の壊れた JSON を拒否する"

reset_repo
printf '* text=auto eol=lf\n' >.gitattributes
printf '# title\n\ntext\n' >doc.md
git add .gitattributes doc.md
printf '* text=auto eol=crlf\n' >.gitattributes
expect 0 format-lint "ステージしていない .gitattributes の変更に左右されない"

# assert_file <file> <期待する内容> <説明>
assert_file() {
  if [ "$(cat "$1")" = "$2" ]; then
    echo "OK: $3"
  else
    echo "NG: $3" >&2
    head -c 200 "$1" >&2
    failed=1
  fi
}

reset_repo
expect 0 format-lint "整形の対象が staged に無ければ終了する"

printf '{"a":1}\n' >data.json
git add data.json
printf '{ "a": 1 }\n' >data.json
expect 1 format-lint "staged の未整形の JSON は、作業ツリーを直しても拒否する"

git add data.json
printf '{"a":1}\n' >data.json
expect 0 format-lint "作業ツリーだけの未整形は、commit を止めない"

reset_repo
git config core.autocrlf true
printf '# title\n\ntext\n' >doc.md
git add doc.md 2>/dev/null
expect 0 format-lint "core.autocrlf=true でも、整形済みのファイルは通る"
git config core.autocrlf false

reset_repo
printf '{"a":1}\n' >generated.json
link=$(printf 'generated.json' | git hash-object -w --stdin)
git update-index --add --cacheinfo "120000,$link,link.md"
git add generated.json
expect 1 format-lint "対象外の指定が無ければ、生成ファイルも検査する"

printf 'generated.json linguist-generated\n' >.gitattributes
git add .gitattributes
expect 0 format-lint "linguist-generated のファイルとシンボリックリンクは検査しない"

printf '*   item\n' >doc.md
git add doc.md
expect 1 format-lint "未整形の Markdown を拒否する"

printf '{"b":2}\n' >other.json
git add other.json

status=0
output=$(sh "$source_root/.lefthook/format-fix/format-fix.sh" 2>&1) || status=$?
if [ "$status" -ne 0 ]; then
  printf '%s\n' "$output" >&2
  echo "NG: format-fix が終了コード $status で終了しました" >&2
  failed=1
fi
assert_file other.json '{ "b": 2 }' "format-fix は追跡ファイルを整形する"
assert_file generated.json '{"a":1}' "format-fix は対象外のファイルを書き換えない"
git add doc.md other.json
expect 0 format-lint "format-fix のあとは commit できる"

reset_repo
max_size_json '{"a":1}' >data.json
git add data.json
expect 1 format-lint "100 MiB の未整形の JSON を拒否する"
sh "$source_root/.lefthook/format-fix/format-fix.sh" >/dev/null 2>&1 || failed=1
assert_file data.json '{ "a": 1 }' "format-fix は 100 MiB のファイルも整形する"

# mise_config <tools の行...>
mise_config() {
  printf '[tools]\n' >mise.toml
  printf '%s\n' "$@" >>mise.toml
  git add mise.toml
}

# dockerfile <行...>
dockerfile() {
  printf '%s\n' "$@" >Dockerfile
  git add Dockerfile
}

reset_repo
dockerfile 'FROM node:26.0.0-alpine'
expect 0 version-lint "mise.toml が無ければ検査しない"

mise_config 'node = "26.1.0"' 'bun = { version = "1.4.0" }'
expect 1 version-lint "mise.toml と違う版のイメージを拒否する"

dockerfile 'FROM node:26.1.0-alpine'
printf 'FROM node:26.0.0-alpine\n' >Dockerfile
expect 0 version-lint "作業ツリーだけのずれは、commit を止めない"

dockerfile 'FROM node:26.0.0-alpine'
printf 'FROM node:26.1.0-alpine\n' >Dockerfile
expect 1 version-lint "staged のずれは、作業ツリーを直しても拒否する"

dockerfile 'FROM --platform=$BUILDPLATFORM docker.io/library/node:26.1.0-alpine AS node' \
  'COPY --from=oven/bun:1.4.0-alpine /usr/local/bin/bun /usr/local/bin/bun' \
  'FROM node AS runtime' 'COPY --from=node /app /app' 'FROM gcr.io/distroless/static-debian12'
expect 0 version-lint "一致する版、ステージ名の参照、対象外のイメージは通る"

dockerfile 'FROM node:26.1.0-alpine' 'COPY --from=oven/bun:1.3.0 /usr/local/bin/bun /usr/local/bin/bun'
expect 1 version-lint "COPY --from のイメージの版も比較する"

dockerfile 'FROM node:26-alpine'
expect 1 version-lint "mise.toml より粗い版の指定を拒否する"

dockerfile 'ARG NODE_VERSION=26.1.0' 'FROM node:${NODE_VERSION}-alpine'
expect 1 version-lint "版を読み取れないタグは拒否する"

dockerfile 'FROM \' '  node:26.0.0-alpine'
expect 1 version-lint "継続行に分けた FROM の版も比較する"

dockerfile '# escape=`' 'FROM `' '# コメント' '  node:26.0.0-alpine'
expect 1 version-lint "escape 指令の継続行の版も比較する"

dockerfile 'FROM node:26.1.0-alpine' 'RUN echo \\' 'FROM node:26.0.0-alpine'
expect 1 version-lint "エスケープ文字を重ねた行末は継続行にしない"

dockerfile 'FROM node:26.1.0-alpine' 'COPY <<EOF /example.Dockerfile' 'FROM node:26.0.0-alpine' 'EOF' \
  'RUN <<-"A" cat <<B' 'FROM node:26.0.0-alpine' '	A' 'COPY --from=node:26.0.0 /a /a' 'B'
expect 0 version-lint "ヒアドキュメントの本文は命令として扱わない"

dockerfile 'FROM node:26.1.0-alpine' 'RUN cat <<EOF' 'text' 'EOF' 'FROM node:26.0.0-alpine'
expect 1 version-lint "ヒアドキュメントより後の命令は比較する"

dockerfile 'FROM node:26.1.0-alpine' 'RUN cat <<EOF' 'FROM node:26.0.0-alpine'
expect 1 version-lint "終端の無いヒアドキュメントは拒否する"

dockerfile '  # escape=`' 'FROM `' '  node:26.0.0-alpine'
expect 1 version-lint "字下げした escape 指令の継続行の版も比較する"

dockerfile 'FROM node:26.1.0-alpine' "COPY <<'E\\OF' /foo" 'text' 'E\OF'
expect 0 version-lint "単一引用符の中のバックスラッシュは、終端に残す"

dockerfile 'FROM "node:26.0.0-alpine"'
expect 1 version-lint "引用符で囲んだ FROM のイメージも比較する"

dockerfile 'FROM node:26.1.0-alpine' 'COPY --from="node:26.0.0-alpine" /a /a'
expect 1 version-lint "引用符で囲んだ COPY --from のイメージも比較する"

dockerfile 'FROM node:26.1.0-alpine' "RUN true # don't <<EOF"
expect 0 version-lint "引用符が閉じていない行は、ヒアドキュメントと扱わない"

mise_config 'node = ["25", "26"]'
dockerfile 'FROM node:26.1.0-alpine'
expect 0 version-lint "mise.toml がより粗い版や複数の版でも、含まれていれば通る"

mkdir -p app
printf 'FROM node:24.0.0\n' >app/web.Dockerfile
printf 'FROM node:24.0.0\n' >Dockerfile.dockerignore
git add app Dockerfile.dockerignore
expect 1 version-lint "サブディレクトリの Dockerfile も検査する"

git rm -qf app/web.Dockerfile
expect 0 version-lint ".dockerignore は検査しない"

exit "$failed"
