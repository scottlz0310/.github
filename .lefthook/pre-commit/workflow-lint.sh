#!/bin/sh
# lefthook は script の job に glob を適用しないため、対象の staged ファイルをここで確認する。
# 削除や移動でも参照が壊れるため、変更の種類は絞らない。
[ -n "$(git diff --cached --name-only --no-renames -- '.github/workflows/*.yml' '.github/workflows/*.yaml' \
  '.github/actionlint.yml' '.github/actionlint.yaml' '*action.yml' '*action.yaml')" ] || exit 0
exec sh "$(dirname "$0")/../../lint/workflow.sh" --staged
