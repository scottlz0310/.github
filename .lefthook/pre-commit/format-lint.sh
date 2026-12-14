#!/bin/sh
# lefthook は script の job に glob を適用しないため、対象の staged ファイルをここで確認する。
# .gitattributes は対象外の指定を変えるため含める。
[ -n "$(git diff --cached --name-only --no-renames -- '*.md' '*.json' '*.jsonc' '*.yml' '*.yaml' '*.gitattributes')" ] || exit 0
exec sh "$(dirname "$0")/../../lint/format.sh" --staged
