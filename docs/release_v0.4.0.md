# Release v0.4.0 — L1/L2 Complete: Processing, Visualization, 2D NMR & qNMR

**Date**: 2026-03-25  
**Scope**: M1–M4.6 (45 commits since v0.3.0)  
**Tag**: `v0.4.0`  
**Breaking Changes**: あり（下記参照）

---

## Overview

v0.3.0 (Varian パーサー単体) から、**マルチベンダー NMR パイプラインの L1 (基盤) / L2 (実務) 層を完成**させた。
JEOL / Bruker / Varian の 1D・2D データを読み込み、FFT → 位相補正 → ベースライン → ピーク検出 → 可視化 → qNMR 定量までを一気通貫で処理できる。

**10 データセット × 3 ベンダー × 1D/2D の再現検証に全 PASS** (M4.5)。
Unit 379 メソッド PASS、551 レジストリエントリで silent failure 0。

---

## Highlights

### マルチベンダーパーサー完成 (M1)
- **Bruker**: `fid` + `acqus` (TopSpin 1.x–4.x, XWIN-NMR)
- **JEOL**: `.jdf` (Delta 5.x, ECZ-400/600)
- **Varian/Agilent**: `.fid` フォルダ (VnmrJ, DD2)
- 共通構造体 `nmrData` への正規化、`detectVendor` による自動判定

### 処理エンジン (M2)
- `doFFT` / `doFFT2D`: NMR 慣習に準拠した FFT (flip + fftshift)
- `applyWindow`: 指数・ガウス・正弦ベル窓関数
- `zeroFill`: 2のべき乗ゼロ充填
- `autoPhase`: エントロピー最小化 + multi-start 位相補正 (ADR-012: pivot=0.5)
- `correctBaseline`: 多項式ベースライン補正
- `pickPeaks`: Signal Processing Toolbox ベースのピーク検出
- `setReference`: 非破壊 ppm 軸校正
- `estimateSNR`: 核種別閾値付き S/N 推定

### 可視化 (M3)
- `plotSpectrum1D` / `plotFid` / `overlaySpectra`: App Designer 互換 (`'Parent'` Name-Value)
- `plotContour2D`: 2D 等高線プロット (ロバストノイズ推定)
- `exportFigure`: 出版品質 PNG/SVG/EPS エクスポート
- headless 動作対応 (`'Visible', 'off'`)

### バッチ検証 & 堅牢化 (M3.5–M3.8)
- **551 レジストリエントリ**: pass 354 / skip 175 / fail 20 / warn 2、silent failure 0
- 回帰テストスイート (16 golden-value ケース)
- 静的解析 11 件全修正 (M3.7 Parser Hardening)
- ADR-005 準拠 `_f1` サフィックス命名統一 (M3.8)

### 2D NMR & qNMR (M4)
- 3 ベンダー 2D パース (States / TPPI / Echo-AntiEcho / QF)
- `doFFT2D`: hypercomplex 結合 + F1/F2 軸生成
- `plotContour2D`: 等高線表示
- qNMR パイプライン: `integrate` → `quantify` → `validateQuant` (ICH Q2 準拠閾値)
- `interactivePhase`: キーボード操作による位相調整 UI

### 再現検証 10/10 PASS (M4.5)

| | Bruker | Varian | JEOL |
|---|---|---|---|
| **1H 1D** | XU001 ✅ | ML100_001 ✅ | J001 ✅ |
| **13C 1D** | B002 ✅ | WB1D001 ✅ | J002 ✅ |
| **1H-1H 2D** | XU2D_002 ✅ | — | J003 ✅ |
| **1H-13C 2D** | XU2D_004 ✅ | — | J005 ✅ |

### パーサーバグ修正 & JEOL キャリブレーション (M4.6)
- BUG-01: Varian int32 ステータスビット修正
- BUG-02: JEOL 2D float64 自動判定
- GRPDLY-01: JEOL correctGrpdly dead code 有効化
- CAL-01: `calibrateReference` — 溶媒テーブルベースの ppm 自動校正
- Varian `reffrq` キャリアオフセット補正 (CAL-02)

---

## Breaking Changes (v0.3.0 → v0.4.0)

| 変更 | 影響 | 移行方法 |
|---|---|---|
| `params2.*` → `params.*_f1` (M3.8) | 2D パラメータのフィールド名変更 | `params2.bf` → `params.bf_f1` 等に置換 |
| `spec.ppm2` / `spec.hz2` → `spec.ppm_f1` / `spec.hz_f1` | 2D 軸フィールド名変更 | 同上 |
| `autoPhase` pivot 0 → 0.5 (ADR-012) | ph1 値の数値的意味が変更 | ph1 の再解釈が必要。スペクトル外見は同一 |

> v0.3.0 時点では 2D パラメータは未実装だったため、実際の互換性影響は軽微。

---

## Test Summary

| カテゴリ | 値 |
|---|---|
| Unit テストファイル | 18 |
| Unit テストメソッド | 379 PASS / 0 FAIL |
| レジストリエントリ | 551 (pass 354 / skip 175 / fail 20 / warn 2) |
| Silent failure | 0 |
| 再現検証 (M4.5) | 10/10 PASS |
| Smoke テスト | 全 PASS (1D × 3 vendor + 2D × 2 vendor) |
| 回帰テスト | 16 golden-value ケース PASS |

---

## Architecture Decisions (since v0.3.0)

| ADR | 内容 |
|---|---|
| ADR-001 | 物理軸計算の共通化と非破壊管理 |
| ADR-002 (+補足) | Bruker デジタルフィルタのパーサー内完結 |
| ADR-003 | 処理履歴の構造体配列管理 |
| ADR-005 (+rev.1) | 2D `_f1` サフィックス規約 |
| ADR-006 | FFT スペクトル軸方向の NMR 慣習準拠 |
| ADR-007 | 可視化の 2 層テスト (自動 + 目視) |
| ADR-008 | `'Parent'` Name-Value で App Designer 互換 |
| ADR-009 | Desktop 先行、MATLAB Online は M7 |
| ADR-010 | `'Visible'` Name-Value で headless 制御 |
| ADR-011 (rev.2) | L1/L2/L3 段階的拡張戦略 |
| ADR-012 | autoPhase ph1 pivot=0.5 規約 |

---

## Next: v0.5.0 — Scientific Accuracy Assurance (M4.7)

M4.7 で科学的正しさの体系的検証を実施する。5 Phase 構成:

- **Phase A (Must)**: ppm 軸絶対精度検証 — Rutin 絶対アンカー、全ベンダー ref_ppm 検証
- **Phase B (Should)**: スペクトル品質メトリクス — 位相・ベースライン・SNR の定量指標
- **Phase C (Should)**: 2D 処理精度 — States/EA 検証、Echo-AntiEcho 公式修正
- **Phase D (Could)**: qNMR 不確かさ伝播 — GUM/EURACHEM 準拠
- **Phase E (Defer)**: 高度処理精度 — M5 (L3) スコープ

---

## File Statistics

```
45 commits
3 files changed (final commit)
18 unit test files / 379 methods
14 processing functions
3 vendor parsers
12 ADRs
```
