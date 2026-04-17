---
applyTo: "**/*.md"
---

## ドキュメント役割定義

| ファイル | 役割 |
|---|---|
| `README.md` | 利用者向け実装済み機能の入口 |
| `PLAN.md` | **未完了タスクのみ**。完了済み詳細は dev_history へ |
| `CHANGELOG.md` | リリースサマリー |
| `docs/dev_history.md` | **未リリース（作業中）バージョンのみ**。タグ打ち時に archive へ移動 |
| `docs/dev_history_archive.md` | アーカイブ済み開発ログ（リリース済み全バージョン）|
| `docs/algorithm_guide.md` | アルゴリズム根拠・テスト検証戦略 |
| `docs/function_reference.md` | シグネチャ・オプション一覧（開発時の第一参照先）|

## 言語ポリシー（dev / public 二層構造）

| 層 | 言語 | 備考 |
|---|---|---|
| `.m` ソースコード | 英語 | 変数名・コメント・エラーメッセージ・ヘルプテキスト |
| `.md` ドキュメント (開発リポ) | 日本語 | 母語で最速開発。全 md が正本 (single source of truth) |
| `.md` ドキュメント (公開リポ) | 英語 | `docs/en/` の英訳版を sync 時に公開リポのルートに配置 |

**翻訳タイミング**: リリースタグ打ち時に英訳を一括更新。開発中は日本語のみで進める。

## 公開リポに同期しないドキュメント

`PLAN.md`, `CLAUDE.md`, `docs/adr.md`, `docs/nmr_data_spec.md`,
`docs/parser_investigation.md`, `docs/dev_history*.md`, `docs/data_inventory.md`,
`docs/batch_validation.md`, `docs/log_format.md`, `docs/release_*.md`

## アルゴリズム文書化（algorithm_guide.md 更新ルール）

- 新関数追加 → `docs/algorithm_guide.md` の該当セクションを同時更新する
- 記載内容: 数学的定義、引用文献、パラメータ選択の根拠、テスト検証戦略
- `function_reference.md` = シグネチャ・使い方 / `algorithm_guide.md` = なぜそう動くか
