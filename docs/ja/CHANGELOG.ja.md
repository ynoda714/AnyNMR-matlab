[← README](README.ja.md) | 🇬🇧 [English](../../CHANGELOG.md)

# CHANGELOG

AnyNMR のリリース履歴。各バージョンの変更サマリーを記載する。  

## [v2.0.0] — 2026-12-30

対応は MATLAB R2026b のみ。公開関数の改名や削除はありませんが、JEOL データの結果が変わります。**v1.0.0 で処理した JEOL データは処理し直してください**。

### 互換性のない変更
- **MATLAB R2026b のみ。** アプリはプレーンテキスト形式（`.m` + `.xml`）になりました。古いリリースは確認していません。
- **Toolbox**: Signal Processing Toolbox、Curve Fitting Toolbox、Statistics and Machine Learning Toolbox。Python は不要です。
- **警告なしに誤った結果になっていた入力は、エラーにします**: 間引き測定（NUS）の 2D、処理済みの 1D JEOL スペクトル（軸が ppm または Hz）、`correctBaseline`・`integrate`・`pickPeaks`・`estimateSNR` への 2D の入力。

### 修正: JEOL の読み込み（結果が変わります）
- **スペクトル幅**: フィルタを通したデータの ppm 軸の幅が、正しい値の 1/1.25 になっていました。
- **2D と配列データの並び**: データ領域を誤った順で読み、スペクトルがノイズになっていました。
- **ppm の中心**: 2D の両軸と、説明文に中心が無い 1D は、パラメータ表から合わせます。
- **群遅延**: FID からの推定をやめ、デジタルフィルタの項目から計算します。強度、位相、SN 比が変わります。項目が無いファイルはシフトせず、警告します。
- **先頭点**: 群遅延を除いた 2D と配列データは、直接観測の次元の先頭点を半分にしません。ベースラインと、配列データの自動位相の値が変わります。
- **2D を配列データとして読む不具合**: 軸が (complex, complex) の 2D（Bruker から変換した HSQC など）は、2D として読みます。
- ビッグエンディアンのデータ、最終点の番号が 0 のデータ、途中で切れたデータを扱えるようにしました。

### 修正: 処理と解析
- **自動位相**: 群遅延を除いた JEOL データ（¹⁹F を除く）は、`ph0` と `ph1` をピーク位相に当てはめます。`order`・`ph0_init`・`ph1_init`・`method`・`nStart`・`penalty` のいずれかを指定すると、従来の方式になります。
- **反転回復**: 最後（回復後）の列が正、第 1 列が負になります。
- **matched filter の線幅**: 探索でも先頭点を最終の FFT と同じに扱うため、JEOL データで選ばれる倍率が変わることがあります。
- F1 軸の校正は、F1 の投影から行います。
- 1 点だけの積分範囲、幅の広い SNIP の窓、対にならない Echo-AntiEcho の最後の列で、内部エラーにならないようにしました。
- DQF-COSY は、検証済みの 2D 実験に数えません。
- `main_nmr.m` は、2D データでは 1D 専用の処理を飛ばします。

### 修正: 読み込みと書き出し
- **JCAMP-DX / nmrML の往復**: ppm の基準、群遅延、先頭点の設定を保持します。
- **JCAMP-DX の復号**: DUP の回数を誤って復号し、一部のファイルで値が変わっていました。
- nmrML の書き出しは、実在する核種の用語を使います。群遅延を含む nmrML を読むと警告します。
- Bruker / Varian のパラメータが足りないとき、エラーに項目名を出します。

### 修正: アプリ
- ベースライン補正の polynomial 方式が動くようになりました。
- FFT をやり直すと位相の操作部を初期化し、1D では出力タブをロックします。位相を変えても、ベースライン補正とピークは残ります。
- 読み込みに失敗したら前のデータを消します。タイトルや軸の見た目が次の表示に残らないようにしました。

### 追加と変更
- 合成した 1D と COSY のサンプルデータを `data/sample/` に同梱しました。
- アプリ内の処理を `src/+nmr/` に移しました（`nmr.processing` の `processFid`・`transformFid`・`defaultLineBroadening`・`setPhase`）。試作の `scripts/nmrAppProto.m` は削除しました。
- 文書を作り直しました。英語は `docs/`、日本語は `docs/ja/` で、コードと照合しています。開発用の内部ファイルは公開しません。
- **アプリの `.mlapp` 版**: `mlapp/NmrAnalyzerApp.mlapp` は、同じアプリを `.mlapp` 形式で保存したものです。先に `src` をパスに追加し、`mlapp` フォルダのファイルを開きます。

### 既知の制限
- [対応表](compatibility_matrix.ja.md) を参照してください。Bruker から変換した `.jdf` は、ppm の中心が誤り、左右が反転して見えることがあります。

### テスト状態
- 1,679 tests (1,664 unit + 15 integration)

---

## [v1.0.0] — 2026-04-17

### 🎉 初回公開リリース

これまで v0.3〜v0.15 で段階的に構築した機能群を v1.0.0 として安定化し、
GitHub 公開リポジトリ https://github.com/ynoda714/AnyNMR-matlab に初回同期する。

- v0.16 はスキップ（初回公開タイミングに合わせ v1.0.0 へ統合）
- 公開 API (`nmr.io.*` / `nmr.processing.*` / `nmr.visualization.*` / `nmrData` 構造体) を SemVer 安定対象とする
  - 破壊的変更: v2.0.0 以降
  - 機能追加: v1.x.0
  - バグ修正: v1.0.x

### v0.15.0 以降 (作業中バージョン) での主な変更
- **修正**: `loadJeol` の `isOldFormat` 判定に `x_points_u32 > 0` 条件追加 (indanone_hsqc_std-1.jdf 読込可能化)
- **バッチ検証**: SDBS の処理済みスペクトル JDF をスキップするようにした
- **バッチ検証**: `run_batch_validation.m` に `force_rerun` オプション追加、`docs/quickstart.md` に使用例追記
- **公開リポ整備**: `README.md` / `CONTRIBUTING.md` / `.github/ISSUE_TEMPLATE/` / `sync_to_public.ps1` 刷新、`docs/en/` 英訳一括更新

### テスト状態
- 1,485 PASS / 0 FAIL (1,470 unit + 15 integration; + 17 Incomplete)

---

## [v0.15.0] — 2026-04-16

### App Designer GUI 完成 (NmrAnalyzerApp.mlapp)
- **5 タブ全コールバック実装**: Load / FID / Spectrum-Phase / Baseline / Peaks-Export の全コールバックを移植。`nmrAppProto.m` で UX・2D 動作を事前検証してから mlapp に移植する開発フローを確立
- **2D 対応完成**: `doFFT2D` 分岐・コンタープロット表示・表示ダウンサンプリング（最大 4096×256 点）。`app.nmrData` はフル解像度を保持
- **バグ修正 4 件**: 2D で横縞表示（doFFT 固定）・Export 後にタブが Baseline へ戻る・タブ切替が数秒かかる・FID タブへ戻ると軸が ppm のまま残る
- **2D gray-out / Tooltip**: `apply2DGrayOut` で ph0/ph1 スライダー・Auto Phase・Apply Baseline・Pick Peaks を無効化。全 `Enable='off'` 箇所に Tooltip 設定
- **LbSlider ライブプレビュー**: 1D のみ（2D は `dim~=1` ガードでスキップ）
- **規約準拠**: AutoPhase → スライダー反映、データ未ロード時ガード、ズーム保持、renderSpectrum dispatch、ロード後リセット、2D FID 第 1 スキャン表示、Tooltip
- **Unit テスト**: 1,429 PASS / 0 FAIL（v0.14.0 から変化なし、GUI コールバックは手動 UX 検証）

---

## [v0.14.0] — 2026-04-07

### UX 検証・互換性マトリクス・ドキュメント整備
- **利用シナリオ 12 件を検証**: 数値精度・実データ実行・テスト品質・可視化確認の 4 段階を全シナリオで完走
- **バグ修正**: JEOL の FID 符号反転・x_offset 未適用・decimation_rate=0 の grpdly 誤設定・readAcqusArray 先読み・ASDF デコーダ 4 件・ref_ppm_f1 3ch 誤参照・F1 軸ラベル非表示・runPCA explained トランケート漏れ・overlaySpectra 水スパイク正規化
- **新関数 `applyPreset`**: 7 プリセット (standard_1H/water_suppressed_1H/standard_13C/high_res_1H/standard_19F/2D_homonuclear/2D_heteronuclear) で処理パイプラインを 1 行実行
- **横断バッチ検証**: 365 件実行、ERROR 0
- **英語ドキュメント整備**: `docs/en/` に algorithm_guide (1,571 行)・function_reference・quickstart・compatibility_matrix・function_catalog・test_catalog ほか 9 ファイル新規作成。`docs/ja/` に日本語版 3 件
- **Example スクリプト 8 件**: `scripts/examples/S04〜S12.m`
- **テスト**: Unit 1,299 (v0.13.0) → **1,407 PASS / 0 FAIL** (+108 件、Reproduction 除く)

---

## [v0.13.0] — 2026-04-04

### DOSY 解析 完全実装
- **`loadBruker` DOSY 対応**: `difflist`/`vdlist` 自動検出 → `raw.grad` (T/m)・`params.dosy_delta`/`dosy_Delta` 設定。pseudo-2D 設定 + ブロック加算無効化
- **`loadVarian` DOSY 対応**: `procpar` の `gzlvl1` 配列検出 → `raw.grad` (DAC → G/cm → T/m)。`gt1`/`del` から δ/Δ 設定
- **`loadJeol` DOSY 対応**: 64-byte param ブロックから DOSY 実験タイプ識別。companion ファイル優先 → `GRAD_AMP` 線形ランプ → 未設定の 3 段フォールバック。非 DOSY データへの無干渉確認
- **`plotDOSY` 新設**: Gaussian ストライプ投影による 2D DOSY マップ可視化 (log₁₀D 軸)。`DRange`/`nLogD`/`SigmaLogD`/`Colormap` オプション対応
- **実データ検証 9 件**: Bruker 8 件 + Varian 1 件を登録。Smoke テストが各 1 件で PASS
- **新規関数 1 件**・**パーサー拡張 3 件**。Unit テスト +120 件 (1179 → **1,299 PASS / 0 FAIL**)

---

## [v0.12.0] — 2026-04-03

### JEOL Arrayed Data 読込完了 (旧 Delta フォーマット)
- **旧 Delta JDF 自動判定**: `y_offset` (MHz BF)・`y_freq` (kHz SW)・`x_points` (arrayed FID 数) を持つ旧フォーマットを自動検出。`Bruker_Tir-1.jdf` (T1 Inversion Recovery, 8 FID × 12029 点) で動作確認
- **`buildJeolArrayed` 追加**: nF1 × nF2 float64 ブロックを `raw.fid = (nF2 × nF1)` 複素行列として返す。`raw.dim=1`・`raw.nblocks=nF1`
- **`validateNmrData` 拡張**: `dim=1` の場合、`fid` 列数が 1 または nblocks のいずれかを許容 (Varian averaged, JEOL arrayed 両対応)
- **ユニットテスト `TestLoadJeolArrayed.m` 新設** (12 件): 実データ不在時は graceful skip。`raw.time` 形状・`params.nblocks`/`raw.nblocks` 一致も検証

### JCAMP-DX NTUPLES 読込完了
- **スモークテスト追加**: TESTNTUP.DX (ISAS 公式テストデータ) を IUPAC テストスイートに追加 → 8/8 PASS
- **ユニットテスト +6 件** (TestLoadJcampDx 25→31 件): NTuple FID 基本・複素数・FACTOR スケーリング・NTuple SPECTRUM 複素 spec.data + Iページ省略フォールバック・R/Iページ逆順識別。既存テストの数値的検証も強化
- **ドキュメント更新**: `function_reference.md` の "2D NTUPLES ❌" を NTUPLES FID/SPECTRUM ✅ に訂正。`algorithm_guide.md` に NTUPLES デコードアルゴリズム記述追加

### DOSY 解析スキャフォールド (先行実装)
- **設計確定**: Stejskal-Tanner 単一指数フィット設計確定。`fitDOSY`/`computeDosyB`/`attachDosy`/`plotDOSY` インターフェース・`nmrData.dosy.*` フィールド定義
- **コアロジック実装**: `fitDOSY`/`computeDosyB`/`attachDosy` 実装。Unit テスト 49 件全 PASS
- **合成データジェネレータ**: `generateSyntheticDosyData.m` 作成 (2 成分 Stejskal-Tanner スペクトルマトリックス)

---

## [v0.11.0] — 2026-04-03

### ¹⁵N 実データ検証
- **Bruker 3件 + Varian 1件 全 PASS**: BMRB タイムドメイン HSQC (600/600/900 MHz + 800 MHz)
- **`loadVarian` F1 核種判定修正**: `dn2`/`dfrq2` による ¹⁵N 周波数比検出ロジック追加
- **Smoke テスト** `test_load_15n_smoke.m` 新設 (4 件)。Unit テスト `TestLoadVarian2D` に `test15NF1Detection` / `test15NNotFalsePositive` 追加

### 拡張: 多指数緩和フィッティング + エクスポート双方向化
- **`fitRelaxation` 拡張**: T2\_biexp 実験タイプ追加、AIC/BIC 全モデル出力、二指数初期値推定
- **`exportJcampdx` 新設**: JCAMP-DX 5.01 AFFN エクスポート (FID/Spectrum)
- **`exportNmrMl` 新設**: nmrML 1.0 XML エクスポート (Complex128 base64)
- **テスト**: `TestFitRelaxation` +30 / `TestExportJcampdx` +12 / `TestExportNmrMl` +14

---

## [v0.10.0] — 2026-04-02

### `correlations` → JSON エクスポート対応
- **`exportJson` 拡張**: `nmrData.correlations` フィールドを JSON 出力に追加。存在・非空の場合のみ export。`multiplicity` 任意フィールドも `sanitiseForJson` 経由で数値サニタイズ適用
- **`TestExportJson.m` 補強** (+7 テスト, 26 → **33 件**): correlations 存在/不在/空配列/複数エントリ/multiplicity 設定・未設定/NaN サニタイズ

### `assignments` 手動入力 UX / `validateNmrData` 拡張
- **`addAssignment` 新設** (`nmr.processing.addAssignment`): `peak_id` + `atom_label` 必須、`Source`/`Notes` 名前付き引数 (デフォルト `'manual'`/`''`)。最小構造のエントリを `nmrData.assignments` に累積追記
- **`validateNmrData` 拡張**: セクション 8 追加 — `assignments` 存在時に全エントリの必須フィールド存在・char 型を厳密検証。欠落 → `nmr:validate:assignmentsMissingField`、型違い → `nmr:validate:assignmentsFieldType`
- **`TestAddAssignment.m` 新設** (**16 テスト**): 必須フィールド/デフォルト値/struct array 累積/空・非 char 引数エラー/validateNmrData 統合
- **`TestValidateNmrData.m` 補強** (+3 テスト): assignments 正常 PASS・missing field エラー・型違いエラー・第 2 エントリ腐敗エラー
- Unit テスト: **1028 → 1049 PASS (+21)**

### テスト品質改善 (補完)
- **欠落テスト 6 件追加**: `testCorrelationsNoMultiplicityWhenNotSet` / `testCorrelationsNanIntensitySanitised` / `testErrorNonCharPeakId` / `testErrorNonCharAtomLabel` / `testAssignmentsWrongFieldTypeErrors` / `testAssignmentsSecondEntryCorruptErrors`
- Unit テスト: **1049 → 1055 PASS (+6)**
- **新フィールド**: `correlations(k).multiplicity` を任意フィールドとして追加 (許容値: `'CH'`/`'CH2'`/`'CH3'`/`'quat'`/`''`)
- **`classifyDeptMultiplicity` 実装** (`nmr.processing.classifyDeptMultiplicity`): DEPT-45/90/135 三点から sin^n 則に基づき CH/CH₂/CH₃/unknown を分類。MinHeight (デフォルト 0.02)・PpmTol (デフォルト 0.1 ppm) オプション対応
- **`TestClassifyDeptMultiplicity.m` 新設** (22 テスト): 事前条件エラー/分類精度/出力フィールド/MinHeight オプション
- **2D Smoke テスト追加** (`test_detect_correlations_smoke.m`): Xu et al. Bruker 600 MHz (COSY/HSQC/HMBC) で `detectCorrelations` パイプライン検証。3/3 PASS
- **テスト品質改定**: `testMultiplicityIsValidValue` の ザル検証を修正。`TestNmrDataConvention` に multiplicity テスト 2 件追加。Smoke テストに `proc.history` 追記確認を追加
- Unit テスト: **1004 → 1028 PASS (+24)**

### 帰属アルゴリズム — 設計フェーズ + detectCorrelations 実装
- **`correlations`**: 必須フィールドを `ppm_f2`/`ppm_f1`/`intensity`/`type`/`semantic_tag`/`confidence` の 6 フィールドに確定。`peak_idx_f2/f1` を任意フィールドに格下げ
- **`assignments` 新設**: struct array の最小構造定義 (`peak_id`, `atom_label`, `source`, `notes` の 4 フィールド必須)
- **`detectCorrelations` 実装** (`nmr.processing.detectCorrelations`): Image Processing Toolbox 不要の純 MATLAB 局所最大値検出 (`localMax2D_`)。MinHeight/HalfWin/Type/UseAbs オプション。必須 6 フィールド自動設定。実験タイプ → `semantic_tag` 自動マッピング (COSY→`H-H_bond` / HSQC/HMQC→`H-C_1bond` / HMBC→`H-C_longrange` / NOESY/ROESY→`H-H_spatial`)
- **`TestNmrDataConvention.m` 新設** (37 テスト): 禁止パターン grep / correlations 必須フィールド・型・値範囲 / assignments / `info.sample_id` 規約検証
- **`TestDetectCorrelations.m` 新設** (36 テスト): 事前条件エラー・MinHeight/HalfWin/Type/UseAbs・自動タイプ判定・バグ回帰 (全ゼロ history)・ピーク数・ppm 位置精度
- **バグ修正**: `detectCorrelations` の全ゼロスペクトルブランチで `appendHistory_` 戻り値を破棄していた問題を修正
- Unit テスト: **930 → 1004 PASS (+74)**

## [v0.9.0] — 2026-04-02

- **¹⁹F 実データ Smoke テスト追加**: `test_load_19f_smoke.m` — Varian (5件) + JEOL (1件) 全 PASS
- **³¹P 実データ Smoke テスト追加**: `test_load_31p_smoke.m` — Bruker (1件) PASS
- **`loadJeol` nucleus 正規化修正**: JEOL Delta の長形式核種名 (Fluorine/Proton/Carbon 等) を標準表記 (19F/1H/13C 等) に変換する `normalizeJeolNucleus()` を追加。全3箇所 (1D×2 + 2D F1) に適用
- README「テスト状況」¹⁹F / ³¹P を ◎ に更新

## [v0.8.0] — 2026-04-01

- **Open Format Hub 完了**: JCAMP-DX ベンダー方言対応 + NMRShiftDB2 DB 検証
- **Bruker NTuple SPECTRUM 対応**: `assembleNtupleSpecMode` — NTuple R+I ページから複素スペクトル組み立て
- **NMR PEAK TABLE 対応**: `assemblePeakTableMode` — NMRShiftDB2 `.jcamp` (ピーク表形式) → 合成ローレンツ線形スペクトル + `nmrData.peaks`
- **LDR コンパクトキー対応**: `DATATYPE` / `.OBSERVEFREQUENCY` / `.OBSERVENUCLEUS` / `PEAKTABLE` (スペースなし形式)
- **`detectVendor` 拡張**: `.jcamp` 拡張子 → `'JCAMP-DX'` 判定追加
- **新 Smoke**: `test_load_nmrshiftdb2_smoke.m` (3/3 PASS)。IUPAC Smoke に BRUKNTUP.DX 追加 (7/7 PASS)
- Unit テスト: **923 → 930 PASS (+7)**

## [v0.7.0] — 2026-03-30

- **Open Format Hub コア**: JCAMP-DX (AFFN + ASDF SQZ/DIF/DUP) / nmrML (Complex128/64 + CV mapping) / JSON Export 実装
- **2D F1 自動位相補正**: `autoPhaseF1` / `correctPhaseF1`。全 FnMODE 対応
- Unit 897 PASS → 923 PASS (Phase A 後)

## [v0.6.0] — 2026-03-29

- **First-User Experience**: uifigure 移行・診断ガイダンス・interactivePhase 完全移行
- **Visualization & UX**: 3層 UX (`quick_look.m` / `main_nmr.m` / API)、ピーク注釈フィルタ、FID 表示、`printMeta` 新設
- **Public Release**: GitHub 公開 (AnyNMR)。MIT License、CONTRIBUTING.md、sync_to_public.ps1
- `src/**/*.m` 非 ASCII ゼロ達成。Unit 838 PASS

## [v0.5.0] — 2026-03-27

- **Scientific Accuracy**: ppm 精度検証、品質メトリクス、ALS/SNIP ベースライン、Voigt ピークフィッティング
- **Advanced Analytics**: PCA / PLS-DA / T1・T2 緩和フィッティング。ML パイプライン
- **テスト品質見直し**。Unit 805 PASS

## [v0.4.0] — 2026-03-25

- **2D NMR**: Bruker/Varian/JEOL 2D パーサー、`doFFT2D`、`plotContour2D`
- **qNMR**: 積分 (Simpson)、定量 (内部標準法)、測定不確かさ (GUM)
- **再現検証**: 10/10 文献再現 PASS
- **パーサー修正**。Unit 379 PASS

## [v0.3.0] — 2026-03-20

- **3 ベンダーパーサー完成**: Varian / Bruker (GRPDLY 補正含む) / JEOL
- **処理エンジン**: FFT / 窓関数 / ゼロフィル / 位相補正 / ベースライン / ピーク検出
- **可視化**: `plotSpectrum1D` / `plotFid` / PNG エクスポート
- Unit 153 PASS
