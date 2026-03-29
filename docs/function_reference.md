# Function Reference — src/+nmr/

> **43 関数** (v0.6.0 時点)。`addpath('src')` で `nmr.*` として利用可能。
> 設計決定の詳細 → [adr.md](adr.md)、構造体仕様 → [nmr_data_spec.md](nmr_data_spec.md)

---

## nmr.io — データ読込 (4 関数)

パーサーはベンダー固有前処理を内部完結し、クリーンな `nmrData` を出力する。

| 関数 | シグネチャ | 概要 |
|---|---|---|
| `loadBruker` | `nmrData = nmr.io.loadBruker(dataPath)` | Bruker 実験フォルダ読込。`acqus`+`fid`/`ser`。GRPDLY 時間域補正込み (ADR-002) |
| `loadVarian` | `nmrData = nmr.io.loadVarian(dataPath)` | Varian/Agilent `.fid` フォルダ読込。`procpar`+`fid`。status ビット型判定 |
| `loadJeol` | `nmrData = nmr.io.loadJeol(dataPath)` | JEOL `.jdf` ファイル読込。1024B 固定ヘッダ。BE/LE 両対応 |
| `validateNmrData` | `nmr.io.validateNmrData(nmrData)` | `nmrData` 構造体の必須フィールド検証。全パーサー出力後に呼ばれる |

### パーサー共通出力

全パーサーは同一の `nmrData` 構造体を返す。主要フィールド:
- `raw.fid` (complex double), `raw.dim`, `raw.time`
- `params.bf`, `params.sw_hz`, `params.npts`, `params.nucleus`, `params.ref_ppm`
- `spec.*` (FFT 後に設定), `proc.*`, `info.vendor`, `info.source_path`, `info.orig_header`

---

## nmr.processing — スペクトル処理 (18 関数)

処理関数は全て `nmrData` in → `nmrData` out。`proc.history` に操作を自動記録。

### 前処理 (FFT 前)

| 関数 | シグネチャ | 主要オプション | 概要 |
|---|---|---|---|
| `applyWindow` | `nmrData = nmr.processing.applyWindow(nmrData, type, ...)` | `'lb'` (Hz), `'gb'` — type: `'em'`/`'gm'`/`'sine'` | FID 窓関数適用 |
| `zeroFill` | `nmrData = nmr.processing.zeroFill(nmrData, ...)` | `'factor'` (2), `'npts'` (明示) | ゼロ充填。次の 2 冪に丸め |

### FFT

| 関数 | シグネチャ | 主要オプション | 概要 |
|---|---|---|---|
| `doFFT` | `nmrData = nmr.processing.doFFT(nmrData, ...)` | `'direction'` (`'forward'`/`'inverse'`), `'firstPointCorr'` (true) | 1D FFT/iFFT。`flip(fftshift(fft(...)))` (ADR-006) |
| `doFFT2D` | `nmrData = nmr.processing.doFFT2D(nmrData, ...)` | `'firstPointCorr'` (true) | 2D FFT。FnMODE 自動判定 (States/TPPI/Echo-AntiEcho) |

### 位相補正

| 関数 | シグネチャ | 主要オプション | 概要 |
|---|---|---|---|
| `autoPhase` | `nmrData = nmr.processing.autoPhase(nmrData, ...)` | `'nStart'` (1), `'method'` | エントロピー最小化自動位相補正 (Chen 2002)。`proc.phase_quality` 自動付与 |
| `correctPhase` | `nmrData = nmr.processing.correctPhase(nmrData, ph0, ph1, ...)` | `'pivot'` (0.5) | 手動位相補正。pivot=0.5 (ADR-012) |
| `interactivePhase` | `nmrDataOut = nmr.processing.interactivePhase(nmrData, ...)` | `'Parent'` | uifigure スライダー UI (R2025a+, FUE-5 で移行済み) |

### ベースライン・参照

| 関数 | シグネチャ | 主要オプション | 概要 |
|---|---|---|---|
| `correctBaseline` | `nmrData = nmr.processing.correctBaseline(nmrData, ...)` | `'method'` (`'poly'`/`'als'`/`'snip'`), `'degree'`, `'lambda'`, `'p_asym'`, `'niter'` | ベースライン補正。ADR-021 |
| `setReference` | `nmrData = nmr.processing.setReference(nmrData, refPpm, ...)` | `'peakPpm'`, `'mode'` (`'absolute'`/`'relative'`) | 非破壊 ppm 参照設定 (ADR-001) |
| `calibrateReference` | `nmrData = nmr.processing.calibrateReference(nmrData, ...)` | `'solvent'`, `'targetPpm'` | 溶媒残留ピークで自動校正 |

### ピーク検出・フィッティング

| 関数 | シグネチャ | 主要オプション | 概要 |
|---|---|---|---|
| `pickPeaks` | `nmrData = nmr.processing.pickPeaks(nmrData, ...)` | `'MinPeakHeight'`, `'MinPeakProminence'`, `'NPeaks'` | `findpeaks` ラッパー。`peaks.*` に格納 |
| `fitPeaks` | `nmrData = nmr.processing.fitPeaks(nmrData, ...)` | `'model'` (`'lorentzian'`/`'voigt'`), `'fitMode'` (`'auto'`/`'individual'`), `'baselineModel'` (`'none'`/`'constant'`/`'linear'`), `'fitRange'` | Lorentzian/疑似Voigt フィッティング。T2* 計算・重なり同時フィット (ADR-022) |

### SNR・T2* 推定

| 関数 | シグネチャ | 主要オプション | 概要 |
|---|---|---|---|
| `estimateSNR` | `nmrData = nmr.processing.estimateSNR(nmrData, ...)` | `'noiseRegion'` (ppm range) | ASTM E386-90 準拠 SNR。`proc.snr` + `proc.snr_noise_region` 設定 |
| `estimateT2starFid` | `t2star = nmr.processing.estimateT2starFid(nmrData, ...)` | `'peakPpm'`, `'noiseFrac'` (0.1) | FID 時間域 log-linear 回帰で T2* 推定。Toolbox 不要 |
| `optimizeMatchedLbScale` | `result = nmr.processing.optimizeMatchedLbScale(nmrData, ...)` | `'lwPenaltyWeight'` (0.5), `'lwRefHz'` (2.5), `'lbCandidates'` | matched filter LB 自動最適化。乗算ペナルティ式 |

### qNMR

| 関数 | シグネチャ | 主要オプション | 概要 |
|---|---|---|---|
| `integrate` | `nmrData = nmr.processing.integrate(nmrData, regions, ...)` | `'method'` (`'simpson'`/`'trapz'`), `'baselineCorr'` | ppm 領域積分。Simpson 則。`quant.regions` に格納 |
| `quantify` | `nmrData = nmr.processing.quantify(nmrData, reference, targets, ...)` | `'uncertainty'` struct | 内部標準法 qNMR。GUM 2008 準拠不確かさ伝播。`quant.results` + `quant.reference` 設定 |
| `validateQuant` | `nmrData = nmr.processing.validateQuant(nmrData, ...)` | `'d1'`, `'t1max'`, `'Integrals'` (n×M), `'temp'` (K) | qNMR 条件検証 (信号機ロジック)。ADR-014/015 |

---

## nmr.visualization — 可視化 (6 関数)

全関数が `'Parent'` (UIAxes 互換, ADR-008) と `'Visible'` (ADR-010) を受け付ける。

| 関数 | シグネチャ | 主要オプション | 概要 |
|---|---|---|---|
| `plotSpectrum1D` | `ax = nmr.visualization.plotSpectrum1D(nmrData, ...)` | `'XLim'`, `'Title'`, `'ShowPeaks'` (true), `'Parent'`, `'Visible'` | 1D スペクトル描画。XDir=reverse |
| `plotFid` | `ax = nmr.visualization.plotFid(nmrData, ...)` | `'Mode'` (`'real'`/`'imag'`/`'abs'`/`'both'`), `'Parent'` | FID タイムドメイン描画 |
| `overlaySpectra` | `ax = nmr.visualization.overlaySpectra(nmrDataArray, ...)` | `'Labels'`, `'Colors'`, `'Normalize'`, `'XLim'` | 複数スペクトル重ね描き |
| `plotContour2D` | `[fig, ax] = nmr.visualization.plotContour2D(nmrData, ...)` | `'NLevels'`, `'ColorMap'`, `'Projections'` (true) | 2D 等高線プロット + 射影 |
| `plotQNMR` | `fig = nmr.visualization.plotQNMR(nmrData, ...)` | | qNMR 積分検証図 |
| `exportFigure` | `outPath = nmr.visualization.exportFigure(figOrAx, outPath, ...)` | `'Format'` (`'png'`/`'pdf'`/`'csv'`), `'DPI'` (300) | PNG/PDF/CSV エクスポート |

---

## nmr.ml — 多変量解析 (5 関数)

`toTable`/`buildFeatureMatrix` は nmrData 不変の純粋変換関数 (ADR-016/017)。

| 関数 | シグネチャ | 主要オプション | 概要 |
|---|---|---|---|
| `toTable` | `T = nmr.ml.toTable(nmrDataArray, ...)` | `'PpmRange'`, `'NPts'` (1024), `'UseReal'` (true), `'Normalize'`, `'IncludeMeta'` | nmrData 配列 → 補間 MATLAB table。列 `f0001`〜`fN` (ADR-016) |
| `buildFeatureMatrix` | `T = nmr.ml.buildFeatureMatrix(nmrDataArray, ...)` | `'BinWidth'` (0.005), `'BinMethod'` (`'sum'`), `'Normalize'` (`'pqn'`), `'ExcludeRegions'` | ビニング特徴量行列 + PQN 正規化。列 `b0001`〜`bN` (ADR-017) |
| `runPCA` | `result = nmr.ml.runPCA(T, ...)` | `'NumComponents'` (3) | 主成分分析。`result.scores`/`loadings`/`explained` (ADR-018) |
| `runPLSDA` | `result = nmr.ml.runPLSDA(T, labels, ...)` | `'NumComponents'` (5), `'CVFolds'` | PLS-DA 判別分析。VIP スコア・交差検証 (ADR-018) |
| `attachMl` | `nmrData = nmr.ml.attachMl(nmrData, mlData)` | | ML 結果を `nmrData.ml` に格納 (ADR-020) |

---

## nmr.relax — 緩和解析 (3 関数)

| 関数 | シグネチャ | 主要オプション | 概要 |
|---|---|---|---|
| `fitRelaxation` | `result = nmr.relax.fitRelaxation(delays, intensities, experiment, ...)` | experiment: `'T1_IR'`/`'T1_SR'`/`'T2_SE'`/`'T2_CPMG'` | T1/T2 緩和フィッティング。Curve Fitting Toolbox 使用 (ADR-019) |
| `plotRelaxation` | `fig = nmr.relax.plotRelaxation(result, ...)` | `'Parent'`, `'Visible'` | フィッティングカーブ可視化 |
| `attachRelax` | `nmrData = nmr.relax.attachRelax(nmrData, relaxResult)` | | 緩和結果を `nmrData.relax` に格納 (ADR-020) |

---

## nmr.util — ユーティリティ (5 関数/クラス)

| 関数 | シグネチャ | 概要 |
|---|---|---|
| `calcAxes` | `nmrData = nmr.util.calcAxes(nmrData)` | ppm/Hz 軸を `bf`/`sw_hz`/`npts`/`ref_ppm` から冪等再計算 (ADR-001)。2D `_f1` 軸も対応 |
| `detectVendor` | `vendor = nmr.util.detectVendor(dataPath)` | ファイル/フォルダ構造から Varian/Bruker/JEOL を自動判定 |
| `nucleusTable` | `classdef nmr.util.nucleusTable` | 核種定数 (10 核種)。`gamma_rel`/`ppm_range`/`inferBf`/`isPpmInRange` |
| `log` | `classdef nmr.util.log` | ログユーティリティ。`.info`/`.warn`/`.err`/`.debug`/`.print`/`.progress` (static) |
| `printMeta` | `nmr.util.printMeta(nmrData)` | nmrData メタデータ一覧をコンソール表示 (VIS-7)。ベンダー・核種・BF・SW・Npts・溶媒・処理状態・SNR。2D 時は F1 パラメータも表示 |

---

## nmr.pipeline — オーケストレーション (2 関数)

| 関数 | シグネチャ | 主要オプション | 概要 |
|---|---|---|---|
| `makeRunDir` | `runDir = nmr.pipeline.makeRunDir(...)` | `'Prefix'`, `'BaseDir'` | タイムスタンプ付き実行ディレクトリ作成 (`result/runs/<ts>/`) |
| `runReproduction` | `report = nmr.pipeline.runReproduction(...)` | | M4.5 再現検証 (10 ケース Varian/Bruker/JEOL × 1H/13C/2D) |

---

## アーキテクチャノート

- **パッケージ呼び出し**: `addpath('src')` 後に `nmr.io.loadVarian(path)` の形式
- **nmrData 不変関数**: `toTable`, `buildFeatureMatrix`, `runPCA`, `runPLSDA`, `fitRelaxation` は nmrData を変更しない
- **attach パターン**: `attachMl`/`attachRelax` で明示的にサブ構造体を格納
- **Name-Value**: 全関数が MATLAB `inputParser` で Name-Value オプションを受け付け
- **複素数保持**: `spec.data` は常に complex。`real()` は描画/エクスポート時のみ
