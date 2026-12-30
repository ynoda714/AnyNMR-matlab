[← README](README.ja.md) | 🇬🇧 [English](../function_catalog.md)

# 関数カタログ — AnyNMR

> **66 関数** 7 パッケージ (v2.0.0)。
> 詳細な API シグネチャ・オプション一覧 → [function_reference.ja.md](function_reference.ja.md)  
> アルゴリズム根拠・テスト戦略 → [algorithm_guide.ja.md](algorithm_guide.ja.md)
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

## nmr.io — データ I/O (10 関数)

パーサーは共通の `nmrData` 構造体を使用する。スペクトル入力では `spec` を設定し、`raw.fid` は空になる。ベンダー固有の前処理は各ローダーで行う。

| # | 関数 | シグネチャ | 説明 |
|---|---|---|---|
| 1 | `loadAuto` | `nmrData = nmr.io.loadAuto(dataPath)` | ベンダーを判定し対応するローダーに委譲する。 |
| 2 | `loadBruker` | `nmrData = nmr.io.loadBruker(dataPath)` | Bruker データを読み GRPDLY を補正。DOSY では存在時に勾配を `difflist`、δ を P[30]、Δ を D[20] から設定。 |
| 3 | `loadVarian` | `nmrData = nmr.io.loadVarian(dataPath)` | Varian/Agilent `.fid` フォルダ読込 (`procpar` + `fid`)。status ビット型判定。2D: ¹⁵N F1 チャンネル自動判定。DOSY: `gzlvl1` 配列検出。 |
| 4 | `loadJeol` | `nmrData = nmr.io.loadJeol(dataPath)` | JEOL JDF の固定ヘッダを少なくとも 1296 バイトまで読み、エンディアンフラグを検査し、フラグが示すバイト順でデータを読む。旧形式の配列 FID と DOSY メタデータに対応。 |
| 5 | `loadJcampDx` | `nmrData = nmr.io.loadJcampDx(filePath)` | JCAMP-DX `.jdx`/`.dx` 読込。AFFN + ASDF (SQZ/DIF/DUP) エンコード。NTuples R+I ページ対応。 |
| 6 | `loadNmrMl` | `nmrData = nmr.io.loadNmrMl(filePath)` | nmrML 1.0 XML 読込。Base64+IEEE754 FID デコード (Complex128/64)。nmrCV 語彙マッピング。 |
| 7 | `validateNmrData` | `nmr.io.validateNmrData(nmrData)` | `nmrData` 構造体の必須フィールド・型・整合性を検証。全パーサー出力後に呼ばれる。 |
| 8 | `exportJson` | `nmr.io.exportJson(nmrData, filePath, ...)` | メタデータを出力。`IncludeData` の既定は false。true では `orig_header`、スペクトル実部、`raw_fid_real` として FID 実部も出力。 |
| 9 | `exportJcampdx` | `nmr.io.exportJcampdx(nmrData, filePath)` | 1D FID またはスペクトルを出力。スペクトルの往復では実部のみ保持。ppm の基準は保持。 |
| 10 | `exportNmrMl` | `nmr.io.exportNmrMl(nmrData, filePath)` | 1D データを nmrML に出力。AnyNMR で読み戻すと ppm の基準は保持される。 |

---

## nmr.processing — スペクトル処理 (30 関数)

多くの処理関数は `nmrData` を更新して履歴を記録する。一部は数値や結果構造体を返し、変更がない場合は履歴を記録せずに戻ることがある。

### プリセット (パイプライン一括適用)

| # | 関数 | シグネチャ | 自動化 | 説明 |
|---|---|---|:---:|---|
| 11 | `applyPreset` | `nmrData = nmr.processing.applyPreset(nmrData, presetName, ...)` | 🟡 | 名前付き処理パイプラインを 1 行で適用。7 プリセット対応: `standard_1H`, `water_suppressed_1H`, `standard_13C`, `high_res_1H`, `standard_19F`, `2D_homonuclear`, `2D_heteronuclear`。 |

### 前処理 (FFT 前)

| # | 関数 | シグネチャ | 自動化 | 説明 |
|---|---|---|:---:|---|
| 12 | `applyWindow` | `nmrData = nmr.processing.applyWindow(nmrData, type, ...)` | 🟡 | `em`、`gm`、`sine`、`matched` 窓を適用。既定 LB は em 0.5 Hz、gm 0。プリセットは別途値を指定。 |
| 13 | `defaultLineBroadening` | `lb = nmr.processing.defaultLineBroadening(nucleus)` | 🟢 | アプリの既定 LB (Hz): 13C 2.0、19F 1.0、31P 5.0、その他 0.5。 |
| 14 | `zeroFill` | `nmrData = nmr.processing.zeroFill(nmrData, ...)` | 🟢 | factor 指定時は次の 2 冪に丸める（既定 2）。正の `npts` は指定サイズを使用し、元以下なら変更しない。 |

### FFT

| # | 関数 | シグネチャ | 自動化 | 説明 |
|---|---|---|:---:|---|
| 15 | `processFid` | `nmrData = nmr.processing.processFid(nmrData, winFunc, lb, zf)` | 🟡 | 窓関数、ゼロ充填、変換を実行。 |
| 16 | `doFFT` | `nmrData = nmr.processing.doFFT(nmrData, ...)` | 🟢 | 1D FFT/iFFT。ファーストポイント補正は正方向のみで、`first_point_corr_skip` により自動省略される場合がある。 |
| 17 | `transformFid` | `nmrData = nmr.processing.transformFid(nmrData)` | 🟢 | データの次元に応じて 2D または 1D FFT を実行。 |
| 18 | `doFFT2D` | `nmrData = nmr.processing.doFFT2D(nmrData, ...)` | 🟢 | 必須の `params.fnmode_f1` に応じた 2D FFT。 |

### 位相補正

| # | 関数 | シグネチャ | 自動化 | 説明 |
|---|---|---|:---:|---|
| 19 | `autoPhase` | `nmrData = nmr.processing.autoPhase(nmrData, ...)` | 🟢/🟡 | エントロピー最小化自動位相補正 (Chen 2002)。標準実験: Auto。水抑制系: Preset (`method='abs'`)。 |
| 20 | `setPhase` | `nmrData = nmr.processing.setPhase(phaseRef, ph0, ph1)` | 🔵 | 記録された位相を基準に絶対位相角を設定。 |
| 21 | `correctPhase` | `nmrData = nmr.processing.correctPhase(nmrData, ph0, ph1, ...)` | 🔵 | ph0/ph1 を明示指定した手動位相補正。 |
| 22 | `autoPhaseF1` | `nmrData = nmr.processing.autoPhaseF1(nmrData, ...)` | 🟡 | F2 積分射影エントロピー最小化による 2D F1 自動位相補正。 |
| 23 | `correctPhaseF1` | `nmrData = nmr.processing.correctPhaseF1(nmrData, ph0, ph1, ...)` | 🔵 | 手動 F1 位相補正。全 F2 行に一様適用。 |
| 24 | `interactivePhase` | `nmrDataOut = nmr.processing.interactivePhase(nmrData, ...)` | 🔵 | uifigure スライダー UI によるインタラクティブ位相調整。 |

### ベースライン・参照

| # | 関数 | シグネチャ | 自動化 | 説明 |
|---|---|---|:---:|---|
| 25 | `correctBaseline` | `nmrData = nmr.processing.correctBaseline(nmrData, ...)` | 🟢/🟡 | ベースライン補正。方式: `'poly'` (Auto)、`'als'`、`'snip'`、`'auto'` (核種依存 Preset)。 |
| 26 | `setReference` | `nmrData = nmr.processing.setReference(nmrData, refPpm, ...)` | 🔵 | 非破壊的な ppm 参照校正。データを変更せず軸のみ再計算。 |
| 27 | `calibrateReference` | `nmrData = nmr.processing.calibrateReference(nmrData, ...)` | 🟡 | 溶媒残留ピークを用いた ppm 参照自動校正。 |

### ピーク検出・フィッティング

| # | 関数 | シグネチャ | 自動化 | 説明 |
|---|---|---|:---:|---|
| 28 | `pickPeaks` | `nmrData = nmr.processing.pickPeaks(nmrData, ...)` | 🟢/🟡 | `findpeaks` ラッパー。標準実験: Auto。水抑制系: Preset (`excludeRegions=[4.2 5.2]`)。 |
| 29 | `fitPeaks` | `nmrData = nmr.processing.fitPeaks(nmrData, ...)` | 🟡 | Lorentzian/疑似 Voigt フィッティング。T2* 計算。重なりピーク同時フィット。 |
| 30 | `detectCorrelations` | `nmrData = nmr.processing.detectCorrelations(nmrData, ...)` | 🟡 | 純 MATLAB 局所最大値による 2D クロスピーク検出 (Image Processing Toolbox 不要)。結果 → `nmrData.correlations`。 |

### SNR・T2* 推定

| # | 関数 | シグネチャ | 自動化 | 説明 |
|---|---|---|:---:|---|
| 31 | `estimateSNR` | `nmrData = nmr.processing.estimateSNR(nmrData, ...)` | 🟢 | 実部の最大値を MAD 外れ値除去後のノイズ標準偏差で割り、SNR とノイズ領域を保存。 |
| 32 | `estimateSNR2D` | `nmrData = nmr.processing.estimateSNR2D(nmrData, ...)` | 🟢 | 2D スペクトルのコーナーノイズ法 SNR 推定。`proc.snr_noise_region` に F1 フィールド追加。 |
| 33 | `estimateT2starFid` | `t2star = nmr.processing.estimateT2starFid(nmrData, ...)` | 🟡 | FID 時間域 log-linear 回帰で T2* 推定。Toolbox 不要。 |
| 34 | `optimizeMatchedLbScale` | `result = nmr.processing.optimizeMatchedLbScale(nmrData, ...)` | 🟡 | 乗算ペナルティ式による matched filter LB 自動最適化。 |

### qNMR

| # | 関数 | シグネチャ | 自動化 | 説明 |
|---|---|---|:---:|---|
| 35 | `integrate` | `nmrData = nmr.processing.integrate(nmrData, regions, ...)` | 🔵 | ppm 領域を積分。既定は trapz、Simpson も選択可能。結果は `quant.regions`。 |
| 36 | `quantify` | `nmrData = nmr.processing.quantify(nmrData, reference, targets, ...)` | 🔵 | 内部標準法 qNMR。不確かさの伝播を計算。 |
| 37 | `validateQuant` | `nmrData = nmr.processing.validateQuant(nmrData, ...)` | 🔵 | d1/T1、SNR、積分、パルス、反復積分 RSD、温度、実験種別を検証。 |

### DEPT 分類・帰属

| # | 関数 | シグネチャ | 自動化 | 説明 |
|---|---|---|:---:|---|
| 38 | `classifyDeptMultiplicity` | `result = nmr.processing.classifyDeptMultiplicity(dept45, dept90, dept135, ...)` | 🔵 | DEPT45 のピークを起点に DEPT90/135 から CH/CH₂/CH₃/unknown を分類。四級炭素は検出しない。 |
| 39 | `editHsqcWithDept` | `nmrData = nmr.processing.editHsqcWithDept(nmrData, deptResult, ...)` | 🔵 | DEPT 分類結果を HSQC correlations に多重度として付与。 |
| 40 | `addAssignment` | `nmrData = nmr.processing.addAssignment(nmrData, peak_id, atom_label, ...)` | 🔵 | 手動帰属エントリを `nmrData.assignments` に追記。 |

---

## nmr.visualization — 可視化 (7 関数)

描画関数は `Parent` と `Visible` を受け付けるが、`plotQNMR` は `Visible` のみ、`exportFigure` はどちらも受け付けない。`plotContour2D` の `Parent` は figure または UIAxes で、UIAxes では射影と対話機能を省略する。

| # | 関数 | シグネチャ | 説明 |
|---|---|---|---|
| 41 | `plotSpectrum1D` | `ax = nmr.visualization.plotSpectrum1D(nmrData, ...)` | 1D スペクトル描画 (XDir=reverse)。ピークアノテーション任意。 |
| 42 | `plotFid` | `ax = nmr.visualization.plotFid(nmrData, ...)` | FID タイムドメイン描画。モード: `'real'`/`'imag'`/`'abs'`/`'both'`。 |
| 43 | `overlaySpectra` | `ax = nmr.visualization.overlaySpectra(nmrDataArray, ...)` | 複数スペクトル重ね描き。正規化オプション付き。 |
| 44 | `plotContour2D` | `[axC, hFig] = nmr.visualization.plotContour2D(nmrData, ...)` | 2D 等高線と F1/F2 射影。UIAxes では射影と対話機能を省略。 |
| 45 | `plotQNMR` | `fig = nmr.visualization.plotQNMR(nmrData, ...)` | qNMR 積分検証図。 |
| 46 | `plotDOSY` | `[fig, ax] = nmr.visualization.plotDOSY(nmrData, ...)` | `dosy.D`、`dosy.I0`、`dosy.signalMask` を使用。マスクが真で有限正の D と正の I0 を持つ点のみ Gaussian ストライプを描画。 |
| 47 | `exportFigure` | `outPath = nmr.visualization.exportFigure(figOrAx, outPath, ...)` | PNG (デフォルト 300 DPI)・PDF (ベクター)・CSV にエクスポート。 |

---

## nmr.ml — 多変量解析 (5 関数)

`toTable` と `buildFeatureMatrix` は `nmrData` を変更しない純粋変換関数。

| # | 関数 | シグネチャ | 説明 |
|---|---|---|---|
| 48 | `toTable` | `T = nmr.ml.toTable(nmrDataArray, ...)` | nmrData 配列 → 補間 MATLAB table。列 `f0001`〜`fN`。 |
| 49 | `buildFeatureMatrix` | `T = nmr.ml.buildFeatureMatrix(nmrDataArray, ...)` | ビニング特徴量行列 + PQN 正規化。列 `b0001`〜`bN`。 |
| 50 | `runPCA` | `result = nmr.ml.runPCA(T, ...)` | 主成分分析。スコア・ローディング・寄与率を返す。 |
| 51 | `runPLSDA` | `result = nmr.ml.runPLSDA(T, labels, ...)` | VIP スコア付き PLS-DA。交差検証は任意で既定では無効。 |
| 52 | `attachMl` | `nmrData = nmr.ml.attachMl(nmrData, mlData)` | ML 結果を `nmrData.ml` に格納。 |

---

## nmr.relax — 緩和解析 (6 関数)

| # | 関数 | シグネチャ | 説明 |
|---|---|---|---|
| 53 | `fitRelaxation` | `result = nmr.relax.fitRelaxation(delays, intensities, experiment, ...)` | T1/T2 モデル `T1_IR`、`T1_SR`、`T2_CPMG`、`T2_biexp` をフィット。比較用に AIC/BIC を返す。 |
| 54 | `plotRelaxation` | `fig = nmr.relax.plotRelaxation(result, ...)` | 緩和カーブ可視化。T2_biexp 成分分解表示対応。 |
| 55 | `attachRelax` | `nmrData = nmr.relax.attachRelax(nmrData, relaxResult)` | 緩和結果を `nmrData.relax` に格納。 |
| 56 | `computeDosyB` | `bValues = nmr.relax.computeDosyB(nmrData)` | Stejskal-Tanner b ファクター計算: `b = (γδg)²(Δ−δ/3)`。`raw.grad`、`params.dosy_delta/Delta`、`params.nucleus` を使用。 |
| 57 | `fitDOSY` | `result = nmr.relax.fitDOSY(bValues, specMatrix, ...)` | 単一指数 DOSY フィッティング `I(b)=I₀·exp(−bD)`。ppm 点ごと独立フィット。Curve Fitting Toolbox 必須。 |
| 58 | `attachDosy` | `nmrData = nmr.relax.attachDosy(nmrData, result)` | DOSY フィット結果を `nmrData.dosy` に格納。 |

---

## nmr.util — ユーティリティ (6 関数/クラス)

| # | 関数 | シグネチャ | 説明 |
|---|---|---|---|
| 59 | `calcAxes` | `nmrData = nmr.util.calcAxes(nmrData)` | `bf`/`sw_hz`/`npts`/`ref_ppm` から ppm/Hz 軸を冪等再計算。2D `_f1` 軸も対応。 |
| 60 | `detectVendor` | `vendor = nmr.util.detectVendor(dataPath)` | ファイルやフォルダから Bruker、Varian、JEOL、JCAMP-DX、nmrML を判定。 |
| 61 | `isVerified2D` | `tf = nmr.util.isVerified2D(nmrData)` | 2D 実験が全ベンダーで検証済みか判定。 |
| 62 | `nucleusTable` | `classdef nmr.util.nucleusTable` | static メソッド: `get`、`isKnown`、`inferBf`、`isPpmInRange`、`list`。`get` は `gamma_rel` 等を返す。 |
| 63 | `log` | `classdef nmr.util.log` | ログユーティリティ (static メソッド): `.info`, `.warn`, `.err`, `.debug`, `.print`, `.progress`。 |
| 64 | `printMeta` | `nmr.util.printMeta(nmrData)` | ベンダー、核種、BF、SW、Npts、処理状態、SNR、存在時の溶媒と 2D F1 パラメータを表示。 |

---

## nmr.pipeline — オーケストレーション (2 関数)

| # | 関数 | シグネチャ | 説明 |
|---|---|---|---|
| 65 | `makeRunDir` | `runDir = nmr.pipeline.makeRunDir(...)` | 既定では `result/runs/` 以下にタイムスタンプ付きディレクトリを作成。`BaseDir` で変更可能。同名が存在すればそのパスを返す。 |
| 66 | `runReproduction` | `report = nmr.pipeline.runReproduction(...)` | Varian・Bruker・JEOL の 1H・13C、および Bruker・JEOL の COSY・HSQC を再現検証。 |

---

`nmr.app` はアプリ内部用パッケージであり、表と合計には含めない。

## パッケージ別集計

| パッケージ | 件数 | スコープ |
|---|:---:|---|
| `nmr.io` | 10 | ファイル I/O: パーサー (Bruker/Varian/JEOL/JCAMP-DX/nmrML) + エクスポーター (JSON/JCAMP/nmrML) |
| `nmr.processing` | 30 | 完全処理パイプライン: 前処理→FFT→位相→ベースライン→ピーク→qNMR→DEPT |
| `nmr.visualization` | 7 | 1D/2D プロット、DOSY マップ、エクスポート |
| `nmr.ml` | 5 | PCA、PLS-DA、特徴量抽出、テーブル変換 |
| `nmr.relax` | 6 | T1/T2 フィッティング、DOSY 拡散係数フィット |
| `nmr.util` | 6 | 軸計算、ベンダー判定、ログ、核種定数 |
| `nmr.pipeline` | 2 | 実行ディレクトリ管理、再現検証 |
| **合計** | **66** | |

---

## 関連ドキュメント

- [function_reference.ja.md](function_reference.ja.md) — 完全 API: シグネチャ・全オプション・出力フィールド
- [algorithm_guide.ja.md](algorithm_guide.ja.md) — アルゴリズム根拠とテスト検証戦略
- [preset_catalog.ja.md](preset_catalog.ja.md) — 実験タイプ別プリセット定義
- [quickstart.ja.md](quickstart.ja.md) — ステップバイステップ使用ガイド
