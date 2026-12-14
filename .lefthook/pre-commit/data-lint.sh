#!/bin/sh
# lefthook は script の job に glob を適用しないため、対象の staged ファイルをここで確認する。
[ -n "$(git diff --cached --name-only --diff-filter=ACMR -- '*.json' '*.jsonc' '*.yml' '*.yaml')" ] || exit 0
exec sh "$(dirname "$0")/../../lint/data.sh"
