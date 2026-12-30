[← README](README.ja.md) | 🇬🇧 [English](../compatibility_matrix.md)

# Compatibility Matrix — AnyNMR

> **役割**: ベンダー × 核種 × 実験タイプ × 機能の検証状況と自動化レベルの詳細マトリクス。
> README の対応範囲の詳細版。
>
> 記号凡例:
> - **✅** = 実データで検証済み
> - **⚠️** = 動作するが既知の制限・要注意事項あり
> - **⬜** = 実装済みだが未検証 (または検証中)
> - **❌** = 未対応
> - **❄️** = 凍結 (実装・検証の予定なし)
> - 自動化: **🟢 Auto** / **🟡 Preset** / **🔵 Manual**
>
> プリセット設定一覧 → [preset_catalog.ja.md](preset_catalog.ja.md)

---

## 1. ベンダー × 基本機能

| 機能 | Bruker | Varian/Agilent | JEOL Delta | JCAMP-DX | nmrML |
|---|:---:|:---:|:---:|:---:|:---:|
| 1D FID 読込 | ✅ | ✅ | ✅ | ⚠️ | ⚠️ |
| 1D スペクトル読込 | N/A¹ | N/A¹ | N/A¹ | ⚠️ | ⚠️ |
| 2D FID 読込 | ✅ | ✅ | ✅ | ❌ | ❌ |
| `params.bf` 取得 | ✅ | ✅ | ✅ | ⚠️ | ⚠️ |
| `params.sw_hz` 取得 | ✅ | ✅ | ✅ | ⚠️ | ⚠️ |
| `params.nucleus` 取得 | ✅ | ✅ | ✅ | ⚠️ | ⚠️ |
| `params.grpdly` 取得 | ✅ | N/A | ✅ | N/A | N/A |
| F1 パラメータ取得 (2D) | ✅ | ✅ | ✅ | ❌ | ❌ |
| DOSY パラメータ取得 | ✅ | ✅ | ⬜ | ❌ | ❌ |
| `validateNmrData` PASS | ✅ | ✅ | ✅ | ⚠️ | ⚠️ |

> ¹ ベンダー形式からは FID (生データ) だけを読み込む。FFT 以降は本ツールで実行する。
> **JCAMP-DX / nmrML ⚠️**: 仕様のテストファイルと合成ファイルでのみ確認。装置が出力したファイルでは未検証。

---

## 2. 核種 × ベンダー × 検証状況

| 核種 | Larmor (MHz/T) | Bruker | Varian | JEOL | JCAMP-DX | 備考 |
|---|---|:---:|:---:|:---:|:---:|---|
| **¹H** | 42.577 | ✅ | ✅ | ✅ | ⚠️ | 3 ベンダーを実データで検証 |
| **¹³C** | 10.705 | ✅ | ✅ | ✅ | ⚠️ | JEOL の DEPT データを含む |
| **¹⁹F** | 40.052 | ✅ | ✅ | ✅ | ⬜ | 3 ベンダーの 1D 実データで検証 |
| **³¹P** | 17.235 | ✅ | ✅ | ✅ | ⬜ | 3 ベンダーの 1D 実データで検証 |
| **¹⁵N** | 4.314 | ✅ | ✅ | ❄️ | ⬜ | 2D ¹H-¹⁵N HSQC で検証 |
| **¹¹B** | 13.659 | △ | ✅ | △ | △ | Varian の 1D 実データで検証 |
| **²H** | 6.536 | △ | △ | △ | △ | ppm 範囲を登録。実データなし |
| **²⁹Si** | 8.465 | ✅ | △ | △ | △ | Bruker の 1D 実データ 1 件で検証 |
| **²³Na** | 11.262 | △ | △ | △ | △ | ppm 範囲を登録。実データなし |
| **¹⁷O** | 5.774 | △ | △ | △ | △ | ppm 範囲を登録。実データなし |

> ✅ = 実データ検証済み / ⬜ = 実装済み未検証 / ⚠️ = 仕様のテストファイルのみ / △ = パーサー対応・実データなし / ❄️ = 凍結

---

## 3. 実験タイプ × ベンダー × 自動化レベル

### 3.1 1D 実験

| 実験タイプ | Bruker | Varian | JEOL | 推奨プリセット | 自動化レベル |
|---|:---:|:---:|:---:|---|:---:|
| **zg / zg30** (標準 ¹H) | ✅ | ✅ | ✅ | `standard_1H` | 🟢 Auto |
| **s2pul** (標準 ¹H / ¹³C) | N/A | ✅ | N/A | `standard_1H` / `standard_13C` | 🟢/🟡 |
| **noesypr1d** (水抑制 ¹H) | ✅ | ⬜ | ⬜ | `water_suppressed_1H` | 🟡 Preset |
| **presat** (水抑制 ¹H) | ✅ | ✅ | ⬜ | `water_suppressed_1H` | 🟡 Preset |
| **metnoesy** (代謝物 ¹H) | N/A | ✅ | N/A | `water_suppressed_1H` | 🟡 Preset |
| **zgpr** (水抑制 ¹H) | ✅ | N/A | N/A | `water_suppressed_1H` | 🟡 Preset |
| **dept135 / dept90 / dept45** | ⬜ | ⬜ | ✅ | `standard_13C` | 🟡 Preset |
| **¹⁹F 1D** | ✅ | ✅ | ✅ | `standard_19F` | 🟡 Preset |
| **³¹P 1D** | ✅ | ✅ | ✅ | (¹³C プリセット参考) | 🟡 Preset |
| **高分解能 qNMR** | ✅ | ⬜ | ✅ | `high_res_1H` | 🟡 Preset |
| **T1-inversion recovery** | ⬜ | ⬜ | ✅² | (手動緩和フィット) | 🔵 Manual |
| **T2-CPMG** | ⬜ | ⬜ | ⬜ | (手動緩和フィット) | 🔵 Manual |

> ² JEOL: 配列 FID の読み込みは実データで検証済み。緩和フィットのテストは合成データのみ。

### 3.2 2D 実験

| 実験タイプ | Bruker | Varian | JEOL | 推奨プリセット | 自動化レベル |
|---|:---:|:---:|:---:|---|:---:|
| **COSY** | ✅ | ⬜ | ✅ | `2D_homonuclear` | 🟡 Preset |
| **DQF-COSY** | ⬜ | ⬜ | ⬜ | `2D_homonuclear` | 🟡 Preset |
| **TOCSY** | ⬜ | ⬜ | ⬜ | `2D_homonuclear` | 🟡 Preset |
| **NOESY** | ⬜ | ⬜ | ⬜ | `2D_homonuclear` | 🟡 Preset |
| **ROESY** | ⬜ | ⬜ | ⬜ | `2D_homonuclear` | 🟡 Preset |
| **HSQC** (¹H-¹³C) | ✅ | ✅ | ✅ | `2D_heteronuclear` | 🟡 Preset |
| **HMQC** (¹H-¹³C) | ⬜ | ⬜ | ⬜ | `2D_heteronuclear` | 🟡 Preset |
| **HMBC** (¹H-¹³C) | ✅ | ⬜ | ✅ | `2D_heteronuclear` | 🟡 Preset |
| **¹⁵N-HSQC** (¹H-¹⁵N) | ✅ | ✅ | ⬜ | `2D_heteronuclear` | 🟡 Preset |
| **J-resolved** | ✅ | ⬜ | ⬜ | `2D_homonuclear` | 🟡 Preset |
| **DEPT-HSQC** | ⬜ | ⬜ | ⬜ | `2D_heteronuclear` + DEPT 後処理 | 🔵 Manual |
| **DOSY** (梯子実験) | ✅ | ✅ | ⬜ | 1D の手順 (`doFFT`) + `fitDOSY` | 🔵 Manual |

> DEPT-HSQC: `classifyDeptMultiplicity` と `editHsqcWithDept` を組み合わせる。テストは合成データのみ。

---

## 4. 処理機能 × 自動化レベル × 適用場面

| 機能 | 関数 | 1D | 2D | 自動化レベル | 備考 |
|---|---|:---:|:---:|:---:|---|
| **窓関数 (EM)** | `applyWindow` | ✅ | ✅ | 🟡 Preset | lb 値は核種依存。プリセット推奨 |
| **窓関数 (GM)** | `applyWindow` | ✅ | ✅ | 🔵 Manual | lb/gf の手動調整が必要 |
| **窓関数 (sine bell)** | `applyWindow` | ✅ | ✅ | 🟢 Auto | 2D 実験デフォルト選択肢 |
| **ゼロフィリング** | `zeroFill` | ✅ | ✅ | 🟢 Auto | factor=2 デフォルト |
| **1D FFT** | `doFFT` | ✅ | N/A | 🟢 Auto | grpdly 自動補正対応 |
| **2D FFT** | `doFFT2D` | N/A | ✅ | 🟢 Auto | FnMODE 自動判定 |
| **自動位相補正 (標準)** | `autoPhase` | ✅ | N/A | 🟢 Auto | 標準 zg/s2pul 系 |
| **自動位相補正 (水抑制)** | `autoPhase` | ✅ | N/A | 🟡 Preset | method='abs', nStart=4 必須 |
| **手動位相補正** | `correctPhase` | ✅ | ✅ | 🔵 Manual | ph0/ph1 を明示指定 |
| **F1 自動位相補正** | `autoPhaseF1` | N/A | ✅ | 🟡 Preset | 2D 後処理で推奨 |
| **ベースライン補正 (poly)** | `correctBaseline` | ✅ | ❌ | 🟢 Auto | 標準実験はデフォルトで十分 |
| **ベースライン補正 (als)** | `correctBaseline` | ✅ | ❌ | 🟡 Preset | ¹H 密集スペクトル推奨 |
| **ベースライン補正 (snip)** | `correctBaseline` | ✅ | ❌ | 🟡 Preset | ¹³C/¹⁹F 疎スペクトル推奨 |
| **ベースライン補正 (auto)** | `correctBaseline` | ✅ | ❌ | 🟡 Preset | nucleus 依存選択 (Preset 動作) |
| **ピーク検出 (標準)** | `pickPeaks` | ✅ | N/A | 🟢 Auto | 標準実験 |
| **ピーク検出 (水抑制)** | `pickPeaks` | ✅ | N/A | 🟡 Preset | excludeRegions=[4.2 5.2] 必須 |
| **2D クロスピーク検出** | `detectCorrelations` | N/A | ✅ | 🟡 Preset | Type 指定推奨 (COSY/HSQC 等) |
| **ピークフィッティング** | `fitPeaks` | ✅ | ❌ | 🟡 Preset | Lorentzian/Voigt 選択 |
| **ppm キャリブレーション** | `setReference` | ✅ | ✅ | 🔵 Manual | 参照ピーク位置が必要 |
| **溶媒残留キャリブレーション** | `calibrateReference` | ✅ | ✅ | 🟡 Preset | 溶媒名指定で自動校正 |
| **SNR 推定** | `estimateSNR` | ✅ | ❌ | 🟢 Auto | ノイズ領域指定で精度向上 |
| **T2* 推定** | `estimateT2starFid` | ✅ | ❌ | 🟡 Preset | FID 全体で 1 つの値 |
| **積分** | `integrate` | ✅ | ❌ | 🔵 Manual | ppm 領域の指定が必要 |
| **qNMR 定量** | `quantify` | ✅ | ❌ | 🔵 Manual | 内部標準・ターゲット指定 |
| **qNMR 条件検証** | `validateQuant` | ✅ | ❌ | 🔵 Manual | d1, t1max 指定 |
| **DEPT 多重度分類** | `classifyDeptMultiplicity` | ⚠️ | ❌ | 🔵 Manual | dept45/90/135 の 3 データ必要。実データは 1 試料の CH と CH₃ のみで、CH₂ は未検証 |
| **HSQC-DEPT 統合** | `editHsqcWithDept` | N/A | ✅ | 🔵 Manual | DEPT 結果と HSQC correlations 必要 |
| **DOSY フィット** | `nmr.relax.fitDOSY` | ⬜ | ✅ | 🟡 Preset | b 値・grad パラメータ自動取得 |

---

## 5. F1 検出モード × ベンダー

| FnMODE | Bruker 記号 | Varian 記号 | 対応 |
|---|---|---|:---:|
| **QF** (absolute / magnitude) | `0` | `qf` | ✅ |
| **TPPI** | `1` | `tppi` | ✅ |
| **States** | `3` | `states` | ✅ |
| **States-TPPI** | `4` | — | ✅ |
| **Echo-AntiEcho** | `5` | `echo-antiecho` | ✅ |

> JEOL はファイル内のデータの組の数でモードが決まる。4 組は Echo-AntiEcho、2 組は N 型 (`QF-N`、F1 の周波数の符号を反転)。[algorithm_guide.ja.md](algorithm_guide.ja.md#23-loadjeol) を参照。

---

## 6. エクスポート × 対応状況

| フォーマット | 関数 | FID | Spectrum | 備考 |
|---|---|:---:|:---:|---|
| **JSON** | `exportJson` | ✅ | ✅ | params/proc/peaks/quant。`IncludeData` で `spec.data` と `raw.fid` の実部も出力 |
| **JCAMP-DX** | `exportJcampdx` | ✅ | ✅ | AFFN 形式、1D のみ。スペクトルは実部のみ |
| **nmrML** | `exportNmrMl` | ✅ | ✅ | Complex128 base64、1D のみ。ppm の参照値は AnyNMR 独自の `userParam` に保存（他のソフトは読まない） |
| **PNG** | `exportFigure` | N/A | ✅ | 300–600 DPI |
| **PDF** | `exportFigure` | N/A | ✅ | ベクター形式 |
| **CSV** | `exportFigure` | N/A | ✅ | ppm + intensity 列 |
| **MAT** | (MATLAB 標準) | ✅ | ✅ | `nmrData` 構造体をそのまま保存 |

---

## 既知の制限と未対応の項目

| 項目 | 状態 | 理由 |
|---|---|---|
| ²H、²³Na、¹⁷O の検証 | データ待ち | プロジェクトに実データがない |
| Varian COSY / DQF-COSY / TOCSY / NOESY / HMBC の検証 | データ待ち | 検証できた 2D の生データがない |
| Bruker DQF-COSY / TOCSY / NOESY / ROESY / HMQC、JEOL TOCSY / NOESY の検証 | データ待ち | 実データでの検証記録がない |
| Bruker / Varian の DEPT、T1 / T2 緩和データ | データ待ち | 実データでの検証記録がない |
| Bruker / JEOL の JCAMP-DX 方言 | データ待ち | 装置が出力したサンプルがない |
| 2D nmrML / NP-MRD | データ待ち | 2D の生データがない |
| 間引き測定 (NUS) の 2D データ | 未対応 | エラーを出して読み込みを止める |
| 処理済みの JEOL スペクトル (軸が ppm か Hz の `.jdf`) | 未対応 | 測定した FID だけを読み込む |
| `.jdf` に変換した Bruker データ | 既知の制限 | Hz や kHz で書かれたスペクトルの中心は ppm 軸に反映されない。軸の反転フラグ (`x_freq_flip`、`y_freq_flip`) を読まないため、左右が反転して表示される可能性がある (Bruker の原本では未確認) |
| 多成分 DOSY（CONTIN） | 計画中 | 単一指数の Stejskal-Tanner フィットのみ対応 |
| 深層学習 | 凍結 | 学習データの収集が壁になっている |

「データ待ち」の項目のデータ提供を歓迎します。[CONTRIBUTING.md](../../CONTRIBUTING.md) を参照してください。

---

## 凡例まとめ

| 記号 | 意味 |
|---|---|
| ✅ | 実データで検証済み |
| ⚠️ | 動作するが制限・注意事項あり |
| ⬜ | 実装済みだが未検証 (または検証中) |
| ❌ | 未対応 |
| ❄️ | 凍結 (将来拡張 / 実装・検証の予定なし) |
| △ | パーサー対応・実データ検証不可 |
| N/A | 対象外 |
| 🟢 Auto | デフォルト設定で正確に動作 |
| 🟡 Preset | `applyPreset` または手動設定が必要 |
| 🔵 Manual | データ固有パラメータの指定が必要 |

---

## 関連ドキュメント

| ファイル | 内容 |
|---|---|
| [preset_catalog.ja.md](preset_catalog.ja.md) | 実験タイプ別プリセット設定一覧 |
| [function_reference.ja.md](function_reference.ja.md) | 全関数のシグネチャ・オプション一覧 |
| [algorithm_guide.ja.md](algorithm_guide.ja.md) | 全関数のアルゴリズム根拠・テスト戦略 |
