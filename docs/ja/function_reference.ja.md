[← README](README.ja.md) | 🇬🇧 [English](../function_reference.md)

# Function Reference — src/+nmr/

> `addpath('src')` で `nmr.*` として利用可能。
> アルゴリズム根拠・テスト検証戦略 → [algorithm_guide.ja.md](algorithm_guide.ja.md)

---

## nmrData の構造

読み込み関数はこの共通構造体を使い、フィールドは入力とベンダーにより異なります。多くの処理関数はこれを受け取って返します。

| フィールド | 内容 |
|---|---|
| `raw.fid`、`raw.dim`、`raw.time` | 複素 FID（点数 × 増分数）、次元（1 か 2）、時間軸（s） |
| `spec.data` | 複素スペクトル（FFT の後） |
| `spec.ppm`、`spec.hz` | 直接観測の軸 |
| `spec.ppm_f1`、`spec.hz_f1` | 間接観測の軸（2D） |
| `params.bf`、`params.sw_hz`、`params.npts` | 周波数（MHz）、スペクトル幅（Hz）、点数 |
| `params.nucleus`、`params.ref_ppm` | `'1H'` などの核種、軸の中心の化学シフト |
| `proc.isFT`、`proc.isPhased`、`proc.ph0`、`proc.ph1`、`proc.history` | 処理の状態と履歴 |
| `peaks`、`quant` | ピーク検出と定量で追加される |
| `info.vendor`、`info.source_path` | データの出所 |

---

## nmr.io — データ読込・エクスポート

パーサーは共通の `nmrData` を返し、フィールドは入力とベンダーにより異なる。スペクトル入力では `raw.fid` は空で `spec` が設定される。

| 関数 | シグネチャ | 概要 |
|---|---|---|
| `loadAuto` | `nmrData = nmr.io.loadAuto(dataPath)` | ベンダー自動判定 + ロード。`detectVendor` で判定後に `loadBruker`/`loadVarian`/`loadJeol`/`loadJcampDx`/`loadNmrMl` を委譲呼び出し。アプリの標準の読み込み口 |
| `loadBruker` | `nmrData = nmr.io.loadBruker(dataPath)` | Bruker 実験フォルダ読込。`acqus`+`fid`/`ser`。GRPDLY 時間域補正込み。DOSY 時: 存在時に `difflist` から `raw.grad` (T/m)、P[30] から `params.dosy_delta`、D[20] から `params.dosy_Delta` を設定。 間引き測定（NUS）の 2D は再構成できないため、`unsupportedNus` エラーで停止。 |
| `loadVarian` | `nmrData = nmr.io.loadVarian(dataPath)` | Varian/Agilent `.fid` フォルダ読込。`procpar`+`fid`。status ビット型判定。2D 時: `dn2`/`dfrq2` のジャイロ磁気比で ¹⁵N F1 チャンネルを自動判定。DOSY 時: `array="gzlvl1"` 検出 → `gzlvl1`×`DAC_to_G`×0.01 で `raw.grad` (T/m) 設定、`gt1`/`del` から `params.dosy_delta`/`params.dosy_Delta` 設定。 間引き測定（NUS）の 2D は再構成できないため、`unsupportedNus` エラーで停止。 |
| `loadJeol` | `nmrData = nmr.io.loadJeol(dataPath)` | JEOL `.jdf` ファイル読込。固定ヘッダフィールドを少なくとも 1296 バイトまで読み、エンディアンフラグを検査・保存し、データはそのバイト順で読む。デジタルフィルタの群遅延はフィルタの項目から計算して取り除く (`params.grpdly` は端数を含む値)。項目が読めないときは警告 `nmr:io:loadJeol:filterUnknown` を出し、FID はシフトしない。旧 Delta フォーマット (BF/SW 単位変換・arrayed 多重 FID) に自動対応。DOSY 時: JDF 同ディレクトリの companion ファイル (`gradient_table.gdt/.gtb/.txt` 等) または `GRAD_AMP` ブロックから `raw.grad` (T/m) を設定、`DIFF_DELTA`/`DIFF_BIGDELTA` ブロックから `params.dosy_delta`/`params.dosy_Delta` を設定。 間引き測定（NUS）の 2D は再構成できないため、`unsupportedNus` エラーで停止。 |
| `loadJcampDx` | `nmrData = nmr.io.loadJcampDx(filePath)` | JCAMP-DX `.jdx`/`.dx` 読込。AFFN + ASDF (SQZ/DIF/DUP) 対応。NMR FID → `raw.fid`; NMR SPECTRUM → `spec.data` + `proc.isFT=true` |
| `loadNmrMl` | `nmrData = nmr.io.loadNmrMl(filePath)` | nmrML `.nmrML` XML 読込。Base64+IEEE754 FID デコード (Complex128/Complex64)。nmrCV 語彙マッピング |
| `validateNmrData` | `nmr.io.validateNmrData(nmrData)` | `nmrData` 構造体の必須フィールド検証。全パーサー出力後に呼ばれる。スペクトル入力モード対応。`raw.grad` が存在し空でない DOSY pseudo-2D では F1 パラメータ要件を免除 |
| `exportJson` | `nmr.io.exportJson(nmrData, filePath, ...)` | `nmrData` の params/info/proc/peaks/quant を JSON エクスポート。`'IncludeData'` の既定値は false。true では `orig_header` と `spec.data`、`raw.fid` の実部を出力（FID の JSON キーは `raw_fid_real`） |
| `exportJcampdx` | `nmr.io.exportJcampdx(nmrData, filePath)` | JCAMP-DX 5.01 AFFN エクスポート。FID (real/imag interleave) または Spectrum (real のみ)。1D 限定。スペクトルの往復では実部のみ保存。スペクトルの X の値は ppm 基準からの Hz。`ref_ppm`、群遅延、先頭点の扱いは `##$ANYNMR_` のラベルに保存 |
| `exportNmrMl` | `nmr.io.exportNmrMl(nmrData, filePath)` | nmrML 1.0 XML エクスポート。Complex128 base64 エンコード。1D 限定。`ref_ppm`、群遅延、先頭点の扱いは `AnyNMR:` で始まる `userParam` 要素に保存し、スペクトル軸はそこから再生成。他のソフトはこの要素を読まない |

#### loadJcampDx オプション
| LDR | 対応 | 備考 |
|---|---|---|
| `##.OBSERVE FREQUENCY` | ✅ | → `params.bf` (MHz) |
| `##.OBSERVE NUCLEUS` | ✅ | `^` 除去、整形 |
| `##.SWEEP WIDTH` | ✅ | → `params.sw_hz`。未設定時は X 軸から推定し、推定できなければ 5000 Hz |
| `##ORIGIN` | ✅ | → `info.orig_vendor` |
| `##XYDATA` AFFN | ✅ | 空白/カンマ区切り数値 |
| `##XYDATA` ASDF SQZ | ✅ | `@`, `A-I`, `a-i` 文字エンコード |
| `##XYDATA` ASDF DIF | ✅ | `J-R`, `j-r` 差分エンコード |
| `##XYDATA` ASDF DUP | ✅ | `S-Z` の繰返し数は順に 1〜8、`s` は 9。後ろに数字が続く場合は複数桁 |
| `##XYDATA` PAC | 部分対応 | 区切りのない符号付き数値を順に読み取る。PAC 全形式の対応は未確認 |
| NTUPLES (R+I pages) FID | ✅ | `##DATA CLASS=NTUPLES` + `##DATA TYPE=NMR FID`。R/I ページを複素 `raw.fid` に合成 |
| NTUPLES (R+I pages) SPECTRUM | ✅ | `##DATA CLASS=NTUPLES` + `##DATA TYPE=NMR SPECTRUM`。R/I ページを複素 `spec.data` に合成 |

### パーサー共通出力

パーサーは共通の `nmrData` 構造体を使い、フィールドは入力とベンダーにより異なる。スペクトル入力では `raw.fid` は空で `spec` が設定される。主要フィールド:
- `raw.fid` (complex double), `raw.dim`, `raw.time`
- `params.bf`, `params.sw_hz`, `params.npts`, `params.nucleus`, `params.ref_ppm`
- `spec.*` (FFT 後に設定)、スペクトル入力時は `spec.data`/`spec.ppm` も設定済み
- `proc.*`, `info.vendor`, `info.source_path`, `info.orig_header`

---

## nmr.processing — スペクトル処理

`correctBaseline`、`integrate`、`pickPeaks`、`estimateSNR` は、2D スペクトルには `nmr:processing:<関数名>:not1D` を出す。1D を積み重ねたデータ (DOSY、T1) は受け付ける。

多くの処理関数は `nmrData` を受け取り返し、操作を `proc.history` に記録する。`defaultLineBroadening`、`estimateT2starFid`、`optimizeMatchedLbScale`、`classifyDeptMultiplicity` などは数値や結果構造体を返す。サイズ不足の `zeroFill` のように変更せず履歴追加前に戻る場合もある。
🟢 = Auto (デフォルト動作) / 🟡 = Preset (実験タイプ設定) / 🔵 = Manual (データ固有指定) → 詳細: [preset_catalog.ja.md](preset_catalog.ja.md)

### プリセット (パイプライン一括適用)

| 関数 | シグネチャ | 主要オプション | 自動化 | 概要 |
|---|---|---|:---:|---|
| `applyPreset` | `nmrData = nmr.processing.applyPreset(nmrData, presetName, ...)` | `'SkipPreFFT'` (false), `'SkipPhase'` (false) | 🟡 Preset | 1D は applyWindow→zeroFill→doFFT→autoPhase→correctBaseline→pickPeaks。2D は doFFT2D を使い位相・ベースライン補正とピーク検出を省略。処理済み状態やスキップオプションでも一部を省略。7 プリセット対応 → [preset_catalog.ja.md](preset_catalog.ja.md) |

### 前処理 (FFT 前)

| 関数 | シグネチャ | 主要オプション | 自動化 | 概要 |
|---|---|---|:---:|---|
| `applyWindow` | `nmrData = nmr.processing.applyWindow(nmrData, type, ...)` | `'lb'` (Hz), `'gf'` — type: `'em'`/`'gm'`/`'sine'`/`'matched'` | 🟡 Preset | FID 窓関数適用。関数の既定 lb は em で 0.5 Hz、gm で 0。プリセットは核種に応じた値 (¹H: 0.3, ¹³C: 2.0, ¹⁹F: 1.0) を指定。matched: `'t2star'`, `'lbScale'`, `'stat'` |
| `zeroFill` | `nmrData = nmr.processing.zeroFill(nmrData, ...)` | `'factor'` (2), `'npts'` (明示) | 🟢 Auto | ゼロ充填。factor 指定時は次の 2 冪に丸め、正の npts 指定時はそのサイズを使用。既存サイズ以下なら変更しない |
| `defaultLineBroadening` | `lb = nmr.processing.defaultLineBroadening(nucleus)` | — | 🟢 Auto | アプリが既定で使う線幅拡大 (Hz): ¹³C 2.0、¹⁹F 1.0、³¹P 5.0、その他 0.5 |
| `processFid` | `nmrData = nmr.processing.processFid(nmrData, winFunc, lb, zf)` | — | 🟡 Preset | `applyWindow` → `zeroFill` → `transformFid` を 1 回で実行 |

### FFT

| 関数 | シグネチャ | 主要オプション | 自動化 | 概要 |
|---|---|---|:---:|---|
| `doFFT` | `nmrData = nmr.processing.doFFT(nmrData, ...)` | `'inverse'` (false), `'firstPointCorr'` (true) | 🟢 Auto | 1D FFT/iFFT。初点補正は正方向のみ。省略時は `proc.first_point_corr_skip` により無効になる場合がある |
| `doFFT2D` | `nmrData = nmr.processing.doFFT2D(nmrData, ...)` | `'firstPointCorr'` (true) | 🟢 Auto | 2D FFT。必須の `params.fnmode_f1` に応じて States/TPPI/Echo-AntiEcho/QF/QF-N を処理。`'firstPointCorr'` を省略し `proc.first_point_corr_skip` が真なら、F2 だけ補正しない |
| `transformFid` | `nmrData = nmr.processing.transformFid(nmrData)` | — | 🟢 Auto | 2D は `doFFT2D`、それ以外は `doFFT` |

### 位相補正

| 関数 | シグネチャ | 主要オプション | 自動化 | 概要 |
|---|---|---|:---:|---|
| `autoPhase` | `nmrData = nmr.processing.autoPhase(nmrData, ...)` | `'nStart'` (1), `'method'`, `'order'` (1), `'ph0_init'` ([]), `'ph1_init'` (0), `'penalty'` (1), `'initFromFid'` (true) | 🟢 / 🟡 | エントロピー最小化自動位相補正 (Chen 2002)。標準実験は Auto。水抑制プリセットは `method='abs', nStart=4, penalty=0.5` を指定。`neg_integral_ratio` 警告閾値: DOSY=0.50（優先）、¹H=0.10、その他の核種=0.60。反転回復の系列は最後の列を正にする。群遅延を除いた JEOL データ（¹⁹F 以外）は、探索オプションを指定しなければ ph0/ph1 をピーク位相に当てはめる（アルゴリズムガイド 3.5） |
| `correctPhase` | `nmrData = nmr.processing.correctPhase(nmrData, ph0, ph1, ...)` | `'pivot'` (0.5) | 🔵 Manual | 手動位相補正 |
| `setPhase` | `nmrData = nmr.processing.setPhase(phaseRef, ph0, ph1)` | — | 🔵 Manual | 位相を指定の角度 (度) にする。`phaseRef.proc` に記録された角度との差を適用 |
| `autoPhaseF1` | `nmrData = nmr.processing.autoPhaseF1(nmrData, ...)` | `'order'` (1), `'method'`, `'nStart'` (1), `'ph0_init'` (0), `'ph1_init'` (0), `'penalty'` (1) | 🟡 Preset | F2 積分射影エントロピー最小化による 2D F1 自動位相補正。`proc.phase_quality_f1` 自動付与 |
| `correctPhaseF1` | `nmrData = nmr.processing.correctPhaseF1(nmrData, ph0, ph1, ...)` | `'pivot'` (0.5) | 🔵 Manual | 手動 F1 位相補正。全 F2 行に一様適用（ブロードキャスト） |
| `interactivePhase` | `nmrDataOut = nmr.processing.interactivePhase(nmrData, ...)` | `'Title'` | 🔵 Manual | uifigure スライダー UI |

### ベースライン・参照

| 関数 | シグネチャ | 主要オプション | 自動化 | 概要 |
|---|---|---|:---:|---|
| `correctBaseline` | `nmrData = nmr.processing.correctBaseline(nmrData, ...)` | `'method'` (`'poly'`/`'als'`/`'snip'`/`'auto'`), `'degree'`, `'lambda'`, `'p_asym'`, `'niter'`, `'regions'`, `'threshold'` (0.05) | 🟢 / 🟡 | ベースライン補正。デフォルト `'poly'` は Auto。`'auto'` は nucleus 依存選択 (¹H→als, else→snip) で Preset 動作。`offset_ratio` 警告閾値: ¹H=1.0 / sparse(¹³C 等)=3.0 (nucleus 依存) |
| `setReference` | `nmrData = nmr.processing.setReference(nmrData, refPpm, ...)` | `'peakPpm'` | 🔵 Manual | 非破壊 ppm 参照設定 |
| `calibrateReference` | `nmrData = nmr.processing.calibrateReference(nmrData, ...)` | `'solvent'`, `'windowPpm'`, `'axis'` (`'F2'`) | 🟡 Preset | 溶媒残留ピークで自動校正 |

### ピーク検出・フィッティング

| 関数 | シグネチャ | 主要オプション | 自動化 | 概要 |
|---|---|---|:---:|---|
| `pickPeaks` | `nmrData = nmr.processing.pickPeaks(nmrData, ...)` | `'minHeight'`, `'minProm'` (0.02), `'maxWidth'`, `'excludeRegions'` (Nx2, []) | 🟢 / 🟡 | `findpeaks` ラッパー。標準実験は Auto。水抑制系は `excludeRegions=[4.2 5.2], minProm=0.001` が必要 (Preset) |
| `fitPeaks` | `nmrData = nmr.processing.fitPeaks(nmrData, ...)` | `'model'` (`'lorentzian'`/`'voigt'`), `'fitMode'` (`'auto'`/`'individual'`), `'baselineModel'` (`'none'`/`'constant'`/`'linear'`), `'fitRange'` | 🟡 Preset | Lorentzian/疑似Voigt フィッティング。T2* 計算・重なり同時フィット |
| `detectCorrelations` | `nmrData = nmr.processing.detectCorrelations(nmrData, ...)` | `'MinHeight'` (0.05), `'HalfWin'` (3), `'Type'` (`''`), `'UseAbs'` (false) | 🟡 Preset | 2D スペクトルのクロスピーク局所最大値検出 → `nmrData.correlations` 格納。Image Processing Toolbox 不要 |

#### detectCorrelations 出力フィールド (`nmrData.correlations(k)`)

| フィールド | 型 | 内容 |
|---|---|---|
| `ppm_f2` | double | F2 ppm 座標 |
| `ppm_f1` | double | F1 ppm 座標 |
| `intensity` | double | 正規化強度 (0-1, 最大ピーク比) |
| `type` | char | 実験タイプ: `'COSY'`/`'TOCSY'`/`'HSQC'`/`'N-HSQC'`/`'HMBC'`/`'NOESY'`/`'unknown'` |
| `semantic_tag` | char | 意味ラベル: `'H-H_bond'`/`'H-C_1bond'`/`'H-N_1bond'`/`'H-C_longrange'`/`'H-H_spatial'`/`''` |
| `confidence` | double | 信頼度 [0-1]。正規化強度と同値 |

グリッドインデックス `peak_idx_f2`、`peak_idx_f1` はこの関数では設定しない。

> **事前条件**: `proc.isFT=true`、`raw.dim=2`、`spec.ppm_f1` 存在 (`doFFT2D` 後に満たされる)

### SNR・T2* 推定

| 関数 | シグネチャ | 主要オプション | 自動化 | 概要 |
|---|---|---|:---:|---|
| `estimateSNR` | `nmrData = nmr.processing.estimateSNR(nmrData, ...)` | `'noiseRegion'` (ppm range), `'noiseFrac'` (0.05), `'threshold'` | 🟢 Auto | 実部の最大値を MAD 外れ値除外後のノイズ標準偏差で割った SNR。`proc.snr` + `proc.snr_noise_region` 設定 |
| `estimateSNR2D` | `nmrData = nmr.processing.estimateSNR2D(nmrData, ...)` | `'noiseRegion'`, `'noiseRegion_f1'`, `'noiseFrac'`, `'threshold'` | 🟢 Auto | 2D スペクトルの SNR 推定。コーナーノイズ方式。`proc.snr_noise_region` に F1 フィールド追加 |
| `estimateT2starFid` | `t2star = nmr.processing.estimateT2starFid(nmrData, ...)` | `'peakPpm'`, `'noiseFrac'` (0.1), `'snrThreshold'` (3.0) | 🟡 Preset | FID 時間域 log-linear 回帰で T2* 推定。Toolbox 不要 |
| `optimizeMatchedLbScale` | `result = nmr.processing.optimizeMatchedLbScale(nmrData, ...)` | `'lwPenaltyWeight'` (0.5), `'lwRefHz'` (2.5), `'lbCandidates'` | 🟡 Preset | matched filter LB 自動最適化。乗算ペナルティ式。`'firstPointCorr'` は指定時だけ `doFFT` に渡す |

### qNMR

| 関数 | シグネチャ | 主要オプション | 自動化 | 概要 |
|---|---|---|:---:|---|
| `integrate` | `nmrData = nmr.processing.integrate(nmrData, regions, ...)` | `'method'` (`'simpson'`/`'trapz'`), `'baselineCorr'`, `'nH'`, `'label'`, `'sensitivity'` (false) | 🔵 Manual | ppm 領域積分。既定は trapz、Simpson 則も選択可能。`quant.regions` に格納 |
| `quantify` | `nmrData = nmr.processing.quantify(nmrData, reference, targets, ...)` | `'scaleFactor'` (1.0), `'u_mass_mg'` (0.1), `'u_mass_ref_mg'`, `'u_purity_ref'`, `'u_mw_ref_rel'`, `'u_mw_x_rel'`, `'u_integral_rel'`, `'k_coverage'` (2.0) | 🔵 Manual | 内部標準法 qNMR。相対不確かさの各寄与を二乗和の平方根で合成し、包含係数を適用。`quant.results` + `quant.reference` 設定 |
| `validateQuant` | `nmrData = nmr.processing.validateQuant(nmrData, ...)` | `'d1'`, `'t1max'`, `'Integrals'` (n×M), `'temp'` (K), `'snr'` | 🔵 Manual | qNMR 条件検証 (信号機ロジック) |

### DEPT 分類・帰属

| 関数 | シグネチャ | 主要オプション | 自動化 | 概要 |
|---|---|---|:---:|---|
| `classifyDeptMultiplicity` | `result = nmr.processing.classifyDeptMultiplicity(dept45, dept90, dept135, ...)` | `'MinHeight'` (0.02), `'PpmTol'` (0.1) | 🔵 Manual | DEPT-45/90/135 三点測定から CH/CH₂/CH₃ を分類。sin^n 則。戻り値は struct array (`.ppm`, `.multiplicity`, `.intensity_*`) |
| `editHsqcWithDept` | `nmrData = nmr.processing.editHsqcWithDept(nmrData, deptResult, ...)` | `'PpmTol'` (0.1) | 🔵 Manual | DEPT 分類結果を HSQC correlations に付与。`correlations(k).multiplicity` 設定 |
| `addAssignment` | `nmrData = nmr.processing.addAssignment(nmrData, peak_id, atom_label, ...)` | `'Source'` (`'manual'`), `'Notes'` (`''`) | 🔵 Manual | `nmrData.assignments` に帰属エントリを追記 |

---

## nmr.visualization — 可視化

描画関数は下表の `Parent` と `Visible` を受け付けるが、`plotQNMR` は `Visible` のみ、`exportFigure` はどちらも受け付けない。`plotContour2D` の Parent は figure または UIAxes で、UIAxes 時は射影と対話機能を省略する。

| 関数 | シグネチャ | 主要オプション | 概要 |
|---|---|---|---|
| `plotSpectrum1D` | `ax = nmr.visualization.plotSpectrum1D(nmrData, ...)` | `'XLim'`, `'Title'`, `'PeakAnnot'` (auto), `'PeakAnnotMaxN'` (10), `'PeakAnnotMinSpacing'` (0.05), `'YLimFraction'`, `'YLimExcludeRegions'`, `'Style'`, `'Parent'`, `'Visible'` | 1D スペクトル描画。XDir=reverse |
| `plotFid` | `ax = nmr.visualization.plotFid(nmrData, ...)` | `'Part'` (`'real'`/`'imag'`/`'abs'`/`'both'`), `'Title'`, `'Parent'`, `'Visible'` | FID タイムドメイン描画 |
| `overlaySpectra` | `ax = nmr.visualization.overlaySpectra(nmrDataArray, ...)` | `'Labels'`, `'Colors'`, `'Normalize'`, `'XLim'`, `'NormExclude'`, `'YLimFraction'`, `'Parent'`, `'Visible'`, `'Title'` | 複数スペクトル重ね描き |
| `plotContour2D` | `axC = nmr.visualization.plotContour2D(nmrData, ...)`<br>`[axC, hFig] = nmr.visualization.plotContour2D(nmrData, ...)` | `'Parent'` (figure or UIAxes), `'Mode'` (`'abs'`/`'real'`), `'Base'`, `'Factor'`, `'NLevels'` (16), `'ColorMode'` (`'standard'`/`'cbf'`/`'publication'`), `'ShowNeg'` (true), `'Interactive'` (true), `'Style'` (`'default'`/`'publication'`), `'Visible'` | 2D 等高線プロット + F1/F2 射影。UIAxes 渡し時は射影と対話機能を省略 |
| `plotQNMR` | `fig = nmr.visualization.plotQNMR(nmrData, ...)` | `'Visible'`, `'Title'`, `'ShowIntCurve'` (true), `'ShowStatus'` (true) | qNMR 積分検証図 |
| `plotDOSY` | `[fig, ax] = nmr.visualization.plotDOSY(nmrData, ...)` | `'DRange'`, `'nLogD'` (256), `'SigmaLogD'` (0.05), `'Parent'`, `'Visible'`, `'Title'`, `'Colormap'` (`'hot'`) | 2D DOSY マップ (ppm × log D)。`signalMask` が真、D が有限正、I0 が正の点のみ Gaussian ストライプを描画。`nmrData.dosy.D`、`dosy.I0`、`dosy.signalMask`、`nmrData.spec.ppm` 必須 |
| `exportFigure` | `outPath = nmr.visualization.exportFigure(figOrAx, outPath, ...)` | `'Format'` (`'png'`/`'pdf'`/`'csv'`), `'DPI'` (300) | PNG/PDF/CSV エクスポート |

---

## nmr.ml — 多変量解析

`toTable`/`buildFeatureMatrix` は nmrData 不変の純粋変換関数。

| 関数 | シグネチャ | 主要オプション | 概要 |
|---|---|---|---|
| `toTable` | `T = nmr.ml.toTable(nmrDataArray, ...)` | `'PpmRange'`, `'NPts'` (1024), `'UseReal'` (true), `'Normalize'`, `'IncludeMeta'` | nmrData 配列 → 補間 MATLAB table。列 `f0001`〜`fN` |
| `buildFeatureMatrix` | `T = nmr.ml.buildFeatureMatrix(nmrDataArray, ...)` | `'BinWidth'` (0.005), `'BinMethod'` (`'sum'`), `'Normalize'` (`'pqn'`), `'ExcludeRegions'`, `'PpmRange'`, `'UseReal'` (true), `'IncludeMeta'` (true) | ビニング特徴量行列 + PQN 正規化。列 `b0001`〜`bN` |
| `runPCA` | `result = nmr.ml.runPCA(T, ...)` | `'NumComponents'` (min(N-1, nFeatures)), `'Scale'` (`'center'`), `'Algorithm'` (`'svd'`) | 主成分分析。`result.score`/`coeff`/`explained` |
| `runPLSDA` | `result = nmr.ml.runPLSDA(T, labels, ...)` | `'NumComponents'` (min(N-1, nFeatures, 10)), `'CVFolds'` (0), `'Scale'` (`'center'`) | PLS-DA 判別分析。VIP スコアを計算。交差検証は任意で CVFolds ≥ 2 のとき実行 |
| `attachMl` | `nmrData = nmr.ml.attachMl(nmrData, mlData)` | | ML 結果を `nmrData.ml` に格納 |

---

## nmr.relax — 緩和解析

| 関数 | シグネチャ | 主要オプション | 概要 |
|---|---|---|---|
| `fitRelaxation` | `result = nmr.relax.fitRelaxation(delays, intensities, experiment, ...)` | experiment: `'T1_IR'`/`'T1_SR'`/`'T2_CPMG'`/`'T2_biexp'`, `'MaxIter'` (1000), `'TolFun'` (1e-9), `'TolX'` (1e-9), `'Robust'` (`'off'`) | T1/T2 緩和フィッティング。二指数モデルを含む指定モデルをフィットし、比較に利用できる AIC/BIC を返す |
| `plotRelaxation` | `fig = nmr.relax.plotRelaxation(result, ...)` | `'Parent'`, `'Visible'` | フィッティングカーブ可視化。T2\_biexp 成分分解表示対応 |
| `attachRelax` | `nmrData = nmr.relax.attachRelax(nmrData, relaxResult)` | | 緩和結果を `nmrData.relax` に格納 |
| `computeDosyB` | `bValues = nmr.relax.computeDosyB(nmrData)` | | Stejskal-Tanner b-ファクター計算。`b = (γδg)²(Δ-δ/3)`。`raw.grad`/`params.dosy_delta`/`params.dosy_Delta`/`params.nucleus` を使用 |
| `fitDOSY` | `result = nmr.relax.fitDOSY(bValues, specMatrix, ...)` | `'MinSNR'` (3.0), `'MaxIter'` (1000), `'TolFun'` (1e-9), `'TolX'` (1e-9) | 単一指数 DOSY フィッティング `I(b)=I₀·exp(-bD)`。ppm 点ごと独立 fit()。Curve Fitting Toolbox 必須 |
| `attachDosy` | `nmrData = nmr.relax.attachDosy(nmrData, result)` | | DOSY フィット結果を `nmrData.dosy` に格納 |

---

## nmr.util — ユーティリティ

| 関数 | シグネチャ | 概要 |
|---|---|---|
| `calcAxes` | `nmrData = nmr.util.calcAxes(nmrData)` | ppm/Hz 軸を `bf`/`sw_hz`/`npts`/`ref_ppm` から冪等再計算。2D `_f1` 軸も対応 |
| `detectVendor` | `vendor = nmr.util.detectVendor(dataPath)` | ファイル/フォルダ構造から Varian/Bruker/JEOL/JCAMP-DX/nmrML を自動判定 |
| `isVerified2D` | `tf = nmr.util.isVerified2D(nmrData)` | 2D 実験タイプが全ベンダー検証済みか判定。`raw.dim ~= 2` / `info.experiment` 未定義・空は `false` (フェイルセーフ)。互換性マトリクスの全ベンダー ✅ 行のみ `true`。App GUI の gray-out 判定に使用 |
| `nucleusTable` | `classdef nmr.util.nucleusTable` | 核種定数 (10 核種)。static メソッドは `get`/`isKnown`/`inferBf`/`isPpmInRange`/`list`。`get` は `nucleus`、`gamma_rel`、`ppm_min`、`ppm_max` を返す |
| `log` | `classdef nmr.util.log` | ログユーティリティ。`.info`/`.warn`/`.err`/`.debug`/`.print`/`.progress` (static) |
| `printMeta` | `nmr.util.printMeta(nmrData)` | nmrData メタデータ一覧をコンソール表示。ベンダー・核種・BF・SW・Npts・溶媒・処理状態・SNR。2D 時は F1 パラメータも表示 |

---

## nmr.pipeline — オーケストレーション

| 関数 | シグネチャ | 主要オプション | 概要 |
|---|---|---|---|
| `makeRunDir` | `runDir = nmr.pipeline.makeRunDir(...)` | `'Prefix'`, `'BaseDir'` | タイムスタンプ付き実行ディレクトリを作成（既定 `result/runs/<ts>/`、`BaseDir` で変更可能）。既存ならそのパスを返す |
| `runReproduction` | `report = nmr.pipeline.runReproduction(...)` | `'OutputDir'` (空: reproduction 接尾辞付き実行ディレクトリ), `'Headless'` (false) | 再現検証。Varian・Bruker・JEOL の 1H と 13C、Bruker・JEOL の COSY と HSQC |

---

## アーキテクチャノート

- **パッケージ呼び出し**: `addpath('src')` 後に `nmr.io.loadVarian(path)` の形式
- **nmrData 不変関数**: `toTable`, `buildFeatureMatrix`, `runPCA`, `runPLSDA`, `fitRelaxation` は nmrData を変更しない
- **attach パターン**: `attachMl`/`attachRelax`/`attachDosy` で明示的にサブ構造体を格納
- **Name-Value**: 全関数が MATLAB `inputParser` で Name-Value オプションを受け付け
- **複素数保持**: `spec.data` は常に complex。`real()` は描画/エクスポート時のみ
