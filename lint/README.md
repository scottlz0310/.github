# 共有 lint

GitHub Actions のワークフロー、JSON / YAML、整形、版の一致の検査を、commit 時と CI で同じ実装から実行します。ツール名とイメージは `lint/*.sh` だけに書き、利用側のリポジトリには書きません。

| 検査            | 内容                                      | lefthook の設定              | CI の action            |
| --------------- | ----------------------------------------- | ---------------------------- | ----------------------- |
| `workflow-lint` | ワークフローの構文と意味                  | `lefthook/workflow-lint.yml` | `actions/workflow-lint` |
| `data-lint`     | JSON / YAML の構文と lint（整形は見ない） | `lefthook/data-lint.yml`     | `actions/data-lint`     |
| `format-lint`   | Markdown / JSON / YAML の整形             | `lefthook/format-lint.yml`   | `actions/format-lint`   |
| `version-lint`  | `mise.toml` と Dockerfile の版の一致      | `lefthook/version-lint.yml`  | `actions/version-lint`  |

TS / Node.js のプロジェクトは自分の Biome で検査するため、`data-lint` と `format-lint` は使いません。

commit 時は index の内容（commit される内容）を、CI は checkout した内容を検査します。hook の動作は `sh lint/test.sh` で確認します。

## 前提

- Docker が起動していること。停止中は、対象ファイルを含む commit が失敗します。

## 導入

`lefthook.yml`（`ref` はタグを指定します。commit SHA は指定できません）:

```yaml
remotes:
  - git_url: https://github.com/scottlz0310/.github
    ref: <タグ>
    configs:
      - lefthook/workflow-lint.yml
      - lefthook/data-lint.yml
```

CI のワークフロー（`ref` には、同じタグが指す commit SHA を指定します）:

```yaml
steps:
  - uses: actions/checkout@v7
    with:
      persist-credentials: false
  - uses: scottlz0310/.github/actions/workflow-lint@<SHA> # <タグ>
  - uses: scottlz0310/.github/actions/data-lint@<SHA> # <タグ>
```

lefthook は remote の取得に失敗しても commit を続行します。CI を最後の関門にしてください。

## 整形の検査（`format-lint`）

任意の検査です。使う場合は、`configs` に `lefthook/format-lint.yml` を、CI に `actions/format-lint` を追加します。

- 整形の設定は `lint/format-biome.json` で、利用側の `biome.json` は読みません。コードブロックの中は整形しません。
- 大きいファイルも、GitHub のファイル上限の 100 MiB まで対象です。大きい生成ファイルは、下記の `linguist-generated` で対象外にします。
- 見るのは整形だけです。Markdown の見出しの段飛びやリンク切れは指摘しません。
- 改行は LF を前提にします。`.gitattributes` に `* text=auto eol=lf` を指定してください。
- 生成ファイルなどを対象外にするには、`.gitattributes` に `<path> linguist-generated` を指定します。`.gitattributes` の変更も commit 時の検査の対象です。
- 整形するには `lefthook run format-fix` を実行し、差分を確認して `git add` します。作業ツリーの追跡ファイルを書き換えます。
- 導入するときは、先に一括整形だけの commit を作ってください。

## 版の一致の検査（`version-lint`）

任意の検査です。`mise.toml`（または `.mise.toml`）と Dockerfile の両方で版を指定するリポジトリで使います。TS / Node.js のプロジェクトも対象です。使う場合は、`configs` に `lefthook/version-lint.yml` を、CI に `actions/version-lint` を追加します。

Renovate は、ファイルごとに配信元と公開時刻が違うため、片方だけを先に更新することがあります。この検査を入れると、ずれた状態の PR は CI が失敗します。

- 対象は、Git で追跡している `Dockerfile`、`Dockerfile.*`、`*.Dockerfile`、`Containerfile` の、`FROM` と `COPY --from` です。
- 比べるのは、Docker Hub の公式イメージ `node`、`oven/bun`、`golang`、`python`、`rust` と、`mise.toml` の同じツールです。`mise.toml` に書いていないツールは比べません。`go.mod` だけで管理する Go は対象外です。
- イメージの版は、`mise.toml` の版と同じか、より細かい指定にします（`mise.toml` が `26.1.0` のとき、`node:26-alpine` は違反です）。
- タグを `ARG` で組み立てると版を読み取れないため、違反になります。イメージ名そのものを `ARG` で組み立てた場合と、ほかのレジストリの名前は検査できません。

## 利用側が依存するもの

違反があれば終了コード 1、なければ 0 です。ツールを差し替えても、この契約は変えません。各スクリプトは実行のたびに、正しい入力を通し、壊れた入力を拒否することを確認します。
