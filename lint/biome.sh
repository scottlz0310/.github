# data.sh と format.sh が使う Biome の共通設定。版はここだけに書く。
# shellcheck shell=sh disable=SC2034
LINTER_IMAGE="ghcr.io/biomejs/biome:2.6.10@sha256:c80979f52821ead44985db66b9d5ccdabf6336e6cff29193aad1d72f63fb1872"
# Biome は上限（既定 1 MiB）を超えるファイルを、警告だけで検査せずに成功する。
# GitHub が受け付けるファイルの上限（100 MiB）にして、読み飛ばしを防ぐ。
BIOME_FILES_MAX_SIZE=104857600
