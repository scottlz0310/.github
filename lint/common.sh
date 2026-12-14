# lint/*.sh が読み込む共通処理。
# 読み込む側は LINTER_IMAGE と lint_path <dir> [file...] を定義する。違反は終了コード 1。
# 検査対象は lint_root。引数が --staged なら commit される内容（index）、なければ作業ツリー。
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

# 作業ツリーには、commit されない変更や未追跡ファイルがある。
# commit 時は index を展開し、CI が checkout する内容と同じものを検査する。
lint_root=.
if [ "${1:-}" = "--staged" ]; then
  lint_root="$(host_path "$canary_root")/staged"
  mkdir -p "$lint_root/.git"
  # 利用側の改行変換の設定と、ステージしていない .gitattributes に左右されないようにする。
  # work tree を展開先にすると、git は展開先（なければ index）の .gitattributes を読む。
  # git commit は GIT_INDEX_FILE を相対 path で渡すことがある。--work-tree を指定すると
  # その path は解決されず、何も展開しないまま成功するため、絶対 path にする。
  case "${GIT_INDEX_FILE:-}" in
    '' | /* | ?:*) ;;
    *)
      GIT_INDEX_FILE="$(host_path .)/$GIT_INDEX_FILE"
      export GIT_INDEX_FILE
      ;;
  esac
  git -c core.autocrlf=false -c core.eol=lf --work-tree="$lint_root" checkout-index --all
fi

# 何も検出しないまま成功する状態を防ぐため、検査の前に毎回確認する。
# expect_exit <期待する終了コード> <名前> <file> （内容は標準入力）
expect_exit() {
  expected=$1
  name=$2
  file=$3
  root="$canary_root/$name"
  mkdir -p "$root/.git" "$(dirname "$root/$file")"
  cat >"$root/$file"
  # chmod -R は、Git Bash ではシンボリックリンクで失敗する。
  find "$canary_root" ! -type l -exec chmod a+rX {} +
  status=0
  output=$(lint_path "$root" "$file" 2>&1) || status=$?
  if [ "$status" -ne "$expected" ]; then
    printf '%s\n' "$output" >&2
    echo "canary '$name' が終了コード $status で終了しました（期待値 $expected）。Docker の起動と linter の契約を確認してください。" >&2
    exit 1
  fi
}
