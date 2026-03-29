# Release Process

## 1. 目的
リリースを再現可能にし、タグ・変更履歴・採用判定の整合を担保する。

---

## 2. 対象ブランチ
- 作業ブランチ: `feature/<name>` または `vX.Y.Z`
- 保護対象ブランチ: `main`（直接 push 禁止を推奨）

原則:
- 実装は作業ブランチで完結させ、レビュー後に `main` へ反映する。
- リリースタグは品質ゲート通過後に作成する。

---

## 3. リリース前チェック

### 3.1 必須チェック
- [ ] ドキュメントと実装が一致している（`docs/` 更新済み）
- [ ] 品質ゲート（監査カウンタ等）が全て 0
- [ ] 作業ツリーが clean（`git status` で差分なし）
- [ ] 生成物（`result/`, `*.csv`, `*.xlsx`）が追跡されていない
- [ ] リモート同期済み（`git push` 済み）

### 3.2 動作確認
- [ ] スモークテストが全てパス（`tests/smoke/` 参照）
- [ ] Production mode での実行が成功

---

## 4. リリース手順

**Step 1: 変更履歴更新**
- `docs/dev_history.md` に本リリースの実装差分を追記

**Step 2: バージョン確定**
- リリース名を `vMAJOR.MINOR.PATCH` 形式で決定

**Step 3: タグ作成**
```bash
git tag -a vX.Y.Z -m "Release vX.Y.Z: <スコープ> / Breaking changes: なし"
```
- メッセージに含める: 対象範囲、破壊的変更有無、移行要否

**Step 4: タグ公開**
```bash
git push origin vX.Y.Z
```

---

## 5. 変更履歴テンプレート

```
Release: vX.Y.Z
Date: YYYY-MM-DD
Scope:
  - 例: コア機能実装、品質整備
Breaking Changes:
  - なし / あり（内容）
Migration:
  - 不要 / 必要（手順）
Validation:
  - 監査カウンタ: 全て 0
  - prod 採用判定: 可
```

---

## 6. ロールバック方針
- 問題発生時は直近安定タグへ戻す（`git checkout vX.Y.Z`）
- ロールバック時は run_id と問題事象を記録し、`docs/dev_history.md` に追記する
