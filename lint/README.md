# 共有 lint

GitHub Actions のワークフローと JSON / YAML の検査を、commit 時と CI で同じ実装から実行します。ツール名とイメージは `lint/*.sh` だけに書き、利用側のリポジトリには書きません。

| 検査            | 内容                                      | lefthook の設定              | CI の action            |
| --------------- | ----------------------------------------- | ---------------------------- | ----------------------- |
| `workflow-lint` | ワークフローの構文と意味                  | `lefthook/workflow-lint.yml` | `actions/workflow-lint` |
| `data-lint`     | JSON / YAML の構文と lint（整形は見ない） | `lefthook/data-lint.yml`     | `actions/data-lint`     |

TS / Node.js のプロジェクトは JSON / YAML を自分の Biome で検査するため、`data-lint` は使いません。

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

## 利用側が依存するもの

違反があれば終了コード 1、なければ 0 です。ツールを差し替えても、この契約は変えません。各スクリプトは実行のたびに、正しい入力を通し、壊れた入力を拒否することを確認します。
