# Changelog

このファイルは、このリポジトリを参照する利用側に影響する変更を記録します。
形式は [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)、版は [Semantic Versioning](https://semver.org/spec/v2.0.0.html) に従います。

## [Unreleased]

### Added

- MIT の `LICENSE` を追加した。

### Changed

- `.gitignore` に `.env` / `.env.*`（`.env.example` は除く）を追加し、秘密情報を誤ってコミットしないようにした。

## [2.2.0] - 2026-12-15

### Added

- 任意の検査 `version-lint` を追加しました（`lefthook/version-lint.yml`、`actions/version-lint`）。`mise.toml` の版と、Dockerfile が使う公式イメージの版が一致するかを検査します。Renovate が片方だけを先に更新した状態で、マージされることを防ぎます。

## [2.1.1] - 2026-12-14

### Fixed

- v2.1.0 の不具合を直しました。通常の `git commit` で、commit 時の検査（`workflow-lint` / `data-lint` / `format-lint`）が何も検査せずに成功していました。CI の検査は影響を受けません。v2.1.0 は使わないでください。

## [2.1.0] - 2026-12-14

### Added

- Markdown / JSON / YAML の整形を検査する `format-lint` を追加しました（`lefthook/format-lint.yml` と `actions/format-lint`）。有効にしたリポジトリだけが対象です。`lefthook run format-fix` で整形できます。

### Fixed

- 追跡中のシンボリックリンクがあるリポジトリで、Git Bash の commit 時の検査が何も表示せずに失敗する不具合を直しました。
- `data-lint` が 1 MiB を超えるファイルを検査せずに成功する不具合を直しました。大きい JSON / YAML に違反があると、新しく失敗するようになります。
- commit 時の検査が、ステージしていない `.gitattributes` の変更に左右される不具合を直しました。

## [2.0.0] - 2026-12-14

### Added

- ワークフローと JSON / YAML の検査を、commit 時（lefthook の `remotes`）と CI（composite action）で同じ実装から実行できるようにしました。commit 時は index の内容を検査します。使い方は `lint/README.md` を参照してください。
- `actions/data-lint` を追加しました。JSON / YAML の構文と lint を検査します（整形と Markdown は対象外です）。
- `release-automate` によるリリース手順を追加しました。

### Removed

- **破壊的変更**: `.github/workflows/reusable-workflow-lint.yml` を削除しました。reusable workflow を呼ぶ job を、`actions/checkout` と `scottlz0310/.github/actions/workflow-lint` を実行する job に置き換えてください。

## [1.0.0] - 2026-12-14

### Added

- GitHub Actions のワークフローを検査する reusable workflow（`reusable-workflow-lint.yml`）を追加しました。

[Unreleased]: https://github.com/scottlz0310/.github/compare/v2.2.0...HEAD
[2.2.0]: https://github.com/scottlz0310/.github/compare/v2.1.1...v2.2.0
[2.1.1]: https://github.com/scottlz0310/.github/compare/v2.1.0...v2.1.1
[2.1.0]: https://github.com/scottlz0310/.github/compare/v2.0.0...v2.1.0
[2.0.0]: https://github.com/scottlz0310/.github/compare/v1.0.0...v2.0.0
[1.0.0]: https://github.com/scottlz0310/.github/releases/tag/v1.0.0
