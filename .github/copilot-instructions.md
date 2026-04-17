# AnyNMR — GitHub Copilot Instructions

## Project
NMR-MATLAB-Universal-Analyzer: 共通機器室向けオールインワン NMR ツール。
JEOL (.jdf) / Bruker (fid+acqus) / Varian (.fid) → 共通構造体 `nmrData` → FFT・位相補正・可視化。
L1(基盤)→L2(実務: 2D/qNMR)→L3(研究: ML/緩和解析)。最終目標: App Designer GUI。

**Tech**: MATLAB R2025b+, Signal Processing Toolbox, Curve Fitting Toolbox。Python 3.11 は repo-local `venv/` のみ・特定処理に限定。

## Architecture
```
main_nmr.m  (単一入口)
  → src/+nmr/+io/            : ベンダー別パーサー
  → src/+nmr/+processing/    : FFT・窓関数・位相・ベースライン補正
  → src/+nmr/+visualization/ : プロット関数
  → src/+nmr/+pipeline/      : オーケストレーション・成果物構築
  → src/+nmr/+util/           : nmr.util.log
  → src/config/               : 設定ロード (env > json > default)
  → src/util/                 : 共通ユーティリティ
```
`addpath('src')` で `nmr.*` パッケージが利用可能。

## nmrData 構造体（主要フィールド）
- `raw.fid` (complex NxM), `raw.dim`, `raw.time`, `raw.grad` (DOSY)
- `spec.data` (複素数保持), `spec.ppm`, `spec.hz`, `spec.ppm_f1`, `spec.hz_f1` (2D)
- `params.bf`, `params.sw_hz`, `params.npts`, `params.nucleus`, `params.ref_ppm`, `params.grpdly`
- F1(2Dのみ): `params.bf_f1`, `sw_hz_f1`, `npts_f1`, `nucleus_f1`, `fnmode_f1`, `ni_f1`, `ref_ppm_f1`
- `proc.isFT`, `proc.isPhased`, `proc.ph0`, `proc.ph1`, `proc.history`
- `peaks.*`, `quant.*`, `ml.*`, `relax.*`, `dosy.*`
- `info.vendor` (`'JEOL'`/`'Bruker'`/`'Varian'`), `info.source_path`, `info.sample_id`, `info.orig_header`

→ 完全仕様: `docs/nmr_data_spec.md`

## 核心規約
- **src/ 配置**: 実行ロジックは `src/` 配下のみ。ルート直下にロジックファイル禁止
- **パーサー契約**: `load<Vendor>` 出力の `raw.fid` は「FFT直投入可能なクリーンFID」
- **複素数保持**: `spec.data` は常に複素数。`real()` は描画/エクスポート時のみ
- **非破壊軸管理**: `ref_ppm` 変更は軸ベクトル再計算のみ。データ配列をシフトしない
- **成果物ディレクトリ**: `nmr.pipeline.makeRunDir()` 経由のみ。`mkdir` 直書き禁止
- **ログ**: `nmr.util.log.*()` を使用。`fprintf` 直書き禁止
- **エラー**: 不正データ = `error()` で即停止。パーサー出力は `nmr.io.validateNmrData(nmrData)` で検証
- **エラーID**: `nmr:<package>:<function>:<reason>` 形式 (例: `nmr:io:loadVarian:noFid`)
- **設定優先順位**: 環境変数 > `config/settings.json` > デフォルト値
- **Python**: repo-local `venv/` のみ。グローバル環境依存禁止
- **ADR**: `nmrData` フィールド追加・命名変更前に `docs/adr.md` を確認。ADRと異なる実装が必要な場合は先にADRを改訂してから実装（事後改訂禁止）

## ファイル命名
- MATLAB関数: `camelCase` (例: `loadVarian.m`, `doFFT.m`, `applyWindow.m`)
- ベンダーパーサー: `load<Vendor>.m`、処理関数: 動詞+名詞 (例: `correctPhase.m`)
- パッケージ配置: `src/+nmr/+io/loadVarian.m` → `nmr.io.loadVarian()`
- Unit Test: `tests/unit/Test<Feature>.m`、Smoke Test: `tests/smoke/test_<機能>_smoke.m`

## Do NOT
- `result/` 配下をGit追跡しない
- NMR生データ (`.fid`, `.jdf`, `ser` 等) をリポジトリに含めない
- Python をコア処理に使わない
- フロント入口 (`main_nmr.m`) を複数作らない（`scripts/` はオーケストレーションのみ）
- パーサー出力を `nmrData` 以外にしない
- 監査カウンタ ≠ 0 のまま採用判定しない
- ルート直下にロジックファイルを置かない
- 日本語mdを公開リポに直接同期しない（必ず `docs/en/` 英訳版を経由）

## Key Documents
| ファイル | 内容 |
|---|---|
| `docs/function_reference.md` | 全関数シグネチャ・オプション（**開発時の第一参照先**）|
| `docs/algorithm_guide.md` | アルゴリズム根拠・テスト検証戦略 |
| `docs/nmr_data_spec.md` | nmrData 構造体完全仕様 |
| `docs/adr.md` | 設計決定記録 (ADR) |
| `docs/quickstart.md` | 実行手順・FAQ |
| `PLAN.md` | 未完了タスク |
| `CHANGELOG.md` | リリース履歴 |
| `docs/dev_history.md` | 未リリース作業中バージョンの実装ログ |
