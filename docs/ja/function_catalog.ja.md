# 関数カタログ — AnyNMR

> 🇬🇧 [English](../function_catalog.md)

> **60 関数** 7 パッケージ (v0.14.0)。  
> 詳細な API シグネチャ・オプション一覧 → [function_reference.md](../function_reference.md)  
> アルゴリズム根拠・テスト戦略 → [algorithm_guide.md](../algorithm_guide.md)
>
> 使用法: `addpath(genpath("src"))` 後、`nmr.<パッケージ>.<関数>(...)` の形式で呼び出す。

---

## 自動化レベル

| 記号 | 意味 |
|:---:|---|
| 🟢 Auto | デフォルト設定で動作。追加設定不要 |
| 🟡 Preset | 実験タイプに合わせた設定が必要 (`applyPreset` または名前付きオプション) |
| 🔵 Manual | 積分領域・参照化合物など、データ固有パラメータの指定が必要 |

---

## nmr.io — データ I/O (9 関数)

全パーサーは正規化された `nmrData` 構造体を出力する。ベンダー固有の前処理はパーサー内部で完結する。

| # | 関数 | シグネチャ | 説明 |
|---|---|---|---|
| 1 | `loadBruker` | `nmrData = nmr.io.loadBruker(dataPath)` | Bruker 実験フォルダ読込 (`fid`/`ser` + `acqus`)。GRPDLY デジタルフィルタ補正自動適用。DOSY: `difflist`/`vdlist` → `raw.grad` (T/m)。 |
| 2 | `loadVarian` | `nmrData = nmr.io.loadVarian(dataPath)` | Varian/Agilent `.fid` フォルダ読込 (`procpar` + `fid`)。status ビット型判定。2D: ¹⁵N F1 チャンネル自動判定。DOSY: `gzlvl1` 配列検出。 |
| 3 | `loadJeol` | `nmrData = nmr.io.loadJeol(filePath)` | JEOL `.jdf` バイナリ読込 (1024B ヘッダ、BE/LE、Delta 5.x)。旧 Delta arrayed FID 自動対応 (J-03)。DOSY: companion ファイルまたは `GRAD_AMP` ブロック。 |
| 4 | `loadJcampDx` | `nmrData = nmr.io.loadJcampDx(filePath)` | JCAMP-DX `.jdx`/`.dx` 読込。AFFN + ASDF (SQZ/DIF/DUP) エンコード。NTuples R+I ページ対応 (JDX-7)。 |
| 5 | `loadNmrMl` | `nmrData = nmr.io.loadNmrMl(filePath)` | nmrML 1.0 XML 読込。Base64+IEEE754 FID デコード (Complex128/64)。nmrCV 語彙マッピング。 |
| 6 | `validateNmrData` | `nmr.io.validateNmrData(nmrData)` | `nmrData` 構造体の必須フィールド・型・整合性を検証。全パーサー出力後に呼ばれる。 |
| 7 | `exportJson` | `nmr.io.exportJson(nmrData, filePath, ...)` | `nmrData` の params/info/proc/peaks/quant を JSON エクスポート。`'IncludeData'` true で `spec.data`/`raw.fid` も出力。 |
| 8 | `exportJcampdx` | `nmr.io.exportJcampdx(nmrData, filePath)` | JCAMP-DX 5.01 AFFN エクスポート (FID またはスペクトル)。`loadJcampDx` とラウンドトリップ可 (ADR-029)。 |
| 9 | `exportNmrMl` | `nmr.io.exportNmrMl(nmrData, filePath)` | nmrML 1.0 XML エクスポート。Complex128 base64。`loadNmrMl` とラウンドトリップ可 (ADR-029)。 |

---

## nmr.processing — スペクトル処理 (26 関数)

全処理関数は `nmrData` in → `nmrData` out。操作は `proc.history` に自動記録される。

### プリセット (パイプライン一括適用)

| # | 関数 | シグネチャ | 自動化 | 説明 |
|---|---|---|:---:|---|
| 10 | `applyPreset` | `nmrData = nmr.processing.applyPreset(nmrData, presetName, ...)` | 🟡 | 名前付き処理パイプラインを 1 行で適用。7 プリセット対応: `standard_1H`, `water_suppressed_1H`, `standard_13C`, `high_res_1H`, `standard_19F`, `2D_homonuclear`, `2D_heteronuclear`。 |

### 前処理 (FFT 前)

| # | 関数 | シグネチャ | 自動化 | 説明 |
|---|---|---|:---:|---|
| 11 | `applyWindow` | `nmrData = nmr.processing.applyWindow(nmrData, type, ...)` | 🟡 | FID 窓関数適用。タイプ: `'em'`, `'gm'`, `'sine'`。lb 値は核種依存 (¹H: 0.3、¹³C: 2.0 Hz)。 |
| 12 | `zeroFill` | `nmrData = nmr.processing.zeroFill(nmrData, ...)` | 🟢 | FID のゼロ充填。次の 2 冪に丸め。デフォルト factor=2。 |

### FFT

| # | 関数 | シグネチャ | 自動化 | 説明 |
|---|---|---|:---:|---|
| 13 | `doFFT` | `nmrData = nmr.processing.doFFT(nmrData, ...)` | 🟢 | 1D FFT/iFFT。ファーストポイント補正付き。 |
| 14 | `doFFT2D` | `nmrData = nmr.processing.doFFT2D(nmrData, ...)` | 🟢 | 2D FFT。FnMODE 自動判定 (States/TPPI/Echo-AntiEcho)。 |

### 位相補正

| # | 関数 | シグネチャ | 自動化 | 説明 |
|---|---|---|:---:|---|
| 15 | `autoPhase` | `nmrData = nmr.processing.autoPhase(nmrData, ...)` | 🟢/🟡 | エントロピー最小化自動位相補正 (Chen 2002)。標準実験: Auto。水抑制系: Preset (`method='abs'`)。 |
| 16 | `correctPhase` | `nmrData = nmr.processing.correctPhase(nmrData, ph0, ph1, ...)` | 🔵 | ph0/ph1 を明示指定した手動位相補正。 |
| 17 | `autoPhaseF1` | `nmrData = nmr.processing.autoPhaseF1(nmrData, ...)` | 🟡 | F2 積分射影エントロピー最小化による 2D F1 自動位相補正 (ADR-024)。 |
| 18 | `correctPhaseF1` | `nmrData = nmr.processing.correctPhaseF1(nmrData, ph0, ph1, ...)` | 🔵 | 手動 F1 位相補正。全 F2 行に一様適用。ADR-024。 |
| 19 | `interactivePhase` | `nmrDataOut = nmr.processing.interactivePhase(nmrData, ...)` | 🔵 | uifigure スライダー UI によるインタラクティブ位相調整 (R2025a+)。 |

### ベースライン・参照

| # | 関数 | シグネチャ | 自動化 | 説明 |
|---|---|---|:---:|---|
| 20 | `correctBaseline` | `nmrData = nmr.processing.correctBaseline(nmrData, ...)` | 🟢/🟡 | ベースライン補正。方式: `'poly'` (Auto)、`'als'`、`'snip'`、`'auto'` (核種依存 Preset)。ADR-021。 |
| 21 | `setReference` | `nmrData = nmr.processing.setReference(nmrData, refPpm, ...)` | 🔵 | 非破壊的な ppm 参照校正。データを変更せず軸のみ再計算 (ADR-001)。 |
| 22 | `calibrateReference` | `nmrData = nmr.processing.calibrateReference(nmrData, ...)` | 🟡 | 溶媒残留ピークを用いた ppm 参照自動校正。 |

### ピーク検出・フィッティング

| # | 関数 | シグネチャ | 自動化 | 説明 |
|---|---|---|:---:|---|
| 23 | `pickPeaks` | `nmrData = nmr.processing.pickPeaks(nmrData, ...)` | 🟢/🟡 | `findpeaks` ラッパー。標準实験: Auto。水抑制系: Preset (`excludeRegions=[4.2 5.2]`)。 |
| 24 | `fitPeaks` | `nmrData = nmr.processing.fitPeaks(nmrData, ...)` | 🟡 | Lorentzian/疑似 Voigt フィッティング。T2* 計算。重なりピーク同時フィット (ADR-022)。 |
| 25 | `detectCorrelations` | `nmrData = nmr.processing.detectCorrelations(nmrData, ...)` | 🟡 | 純 MATLAB 局所最大値による 2D クロスピーク検出 (Image Processing Toolbox 不要)。結果 → `nmrData.correlations` (ADR-023)。 |

### SNR・T2* 推定

| # | 関数 | シグネチャ | 自動化 | 説明 |
|---|---|---|:---:|---|
| 26 | `estimateSNR` | `nmrData = nmr.processing.estimateSNR(nmrData, ...)` | 🟢 | ASTM E386-90 準拠 SNR 推定。`proc.snr` + `proc.snr_noise_region` を設定。 |
| 27 | `estimateSNR2D` | `nmrData = nmr.processing.estimateSNR2D(nmrData, ...)` | 🟢 | 2D スペクトルのコーナーノイズ法 SNR 推定。`proc.snr_noise_region` に F1 フィールド追加。 |
| 28 | `estimateT2starFid` | `t2star = nmr.processing.estimateT2starFid(nmrData, ...)` | 🟡 | FID 時間域 log-linear 回帰で T2* 推定。Toolbox 不要。 |
| 29 | `optimizeMatchedLbScale` | `result = nmr.processing.optimizeMatchedLbScale(nmrData, ...)` | 🟡 | 乗算ペナルティ式による matched filter LB 自動最適化。 |

### qNMR

| # | 関数 | シグネチャ | 自動化 | 説明 |
|---|---|---|:---:|---|
| 30 | `integrate` | `nmrData = nmr.processing.integrate(nmrData, regions, ...)` | 🔵 | 指定 ppm 領域の積分 (Simpson 則)。`quant.regions` に格納。 |
| 31 | `quantify` | `nmrData = nmr.processing.quantify(nmrData, reference, targets, ...)` | 🔵 | 内部標準法 qNMR。GUM 2008 準拠不確かさ伝播。 |
| 32 | `validateQuant` | `nmrData = nmr.processing.validateQuant(nmrData, ...)` | 🔵 | qNMR 条件検証 (信号機ロジック): d1/T1、温度、線幅。ADR-014/015。 |

### DEPT 分類・帰属

| # | 関数 | シグネチャ | 自動化 | 説明 |
|---|---|---|:---:|---|
| 33 | `classifyDeptMultiplicity` | `nmrData = nmr.processing.classifyDeptMultiplicity(nmrData, dept45, dept90, dept135, ...)` | 🔵 | DEPT-45/90/135 三点から sin^n 則で CH/CH₂/CH₃/四級炭素を分類。 |
| 34 | `editHsqcWithDept` | `nmrData = nmr.processing.editHsqcWithDept(nmrData, deptResult, ...)` | 🔵 | DEPT 分類結果を HSQC correlations に多重度として付与。 |
| 35 | `addAssignment` | `nmrData = nmr.processing.addAssignment(nmrData, peak_id, atom_label, ...)` | 🔵 | 手動帰属エントリを `nmrData.assignments` に追記 (ADR-027)。 |

---

## nmr.visualization — 可視化 (7 関数)

全関数が `'Parent'` (UIAxes 互換、ADR-008) と `'Visible'` (ADR-010) を受け付ける。

| # | 関数 | シグネチャ | 説明 |
|---|---|---|---|
| 36 | `plotSpectrum1D` | `ax = nmr.visualization.plotSpectrum1D(nmrData, ...)` | 1D スペクトル描画 (XDir=reverse)。ピークアノテーション任意。 |
| 37 | `plotFid` | `ax = nmr.visualization.plotFid(nmrData, ...)` | FID タイムドメイン描画。モード: `'real'`/`'imag'`/`'abs'`/`'both'`。 |
| 38 | `overlaySpectra` | `ax = nmr.visualization.overlaySpectra(nmrDataArray, ...)` | 複数スペクトル重ね描き。正規化オプション付き。 |
| 39 | `plotContour2D` | `[fig, ax] = nmr.visualization.plotContour2D(nmrData, ...)` | 2D 等高線プロット + F1/F2 射影。 |
| 40 | `plotQNMR` | `fig = nmr.visualization.plotQNMR(nmrData, ...)` | qNMR 積分検証図。 |
| 41 | `plotDOSY` | `[fig, ax] = nmr.visualization.plotDOSY(nmrData, ...)` | 2D DOSY マップ (ppm × log₁₀D)。各 ppm 点を Gaussian ストライプで描画 (ADR-030)。 |
| 42 | `exportFigure` | `outPath = nmr.visualization.exportFigure(figOrAx, outPath, ...)` | PNG (デフォルト 300 DPI)・PDF (ベクター)・CSV にエクスポート。 |

---

## nmr.ml — 多変量解析 (5 関数)

`toTable` と `buildFeatureMatrix` は `nmrData` を変更しない純粋変換関数。

| # | 関数 | シグネチャ | 説明 |
|---|---|---|---|
| 43 | `toTable` | `T = nmr.ml.toTable(nmrDataArray, ...)` | nmrData 配列 → 補間 MATLAB table。列 `f0001`〜`fN` (ADR-016)。 |
| 44 | `buildFeatureMatrix` | `T = nmr.ml.buildFeatureMatrix(nmrDataArray, ...)` | ビニング特徴量行列 + PQN 正規化。列 `b0001`〜`bN` (ADR-017)。 |
| 45 | `runPCA` | `result = nmr.ml.runPCA(T, ...)` | 主成分分析。スコア・ローディング・寄与率を返す (ADR-018)。 |
| 46 | `runPLSDA` | `result = nmr.ml.runPLSDA(T, labels, ...)` | PLS-DA 判別分析。VIP スコア・交差検証付き (ADR-018)。 |
| 47 | `attachMl` | `nmrData = nmr.ml.attachMl(nmrData, mlData)` | ML 結果を `nmrData.ml` に格納 (ADR-020)。 |

---

## nmr.relax — 緩和解析 (6 関数)

| # | 関数 | シグネチャ | 説明 |
|---|---|---|---|
| 48 | `fitRelaxation` | `result = nmr.relax.fitRelaxation(delays, intensities, experiment, ...)` | T1/T2 緩和フィッティング。実験タイプ: `'T1_IR'`, `'T1_SR'`, `'T2_SE'`, `'T2_CPMG'`, `'T2_biexp'`。AIC/BIC モデル選択 (ADR-019/028)。 |
| 49 | `plotRelaxation` | `fig = nmr.relax.plotRelaxation(result, ...)` | 緩和カーブ可視化。T2_biexp 成分分解表示対応。 |
| 50 | `attachRelax` | `nmrData = nmr.relax.attachRelax(nmrData, relaxResult)` | 緩和結果を `nmrData.relax` に格納 (ADR-020)。 |
| 51 | `computeDosyB` | `bValues = nmr.relax.computeDosyB(nmrData)` | Stejskal-Tanner b ファクター計算: `b = (γδg)²(Δ−δ/3)`。`raw.grad`、`params.dosy_delta/Delta`、`params.nucleus` を使用 (ADR-030)。 |
| 52 | `fitDOSY` | `result = nmr.relax.fitDOSY(bValues, specMatrix, ...)` | 単一指数 DOSY フィッティング `I(b)=I₀·exp(−bD)`。ppm 点ごと独立フィット。Curve Fitting Toolbox 必須 (ADR-030)。 |
| 53 | `attachDosy` | `nmrData = nmr.relax.attachDosy(nmrData, result)` | DOSY フィット結果を `nmrData.dosy` に格納 (ADR-030)。 |

---

## nmr.util — ユーティリティ (5 関数/クラス)

| # | 関数 | シグネチャ | 説明 |
|---|---|---|---|
| 54 | `calcAxes` | `nmrData = nmr.util.calcAxes(nmrData)` | `bf`/`sw_hz`/`npts`/`ref_ppm` から ppm/Hz 軸を冪等再計算。2D `_f1` 軸も対応 (ADR-001)。 |
| 55 | `detectVendor` | `vendor = nmr.util.detectVendor(dataPath)` | ファイル/フォルダ構造から Bruker/Varian/JEOL/JCAMP-DX を自動判定。 |
| 56 | `nucleusTable` | `classdef nmr.util.nucleusTable` | 10 核種の定数: `gamma_rel`, `ppm_range`, `inferBf`, `isPpmInRange`。 |
| 57 | `log` | `classdef nmr.util.log` | ログユーティリティ (static メソッド): `.info`, `.warn`, `.err`, `.debug`, `.print`, `.progress`。 |
| 58 | `printMeta` | `nmr.util.printMeta(nmrData)` | nmrData メタデータ一覧をコンソール表示。ベンダー・核種・BF・SW・Npts・SNR・処理状態。2D 時は F1 パラメータも表示。 |

---

## nmr.pipeline — オーケストレーション (2 関数)

| # | 関数 | シグネチャ | 説明 |
|---|---|---|---|
| 59 | `makeRunDir` | `runDir = nmr.pipeline.makeRunDir(...)` | タイムスタンプ付き実行ディレクトリを `result/runs/<ts>/` 以下に作成。 |
| 60 | `runReproduction` | `report = nmr.pipeline.runReproduction(...)` | 10 参照ケース (Varian/Bruker/JEOL × 1H/¹³C/2D) のフルパイプライン再現検証。 |

---

## パッケージ別集計

| パッケージ | 件数 | スコープ |
|---|:---:|---|
| `nmr.io` | 9 | ファイル I/O: パーサー (Bruker/Varian/JEOL/JCAMP-DX/nmrML) + エクスポーター (JSON/JCAMP/nmrML) |
| `nmr.processing` | 26 | 完全処理パイプライン: 前処理→FFT→位相→ベースライン→ピーク→qNMR→DEPT |
| `nmr.visualization` | 7 | 1D/2D プロット、DOSY マップ、エクスポート |
| `nmr.ml` | 5 | PCA、PLS-DA、特徴量抽出、テーブル変換 |
| `nmr.relax` | 6 | T1/T2 フィッティング、DOSY 拡散係数フィット |
| `nmr.util` | 5 | 軸計算、ベンダー判定、ログ、核種定数 |
| `nmr.pipeline` | 2 | 実行ディレクトリ管理、再現検証 |
| **合計** | **60** | |

---

## 関連ドキュメント

- [function_reference.md](../function_reference.md) — 完全 API: シグネチャ・全オプション・出力フィールド
- [algorithm_guide.md](../algorithm_guide.md) — アルゴリズム根拠とテスト検証戦略
- [preset_catalog.md](../preset_catalog.md) — 実験タイプ別プリセット定義
- [quickstart.md](../quickstart.md) — ステップバイステップ使用ガイド
