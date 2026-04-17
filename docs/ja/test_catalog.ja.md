# テストカタログ — AnyNMR

> 🇬🇧 [English](../test_catalog.md)

> **50 テストクラス** (`tests/unit/` 配下)。  
> 合計: **1,470 PASS / 0 FAIL** (`TestReproduction` 除く)。  
> `TestReproduction`: **15 件** (実データを使用したフルパイプライン統合テスト)。  
> 全体: **1,485 件**。
>
> 実行コマンド → [CLAUDE.md](../../CLAUDE.md) / [quickstart.md](../quickstart.md)

---

## 実行コマンド

```matlab
% クイック確認 (~5 分) — 単体関数変更後の日常使用
addpath(genpath("src"));
suite  = testsuite("tests/unit");
suite  = suite(~contains({suite.Name}, "Reproduction"));
runner = matlab.unittest.TestRunner.withNoPlugins;
results = runner.run(suite);
fprintf("RESULT: %d PASS / %d FAIL / %d Total\n", ...
    sum([results.Passed]), sum([results.Failed]), numel(results));

% 全件確認 (~15 分) — パーサー・処理関数変更後
addpath(genpath("src"));
results = run(testsuite("tests/unit"));
fprintf("RESULT: %d PASS / %d FAIL / %d Total\n", ...
    sum([results.Passed]), sum([results.Failed]), numel(results));
```

---

## テストクラス一覧 — nmr.io

| クラス | テスト対象関数 | カテゴリ | 内容 |
|---|---|---|---|
| `TestLoadBruker` | `nmr.io.loadBruker` | パーサー / 1D | Bruker 1D: パラメータ、FID 構造、GRPDLY 補正、核種検出 |
| `TestLoadBruker2D` | `nmr.io.loadBruker` | パーサー / 2D | Bruker 2D: ser、acqu2s、FnMODE 検出、F1 パラメータ |
| `TestLoadBrukerDOSY` | `nmr.io.loadBruker` | パーサー / DOSY | DOSY 疑似 2D: `raw.grad`、`params.dosy_delta/Delta`、difflist/vdlist |
| `TestLoadVarian` | `nmr.io.loadVarian` | パーサー / 1D | Varian 1D: procpar パース、dtype 判定、multi-block 平均化；**³¹P 核種正規化** (P31→'31P')、bf/sw_hz/npts 値検証、int32 複素型チェック (NUC-A5、7 件) |
| `TestLoadVarian2D` | `nmr.io.loadVarian` | パーサー / 2D | Varian 2D: HSQC/COSY/¹⁵N-HSQC、F1 核種自動判定 |
| `TestLoadVarianDOSY` | `nmr.io.loadVarian` | パーサー / DOSY | DOSY 配列: `gzlvl1`、DAC→T/m 変換、gt1/del |
| `TestLoadJeol` | `nmr.io.loadJeol` | パーサー / 1D | JEOL JDF 1D: ヘッダパース、エンディアン検出、核種正規化 |
| `TestLoadJeol2D` | `nmr.io.loadJeol` | パーサー / 2D | JEOL JDF 2D: F1/F2 パラメータ、FnMODE |
| `TestLoadJeolArrayed` | `nmr.io.loadJeol` | パーサー / 配列 | 旧 Delta 配列 FID: multi-block 複素行列、dim=1 + nblocks |
| `TestLoadJcampDx` | `nmr.io.loadJcampDx` | パーサー / JCAMP | AFFN、ASDF (SQZ/DIF/DUP)、NTuples FID/スペクトル (JDX-7) |
| `TestLoadNmrMl` | `nmr.io.loadNmrMl` | パーサー / nmrML | Complex128/64 base64 デコード、nmrCV マッピング |
| `TestExportJson` | `nmr.io.exportJson` | エクスポート | params/info/proc/peaks/quant; correlations; NaN サニタイズ |
| `TestExportJcampdx` | `nmr.io.exportJcampdx` | エクスポート | JCAMP-DX 5.01 AFFN; FID/スペクトルのラウンドトリップ |
| `TestExportNmrMl` | `nmr.io.exportNmrMl` | エクスポート | nmrML 1.0 XML; Complex128 base64 ラウンドトリップ |
| `TestValidateNmrData` | `nmr.io.validateNmrData` | 検証 | 必須フィールド、型、DOSY/2D/スペクトル入力免除、assignments 検証 |

---

## テストクラス一覧 — nmr.processing

| クラス | テスト対象関数 | カテゴリ | 内容 |
|---|---|---|---|
| `TestProcessing` | `doFFT`, `autoPhase`, `correctPhase`, `correctBaseline`, `pickPeaks`, `zeroFill`, `setReference`, `estimateSNR`, `integrate` | 処理 / コア | コアパイプラインの各ステップの包括的な単体テスト |
| `TestApplyPreset` | `nmr.processing.applyPreset` | 処理 / プリセット | 全 7 プリセット: パイプライン実行、SkipPreFFT/SkipPhase オプション |
| `TestAutoPhaseF1` | `nmr.processing.autoPhaseF1`, `correctPhaseF1` | 処理 / 位相 2D | 2D F1 位相補正、`proc.phase_quality_f1`、ADR-024 |
| `TestDoFFT2D` | `nmr.processing.doFFT2D` | 処理 / FFT 2D | 全 FnMODE: States、TPPI、States-TPPI、Echo-AntiEcho、QF |
| `TestCalibrateReference` | `nmr.processing.calibrateReference` | 処理 / 参照 | 溶媒残留ピーク検出と ppm 校正 |
| `TestFitPeaks` | `nmr.processing.fitPeaks` | 処理 / フィッティング | Lorentzian/Voigt、重なりピーク、T2* 出力、ADR-022 |
| `TestDetectCorrelations` | `nmr.processing.detectCorrelations` | 処理 / 2D | クロスピーク検出、6 必須フィールド、semantic_tag、ADR-023 |
| `TestEstimateSNR` | `nmr.processing.estimateSNR` | 処理 / SNR | ASTM E386-90、ノイズ領域、`proc.snr`/`proc.snr_noise_region` |
| `TestEstimateSNR2D` | `nmr.processing.estimateSNR2D` | 処理 / SNR 2D | コーナーノイズ法、`proc.snr_noise_region` の F1 フィールド |
| `TestEstimateT2starFid` | `nmr.processing.estimateT2starFid` | 処理 / T2* | FID log-linear 回帰、Toolbox 不要 |
| `TestIntegrate` | `nmr.processing.integrate` | 処理 / qNMR | Simpson/trapz 積分、`quant.regions` への格納 |
| `TestQuantify` | `nmr.processing.quantify`, `validateQuant` | 処理 / qNMR | 内部標準法定量、GUM 不確かさ、ICH Q2、ADR-014/015 |
| `TestClassifyDeptMultiplicity` | `nmr.processing.classifyDeptMultiplicity` | 処理 / DEPT | DEPT-45/90/135 から CH/CH₂/CH₃ 分類、sin^n 則 |
| `TestEditHsqcWithDept` | `nmr.processing.editHsqcWithDept` | 処理 / DEPT | DEPT→HSQC 多重度アノテーション、`correlations.multiplicity` |
| `TestAddAssignment` | `nmr.processing.addAssignment` | 処理 / 帰属 | 構造体配列の累積、必須フィールド、ADR-027 |

---

## テストクラス一覧 — nmr.visualization

| クラス | テスト対象関数 | カテゴリ | 内容 |
|---|---|---|---|
| `TestVisualization` | `plotSpectrum1D`, `plotFid`, `overlaySpectra`, `plotQNMR`, `exportFigure` | 可視化 | ハンドル返値、XDir、正規化、エクスポート形式 |
| `TestPlotContour2D` | `nmr.visualization.plotContour2D` | 可視化 / 2D | 等高線レベル、射影、ハンドル返値 |
| `TestPlotDOSY` | `nmr.visualization.plotDOSY` | 可視化 / DOSY | Gaussian ストライプマップ、DRange/nLogD/カラーマップ、ADR-030 |

---

## テストクラス一覧 — nmr.ml

| クラス | テスト対象関数 | カテゴリ | 内容 |
|---|---|---|---|
| `TestToTable` | `nmr.ml.toTable` | ML / 特徴量抽出 | テーブル列、補間、正規化、メタ列 |
| `TestBuildFeatureMatrix` | `nmr.ml.buildFeatureMatrix` | ML / 特徴量抽出 | ビニング、PQN 正規化、除外領域、ADR-017 |
| `TestRunPCA` | `nmr.ml.runPCA` | ML / PCA | スコア、ローディング、寄与率、直交性 (ADR-018) |
| `TestRunPLSDA` | `nmr.ml.runPLSDA` | ML / PLS-DA | VIP スコア、交差検証、分類精度 (ADR-018) |
| `TestAttachMl` | `nmr.ml.attachMl` | ML / 構造体 | `nmrData.ml` フィールド整合性 (ADR-020) |

---

## テストクラス一覧 — nmr.relax

| クラス | テスト対象関数 | カテゴリ | 内容 |
|---|---|---|---|
| `TestFitRelaxation` | `nmr.relax.fitRelaxation` | 緩和 | T1_IR/SR、T2_SE/CPMG、T2_biexp、AIC/BIC モデル選択 (ADR-019/028) |
| `TestAttachRelax` | `nmr.relax.attachRelax` | 緩和 / 構造体 | `nmrData.relax` フィールド整合性 (ADR-020) |
| `TestComputeDosyB` | `nmr.relax.computeDosyB` | DOSY | Stejskal-Tanner b ファクター式、核種 γ、単位整合性 (ADR-030) |
| `TestFitDOSY` | `nmr.relax.fitDOSY` | DOSY | 単一指数フィット、MinSNR マスク、収束フラグ、CI 範囲 (ADR-030) |
| `TestAttachDosy` | `nmr.relax.attachDosy` | DOSY / 構造体 | `nmrData.dosy` フィールド整合性 (ADR-030) |

---

## テストクラス一覧 — nmr.util

| クラス | テスト対象関数 | カテゴリ | 内容 |
|---|---|---|---|
| `TestCalcAxes` | `nmr.util.calcAxes` | ユーティリティ | 冪等 ppm/Hz 再計算、1D/2D、ref_ppm シフト、ADR-001 |
| `TestDetectVendor` | `nmr.util.detectVendor` | ユーティリティ | パス/ファイル名から Bruker/Varian/JEOL/JCAMP-DX 判定 |
| `TestNucleusTable` | `nmr.util.nucleusTable` | ユーティリティ | 10 核種: gamma_rel、ppm_range、inferBf、isPpmInRange |
| `TestPrintMeta` | `nmr.util.printMeta` | ユーティリティ | 出力形式、1D/2D フィールド、SNR 表示 |

---

## テストクラス一覧 — nmr.pipeline

| クラス | テスト対象関数 | カテゴリ | 内容 |
|---|---|---|---|
| `TestMakeRunDir` | `nmr.pipeline.makeRunDir` | パイプライン | タイムスタンプ付きディレクトリ作成、Prefix/BaseDir オプション、冪等性 |

---

## テストクラス一覧 — 横断的

| クラス | スコープ | カテゴリ | 内容 |
|---|---|---|---|
| `TestNmrDataConvention` | ADR 命名規約、構造体フィールド規則 | 規約 | ADR-005 禁止パターン grep；ADR-023 correlations フィールド/型/値域；ADR-027 assignments；`info.sample_id` |
| `TestReproduction` | `nmr.pipeline.runReproduction` | 統合 | **15 件** — 10 参照ケースのフルパイプライン再現検証 (5 ベンダー × 1H/¹³C/2D)。約 10 分。実データ必須。 |

---

## カバレッジサマリー

| パッケージ | テストクラス数 | カバレッジの焦点 |
|---|:---:|---|
| `nmr.io` | 15 | 全 5 パーサー (1D/2D/DOSY) + 3 エクスポーター + validateNmrData |
| `nmr.processing` | 15 | 完全パイプライン: FFT、位相 (1D/2D)、ベースライン、ピーク、qNMR、DEPT、帰属 |
| `nmr.visualization` | 3 | 全 7 可視化関数 |
| `nmr.ml` | 5 | 特徴量抽出 + PCA/PLS-DA + アタッチ |
| `nmr.relax` | 5 | T1/T2 フィッティング + DOSY + アタッチ |
| `nmr.util` | 4 | 軸計算、ベンダー判定、核種テーブル、printMeta |
| `nmr.pipeline` | 1 | makeRunDir |
| 横断的 | 2 | 規約チェック + 統合 (Reproduction) |
| **合計** | **50** | **1,435 件 (1,420 単体 + 15 統合)** |

---

## テストデータポリシー

単体テストは**合成データのみ**を使用し、外部 NMR ファイルなしで実行可能。  
`TestReproduction` は `data/` 配下の実 NMR データが必要であり、クイック確認モードからは除外される。  
スモークテスト (`tests/smoke/`) も実データが必要で、上記の件数には含まれない。
