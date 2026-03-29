# 実験記録テンプレート

> **ステータス**: 参考テンプレート。現在 (M0–M4) は未使用。
> L3 研究フェーズ (緩和解析・ML パイプライン) での採用を想定。
> タスク管理は `PLAN.md`、タスクテンプレートは `docs/templates/task_template.md` を使用。

## 仕様メモ（機能単位）

### 1) 機能名
### 2) 目的
### 3) I/O定義
- Input schema:
- Output schema:

### 4) 例外/エラー方針
- 失敗条件:
- リトライ可否:
- ログ項目:

### 5) 設定値
- 環境変数:
- settings.yaml:
- default:

### 6) テスト観点
- 正常系:
- 異常系:
- 境界値:

---

## 実行モード
- eval_mode: `prod` / `ref`
- text_only_mode: true / false

## 必須成果物
- output_csv:
- output_summary_csv:
- output_violation_csv（違反時のみ）:

## 品質カウンタ（全て 0 が目標）
- invalid_row_count:
- error_count:
