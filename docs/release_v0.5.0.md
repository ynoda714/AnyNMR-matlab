# Release v0.5.0 — L3 Complete + Scientific Accuracy Assurance

**Date**: 2026-03-27  
**Scope**: M4.7 (Phase A–E-3b) + M5 + M5.5 (24 commits since v0.4.0)  
**Tag**: `v0.5.0`  
**Breaking Changes**: なし

---

## Overview

v0.4.0 (L1/L2 完成) から、**L3 (研究層) の多変量解析・緩和フィッティングを実装し、科学的正確性の体系的保証を完了**した。
M4.7 で ppm 軸精度 → 品質メトリクス → 2D 処理 → qNMR 不確かさ → 高度処理精度の 5 Phase を段階的に検証し、
M5 で PCA・PLS-DA・緩和解析を実装。テスト総数は v0.4.0 の 379 → **805 メソッドに倍増**した。

L1 (基盤) → L2 (実務) → L3 (研究) の **3 層アーキテクチャが全て稼働状態**に到達。

---

## Highlights

### M4.7: Scientific Accuracy Assurance (Phase A–E-3b)

#### Phase A: ppm 軸精度検証
- Rutin 絶対 ppm アンカーテスト (0.05 ppm 以内)
- 全ベンダー `ref_ppm` 妥当性検証
- 2D 軸チェック強化

#### Phase B: スペクトル品質メトリクス (ADR-013)
- `proc.phase_quality`: `negative_fraction`, `negative_integral_ratio`, `largest_negative_peak`
- `proc.baseline_quality`: `residual_mean`, `residual_std`, `offset_ratio`
- `proc.snr_noise_region`: ノイズ領域メタデータ
- `firstPointCorr` デフォルト変更

#### Phase C-1: 2D 処理精度
- States / TPPI / Echo-AntiEcho 各方式の検証
- BUG-03: Echo-AntiEcho shuffle 公式修正

#### Phase D: qNMR 精度体系
- **D-2**: Simpson 則積分 + 領域内ベースライン補正 + 感度分析
- **D-3 P0**: Bruker `d1` バグ修正 (`hdr.D(1)` → `hdr.D(2)`)
- **D-3 P2**: 繰り返し積分 RSD + 温度チェック (ADR-015)
- **D-1**: GUM 2008 準拠測定不確かさ伝播。秤量/積分/純度/MW の 7 不確かさ源を `quantify.m` に実装

#### Phase E: 高度処理精度
- **E-1**: ALS / SNIP 反復ベースライン補正 (ADR-021)。`correctBaseline` に `method='als'/'snip'` を追加
- **E-1a/b/c**: ppm 列ベクトル統一、`TestHelpers` 新設、ALS 早期終了最適化
- **E-2**: Lorentzian / 疑似 Voigt ピークフィッティング (ADR-022)。`fitPeaks` 新設。T2* 推定・重なりピーク同時フィット・局所ベースライン同時推定
- **E-3**: matched filter 窓関数最適化。乗算ペナルティ式 (`snr_lw`)。N=12 校正。既定値: `lwPenaltyWeight=0.5`, `lwRefHz=2.5 Hz`
- **E-3a**: `estimateT2starFid` 新設 — FID 直接フィットによる T2* 推定精度改善
- **E-3b**: 低 SNR ペナルティ有効性の Unit テスト化

### M5: Advanced Analytics (L3)

- `nmr.ml.toTable`: `nmrData` 配列 → MATLAB `table` 変換
- `nmr.ml.buildFeatureMatrix`: 等間隔ビニング + PQN 正規化 (Dieterle 2006)
- `nmr.ml.runPCA`: 主成分分析 (寄与率・スクリープロット)
- `nmr.ml.runPLSDA`: PLS-DA 判別分析 (交差検証・VIP スコア)
- `nmr.ml.attachMl`: ML 結果を `nmrData.ml` サブ構造体に格納
- `nmr.relax.fitRelaxation`: T1/T2 緩和フィッティング (IR/SR/SE/CPMG)
- `nmr.relax.plotRelaxation`: フィッティングカーブ可視化
- `nmr.relax.attachRelax`: 緩和結果を `nmrData.relax` サブ構造体に格納
- ADR-016～020: L3 サブ構造体設計決定

### M5.5: テスト品質見直し

- `AbsTol ≥ 0.05` の全箇所に物理的根拠コメント追記
- 1D ピーク位置許容差を 0.1 → 0.05 ppm に強化
- `isfield` テスト → 値テストへの昇格推進 (isfield 比率 28.0%)
- ノーカバレージ Smoke テスト補填

### バグ修正
- Bruker 2D `O1`/`O2` キャリアオフセット補正 (CAL-02)
- `i_checkHsqcRegions` ロバスト化

---

## New Functions (since v0.4.0)

| パッケージ | 関数 | 概要 |
|---|---|---|
| `nmr.processing` | `fitPeaks` | Lorentzian / 疑似 Voigt ピークフィッティング |
| `nmr.processing` | `estimateT2starFid` | FID 直接フィットで T2* 推定 |
| `nmr.processing` | `optimizeMatchedLbScale` | matched filter LB 自動最適化 |
| `nmr.ml` | `toTable` | `nmrData` → MATLAB `table` |
| `nmr.ml` | `buildFeatureMatrix` | 等間隔ビニング特徴量行列 + PQN |
| `nmr.ml` | `runPCA` | 主成分分析 |
| `nmr.ml` | `runPLSDA` | PLS-DA 判別分析 |
| `nmr.ml` | `attachMl` | ML 結果を nmrData に格納 |
| `nmr.relax` | `fitRelaxation` | T1/T2 緩和フィッティング |
| `nmr.relax` | `plotRelaxation` | 緩和カーブ可視化 |
| `nmr.relax` | `attachRelax` | 緩和結果を nmrData に格納 |

---

## Architecture Decisions (since v0.4.0)

| ADR | 内容 |
|---|---|
| ADR-013 | スペクトル品質メトリクス (`phase_quality`, `baseline_quality`, `snr_noise_region`) |
| ADR-014 | パーサーによる `d1` / `pw` / `flip_angle` 抽出規約 |
| ADR-015 | 繰り返し積分 RSD + 温度チェック (qNMR バリデーション強化) |
| ADR-016 | `nmrData.ml` サブ構造体設計 |
| ADR-017 | `nmrData.relax` サブ構造体設計 |
| ADR-018 | PCA / PLS-DA 実装仕様 |
| ADR-019 | `buildFeatureMatrix` ビニング + 正規化仕様 |
| ADR-020 | `attachMl` / `attachRelax` ヘルパー設計 |
| ADR-021 | ALS / SNIP 反復ベースライン補正 |
| ADR-022 | Lorentzian / 疑似 Voigt ピークフィッティング |

---

## Breaking Changes (v0.4.0 → v0.5.0)

なし。既存 API は完全後方互換で維持。

> `correctBaseline` に `method` オプション (新規) を追加したが、従来の `'degree'` 指定は引き続き動作する。
> `firstPointCorr` のデフォルト変更は ADR-013 に基づく内部処理改善であり、API の呼び出し方は変更なし。

---

## Test Summary

| カテゴリ | v0.4.0 | v0.5.0 | 差分 |
|---|---|---|---|
| Unit テストファイル | 18 | 28 | +10 |
| Unit テストメソッド | 379 PASS | **805 PASS** | **+426** |
| レジストリエントリ | 551 | 551 | — |
| Silent failure | 0 | 0 | — |
| 再現検証 (M4.5) | 10/10 PASS | 10/10 PASS (再検証 2026-03-26) | — |
| Smoke テスト | 10 ファイル | 13 ファイル | +3 |
| ADR | 12 | **22** | +10 |

---

## Next: v0.6.0 — User Experience & Public Release

- **M3.9** (✅ 完了): First-User Experience — `interactivePhase` uifigure 移行、Quick Settings、診断ガイダンス
- **M3.10**: Visualization & UX Enhancement — 3 層 UX 戦略 (quick_look / main_nmr / API)、メタデータ表示、ピーク注釈改善
- **M3.11**: Public Release Preparation — MIT ライセンス、帰属表示、公開同期スクリプト、README 公開セクション
- **M3.12**: Open Format Hub — JCAMP-DX / nmrML 読込対応。`nmrData` をフォーマットハブとして確立
- **M4.7 E-4**: 2D F1 軸自動位相補正 (`autoPhaseF1`)

---

## File Statistics

```
24 commits
59 files changed, +11,713 / -938 lines
28 unit test files / 805 methods
22 ADRs
11 new functions
```
