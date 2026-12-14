# lint/*.sh が読み込む共通処理。
# 読み込む側は LINTER_IMAGE と lint_path <dir> [file...] を定義する。違反は終了コード 1。
# shellcheck shell=sh

# Git Bash が /repo などの引数を Windows の path に変換しないようにする。
export MSYS_NO_PATHCONV=1

# Docker に渡す path。pwd -W は Git Bash だけが持ち、Windows 形式を返す。
host_path() {
  (cd "$1" && { pwd -W 2>/dev/null || pwd; })
}

in_container() {
  dir=$1
  shift
  docker run --rm --network none -v "$(host_path "$dir"):/repo:ro" -w /repo "$LINTER_IMAGE" "$@"
}

canary_root=$(mktemp -d)
trap 'rm -rf "$canary_root"' EXIT

# 何も検出しないまま成功する状態を防ぐため、検査の前に毎回確認する。
# expect_exit <期待する終了コード> <名前> <file> （内容は標準入力）
expect_exit() {
  expected=$1
  name=$2
  file=$3
  root="$canary_root/$name"
  mkdir -p "$root/.git" "$(dirname "$root/$file")"
  cat >"$root/$file"
  chmod -R a+rX "$canary_root"
  status=0
  output=$(lint_path "$root" "$file" 2>&1) || status=$?
  if [ "$status" -ne "$expected" ]; then
    printf '%s\n' "$output" >&2
    echo "canary '$name' が終了コード $status で終了しました（期待値 $expected）。Docker の起動と linter の契約を確認してください。" >&2
    exit 1
  fi
}
