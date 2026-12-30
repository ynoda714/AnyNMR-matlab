[← README](README.ja.md) | 🇬🇧 [English](../test_catalog.md)

# テストカタログ — AnyNMR

> `tests/unit/` に **69 テストクラス**、**1,679 件**があります。
> 内訳は単体テスト 1,664 件と、`TestReproduction` の統合テスト 15 件です。
> `data/external/` に実データがある状態で全件を実行すると、**1,679 PASS / 0 FAIL / 0 Incomplete** です。
> 実データのファイルが必要な試験は、ファイルが無ければスキップ (Incomplete) になります。
>
> 実行方法 → [実行コマンド](#実行コマンド)

---

## 実行コマンド

```matlab
addpath("tests");
run_tests           % "quick" (既定): TestReproduction を除く単体テスト (約 5 分)
run_tests("full")   % TestReproduction を含む単体テスト全件 (約 15 分)
```

`run_tests("smoke")` と `run_tests("regression")` は別のグループで、実データが必要です。

---

## テストクラス一覧 — nmr.io

| クラス | テスト対象関数 | カテゴリ | 内容 |
|---|---|---|---|
| `TestLoadBruker` | `nmr.io.loadBruker` | パーサー / 1D | Bruker 1D: パラメータ、FID 構造、GRPDLY 補正、核種検出 |
| `TestLoadBruker2D` | `nmr.io.loadBruker` | パーサー / 2D | Bruker 2D: ser、acqu2s、FnMODE 検出、F1 パラメータ |
| `TestLoadBrukerDOSY` | `nmr.io.loadBruker` | パーサー / DOSY | DOSY 疑似 2D: `raw.grad`、`params.dosy_delta/Delta`、difflist |
| `TestLoadVarian` | `nmr.io.loadVarian` | パーサー / 1D | Varian 1D: procpar パース、dtype 判定、multi-block 平均化；**³¹P 核種正規化** (P31→'31P')、bf/sw_hz/npts 値検証、int32 複素型チェック (7 件) |
| `TestLoadVarian2D` | `nmr.io.loadVarian` | パーサー / 2D | Varian 2D: HSQC/COSY/¹⁵N-HSQC、F1 核種自動判定 |
| `TestLoadVarianDOSY` | `nmr.io.loadVarian` | パーサー / DOSY | DOSY 配列: `gzlvl1`、DAC→T/m 変換、gt1/del |
| `TestLoadJeol` | `nmr.io.loadJeol` | パーサー / 1D | JEOL JDF 1D: ヘッダパース、エンディアン検出、核種正規化 |
| `TestLoadJeol2D` | `nmr.io.loadJeol` | パーサー / 2D | JEOL JDF 2D: F1/F2 パラメータ、FnMODE |
| `TestLoadJeolArrayed` | `nmr.io.loadJeol` | パーサー / 配列 | 旧 Delta 配列 FID: multi-block 複素行列、dim=1 + nblocks |
| `TestLoadJcampDx` | `nmr.io.loadJcampDx` | パーサー / JCAMP | AFFN、ASDF (SQZ/DIF/DUP)、NTuples FID/スペクトル |
| `TestLoadNmrMl` | `nmr.io.loadNmrMl` | パーサー / nmrML | Complex128/64 base64 デコード、nmrCV マッピング |
| `TestExportJson` | `nmr.io.exportJson` | エクスポート | params/info/proc/peaks/quant; correlations; NaN サニタイズ |
| `TestExportJcampdx` | `nmr.io.exportJcampdx` | エクスポート | JCAMP-DX 5.01 AFFN; FID/スペクトルのラウンドトリップ |
| `TestExportNmrMl` | `nmr.io.exportNmrMl` | エクスポート | nmrML 1.0 XML; Complex128 base64 ラウンドトリップ |
| `TestValidateNmrData` | `nmr.io.validateNmrData` | 検証 | 必須フィールド、型、DOSY/2D/スペクトル入力免除、assignments 検証 |
| `TestLoadAuto` | `nmr.io.loadAuto` | 振り分け | 判定できないパスのエラー、JCAMP-DX の通し読み込み |
| `TestLoadJeolAxis` | `nmr.io.loadJeol` | パーサー / 位置 | 1D と 2D の信号の ppm の位置。デジタルフィルタの群遅延。処理済みスペクトル、ビッグエンディアン、短いデータ領域。(complex, complex) の平面を arrayed にしないこと。実データの確認はファイルが無ければスキップ |
| `TestBrokenParameters` | `loadBruker`、`loadVarian` | パーサー / 入力の制限 | 欠けたパラメータを名前で知らせる |
| `TestNusRejected` | `loadBruker`、`loadVarian`、`loadJeol` | パーサー / 入力の制限 | 間引き測定の 2D データを拒否する |
| `TestExportRoundTrip` | `exportJcampdx`、`exportNmrMl` と読み込み | 書き出し | ppm の基準と先頭点の扱いが、書き出して読み戻しても保たれる |

---

## テストクラス一覧 — nmr.processing

| クラス | テスト対象関数 | カテゴリ | 内容 |
|---|---|---|---|
| `TestProcessing` | `applyWindow`, `zeroFill`, `doFFT`, `autoPhase`, `correctPhase`, `correctBaseline`, `pickPeaks`, `setReference`, `estimateSNR`, `optimizeMatchedLbScale` | 処理 / コア | コアパイプラインの各ステップの包括的な単体テスト |
| `TestApplyPreset` | `nmr.processing.applyPreset` | 処理 / プリセット | 全 7 プリセット: パイプライン実行、SkipPreFFT/SkipPhase オプション |
| `TestAutoPhaseF1` | `nmr.processing.autoPhaseF1`, `correctPhaseF1` | 処理 / 位相 2D | 2D F1 位相補正、`proc.phase_quality_f1` |
| `TestDoFFT2D` | `nmr.processing.doFFT2D` | 処理 / FFT 2D | 全 FnMODE: States、TPPI、States-TPPI、Echo-AntiEcho、QF |
| `TestCalibrateReference` | `nmr.processing.calibrateReference` | 処理 / 参照 | 溶媒残留ピーク検出と ppm 校正 |
| `TestFitPeaks` | `nmr.processing.fitPeaks` | 処理 / フィッティング | Lorentzian/Voigt、重なりピーク、T2* 出力 |
| `TestDetectCorrelations` | `nmr.processing.detectCorrelations` | 処理 / 2D | クロスピーク検出、6 必須フィールド、semantic_tag |
| `TestEstimateSNR` | `nmr.processing.estimateSNR` | 処理 / SNR | ASTM E386-90、ノイズ領域、`proc.snr`/`proc.snr_noise_region` |
| `TestEstimateSNR2D` | `nmr.processing.estimateSNR2D` | 処理 / SNR 2D | コーナーノイズ法、`proc.snr_noise_region` の F1 フィールド |
| `TestEstimateT2starFid` | `nmr.processing.estimateT2starFid` | 処理 / T2* | FID log-linear 回帰、Toolbox 不要 |
| `TestProcessingGuards` | `correctBaseline`、`integrate`、`pickPeaks`、`estimateSNR`、`estimateT2starFid` | 処理 / 入力の境界 | 2D の拒否、1 点の積分領域、スペクトルより広い SNIP の窓 |
| `TestIntegrate` | `nmr.processing.integrate` | 処理 / qNMR | Simpson/trapz 積分、`quant.regions` への格納 |
| `TestQuantify` | `nmr.processing.quantify`, `validateQuant` | 処理 / qNMR | 内部標準法定量、GUM 不確かさ、判定の閾値 |
| `TestClassifyDeptMultiplicity` | `nmr.processing.classifyDeptMultiplicity` | 処理 / DEPT | DEPT-45/90/135 から CH/CH₂/CH₃ 分類、sin^n 則 |
| `TestEditHsqcWithDept` | `nmr.processing.editHsqcWithDept` | 処理 / DEPT | DEPT→HSQC 多重度アノテーション、`correlations.multiplicity` |
| `TestAddAssignment` | `nmr.processing.addAssignment` | 処理 / 帰属 | 構造体配列の累積、必須フィールド |
| `TestProcessFid` | `processFid`, `transformFid`, `defaultLineBroadening`, `setPhase` | 処理 / FID パイプライン | 1D・2D サンプル、核種ごとの既定の線幅 |
| `TestPeakPositions2D` | `doFFT2D` | 処理 / 位置 | 2D の信号が両方の軸の正しい位置に出る (Bruker、Varian) |

---

## テストクラス一覧 — nmr.visualization

| クラス | テスト対象関数 | カテゴリ | 内容 |
|---|---|---|---|
| `TestVisualization` | `plotSpectrum1D`, `plotFid`, `overlaySpectra`, `plotQNMR`, `exportFigure`, `nmr.processing.interactivePhase` | 可視化 | ハンドル返値、XDir、正規化、エクスポート形式 |
| `TestPlotContour2D` | `nmr.visualization.plotContour2D` | 可視化 / 2D | 等高線レベル、射影、ハンドル返値 |
| `TestPlotDOSY` | `nmr.visualization.plotDOSY` | 可視化 / DOSY | Gaussian ストライプマップ、DRange/nLogD/カラーマップ |

---

## テストクラス一覧 — nmr.ml

| クラス | テスト対象関数 | カテゴリ | 内容 |
|---|---|---|---|
| `TestToTable` | `nmr.ml.toTable` | ML / 特徴量抽出 | テーブル列、補間、正規化、メタ列 |
| `TestBuildFeatureMatrix` | `nmr.ml.buildFeatureMatrix` | ML / 特徴量抽出 | ビニング、PQN 正規化、除外領域 |
| `TestRunPCA` | `nmr.ml.runPCA` | ML / PCA | スコア、ローディング、寄与率、直交性 |
| `TestRunPLSDA` | `nmr.ml.runPLSDA` | ML / PLS-DA | VIP スコア、交差検証、分類精度 |
| `TestAttachMl` | `nmr.ml.attachMl` | ML / 構造体 | `nmrData.ml` フィールド整合性 |

---

## テストクラス一覧 — nmr.relax

| クラス | テスト対象関数 | カテゴリ | 内容 |
|---|---|---|---|
| `TestFitRelaxation` | `nmr.relax.fitRelaxation` | 緩和 | T1_IR/SR、T2_CPMG、T2_biexp、AIC/BIC モデル選択 |
| `TestAttachRelax` | `nmr.relax.attachRelax` | 緩和 / 構造体 | `nmrData.relax` フィールド整合性 |
| `TestComputeDosyB` | `nmr.relax.computeDosyB` | DOSY | Stejskal-Tanner b ファクター式、核種 γ、単位整合性 |
| `TestFitDOSY` | `nmr.relax.fitDOSY` | DOSY | 単一指数フィット、MinSNR マスク、収束フラグ、CI 範囲 |
| `TestAttachDosy` | `nmr.relax.attachDosy` | DOSY / 構造体 | `nmrData.dosy` フィールド整合性 |

---

## テストクラス一覧 — nmr.util

| クラス | テスト対象関数 | カテゴリ | 内容 |
|---|---|---|---|
| `TestCalcAxes` | `nmr.util.calcAxes` | ユーティリティ | 冪等 ppm/Hz 再計算、1D/2D、ref_ppm シフト |
| `TestDetectVendor` | `nmr.util.detectVendor` | ユーティリティ | パス/ファイル名から Bruker/Varian/JEOL/JCAMP-DX 判定 |
| `TestNucleusTable` | `nmr.util.nucleusTable` | ユーティリティ | 10 核種: gamma_rel、ppm_range、inferBf、isPpmInRange |
| `TestPrintMeta` | `nmr.util.printMeta` | ユーティリティ | 出力形式、1D/2D フィールド、SNR 表示 |
| `TestIsVerified2D` | `nmr.util.isVerified2D` | ユーティリティ | 検証済みと扱う 2D 実験の判定 |

---

## テストクラス一覧 — nmr.pipeline

| クラス | テスト対象関数 | カテゴリ | 内容 |
|---|---|---|---|
| `TestMakeRunDir` | `nmr.pipeline.makeRunDir` | パイプライン | タイムスタンプ付きディレクトリ作成、Prefix/BaseDir オプション、冪等性 |

---

## テストクラス一覧 — nmr.app

| クラス | テスト対象関数 | カテゴリ | 内容 |
|---|---|---|---|
| `TestAppHelpers` | `formatMetadata`, `exportBaseName`, `downsampleForDisplay`, `plotFidRow` | アプリ内部 | アプリの画面は作らない |
| `TestNmrAnalyzerApp` | `NmrAnalyzerApp`、`replayAnalysis` | アプリの動作 | アプリを開き、サンプルデータでコールバックを呼ぶ |

---

## テストクラス一覧 — 横断的

| クラス | スコープ | カテゴリ | 内容 |
|---|---|---|---|
| `TestNmrDataConvention` | 命名規約、構造体フィールド規則 | 規約 | 禁止パターン grep；correlations フィールド/型/値域；assignments；`info.sample_id` |
| `TestReproduction` | `nmr.pipeline.runReproduction` | 統合 | **15 件** — 10 参照ケースのフルパイプライン再現検証 (Bruker / Varian / JEOL × 1H/13C/2D)。約 10 分。実データ必須。 |
| `TestReleaseDrift` | リポジトリのファイル | 整合性 | 対応する版と必要なものがファイル間で一致する |
| `TestSampleData` | `data/sample/` | サンプルデータ | 同梱の合成データが読み込め、設計どおりのピークが出る |
| `TestSmokeFailures` | tests/smoke/ | テストの番人 | 失敗を捕まえたスモークテストもエラーで終わる |
| `TestDocPairs` | 英日の文書 | 文書 | 見出し、表の行数、数値、コードが一致する |
| `TestDocLinks` | 公開文書 | 文書 | リンクとアンカーが存在する。README への戻りと言語切替がある。README からたどれる |
| `TestDocConsistency` | カタログ、リファレンス、テストカタログ | 文書 | 関数名、件数、署名、オプション名、テストクラスがコードと一致する |
| `TestDocExamples` | README とクイックスタート | 文書 | MATLAB のコードが実行できる。Quick Settings が `main_nmr.m` と一致する |
| `TestNetworkTags` | `tests/unit/` | テストの番人 | ネットワークを使うテストには `Network` タグがある |

---

## カバレッジサマリー

| パッケージ | テストクラス数 | カバレッジの焦点 |
|---|:---:|---|
| `nmr.io` | 20 | 全 5 パーサー (1D/2D/DOSY) + loadAuto + 3 エクスポーター + validateNmrData |
| `nmr.processing` | 18 | 完全パイプライン: FFT、位相 (1D/2D)、ベースライン、ピーク、qNMR、DEPT、帰属 |
| `nmr.visualization` | 3 | 全 7 可視化関数 |
| `nmr.ml` | 5 | 特徴量抽出 + PCA/PLS-DA + アタッチ |
| `nmr.relax` | 5 | T1/T2 フィッティング + DOSY + アタッチ |
| `nmr.util` | 5 | 軸計算、ベンダー判定、核種テーブル、printMeta、2D の検証済み一覧 |
| `nmr.pipeline` | 1 | makeRunDir |
| `nmr.app` | 2 | アプリの補助関数と動作 |
| 横断的 | 10 | 規約、版の整合、サンプルデータ、文書、テストの番人、統合 (Reproduction) |
| **合計** | **69** | **1,679 件 (単体 1,664 + 統合 15)** |

---

## テストデータポリシー

単体テストの大半は**合成データ**を作って使い、外部の NMR ファイルは要りません。一部は `data/external/` の実データも
読みます (`TestDetectCorrelations`、`TestLoadBruker2D`、`TestLoadJeol2D`、`TestLoadJeolArrayed`、
`TestReproduction`)。ファイルが無い場合、その確認はスキップされます。
`data/external/` はリポジトリに含まれません。スモークテスト (`tests/smoke/`) は実データが必要で、上記の件数には
含まれません。
