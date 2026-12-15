#!/bin/sh
# lefthook は script の job に glob を適用しないため、対象の staged ファイルをここで確認する。
# 削除や移動でも対象が変わるため、変更の種類は絞らない。
[ -n "$(git diff --cached --name-only --no-renames -- mise.toml .mise.toml \
  ':(glob)**/Dockerfile' ':(glob)**/Dockerfile.*' ':(glob)**/*.Dockerfile' ':(glob)**/Containerfile')" ] || exit 0
exec sh "$(dirname "$0")/../../lint/version.sh" --staged
