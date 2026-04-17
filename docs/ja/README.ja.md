# AnyNMR

> 🇬🇧 [English](../../README.md)

**Open any NMR data.**

[![Open in MATLAB Online](https://www.mathworks.com/images/responsive/global/open-in-matlab-online.svg)](https://matlab.mathworks.com/open/github/v1?repo=ynoda714/AnyNMR-matlab&file=main_nmr.m)

> **3 ベンダー** (Bruker / Varian / JEOL) × **1D + 2D** × **10 核種** 対応。
> 365+ 実データ検証済み、silent failure = 0。**1,485 テスト PASS**。
> MATLAB Desktop / Online で即実行（環境構築不要）。

---

## このツールが向いている人

| ユーザー | 典型的なタスク |
|---|---|
| **レガシーデータ救済** | 旧 Varian / JEOL の生データ（`.fid` フォルダ・`.jdf` ファイル）を現行ソフトで開けなくなっても読み込む |
| **バッチ処理** | 数百件のスペクトルを単一の再現可能な MATLAB スクリプトで処理する |
| **メタボロミクス / ML** | マルチベンダーのデータを統一 API でビニング抽出 → PCA / PLS-DA にかける |
| **qNMR / 純度分析** | 内部標準法定量 + GUM 不確かさを自動算出する |
| **マルチベンダーラボ** | Bruker / Varian / JEOL を共通構造体 `nmrData` と同一 API で統一処理する |

---

## Processing Pipeline

![Processing Pipeline](../assets/pipeline.png)

すべての関数は `nmrData` を受け取り `nmrData` を返す。パイプライン合成可能。
詳細は [algorithm_guide.md](../algorithm_guide.md) を参照。

---

## Quick Start

```matlab
% 1. パス設定
addpath(genpath("src"));

% 2. データ読み込み（ベンダー自動判定なし — 明示的に選択）
nmrData = nmr.io.loadBruker("path/to/bruker/1");          % Bruker
nmrData = nmr.io.loadVarian("path/to/sample.fid");        % Varian
nmrData = nmr.io.loadJeol("path/to/sample.jdf");          % JEOL

% 3. 1D 処理パイプライン
nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.3);
nmrData = nmr.processing.doFFT(nmrData);
nmrData = nmr.processing.autoPhase(nmrData);
nmrData = nmr.processing.correctBaseline(nmrData);
nmrData = nmr.processing.pickPeaks(nmrData);

% 4. 可視化
nmr.visualization.plotSpectrum1D(nmrData);
```

初回の方は [scripts/quick_look.m](../../scripts/quick_look.m) でワンクリック体験できます。
詳細は [quickstart.md](../quickstart.md) を参照。

> **Note**: 上記 Quick Start は標準 1H (zg/zg30) 向けです。
> 水抑制実験・定量 NMR 等では追加設定が必要です。→ **Automation Levels** を参照。

---

## GUI (App Designer)

コードを書かずにインタラクティブに処理したい場合は App Designer GUI が利用できます。

| 選択肢 | 起動方法 |
|---|---|
| **NmrAnalyzerApp** (`.mlapp`) | MATLAB ファイルブラウザで `src/+nmr/+app/NmrAnalyzerApp.mlapp` を開き「実行」|
| **nmrAppProto** (uifigure プロトタイプ) | `addpath(genpath("src")); nmrAppProto` |

タブ構成: **Load → FID → Spectrum/Phase → Baseline → Peaks/Export**

![NMR Analyzer App](../assets/app_gui.png)

設計仕様 → [docs/app_designer_spec.md](../app_designer_spec.md)

---

## 主な活用シーン

### 旧 Varian アーカイブの一括変換

```matlab
addpath(genpath("src"));

fidDirs = dir("D:/archive/**/*.fid");           % .fid フォルダを一括検索
for k = 1:numel(fidDirs)
    fidPath = fullfile(fidDirs(k).folder, fidDirs(k).name);
    nmrData = nmr.io.loadVarian(fidPath);
    nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.5);
    nmrData = nmr.processing.doFFT(nmrData);
    nmrData = nmr.processing.autoPhase(nmrData);
    nmr.io.exportJson(nmrData, sprintf("result/batch/sample_%03d.json", k));
end
```

### メタボロミクス ML 前処理（マルチベンダー）

```matlab
addpath(genpath("src"));

% Bruker データセットを一括処理（loadBruker → loadVarian / loadJeol に差し替え可能）
dirs = ["data/sample_A/1", "data/sample_B/1", "data/sample_C/1"];
dataArr = arrayfun(@nmr.io.loadBruker, dirs, 'UniformOutput', false);
dataArr = cellfun(@(d) nmr.processing.applyWindow(d, 'em'), dataArr, 'UniformOutput', false);
dataArr = cellfun(@nmr.processing.doFFT,           dataArr, 'UniformOutput', false);
dataArr = cellfun(@nmr.processing.autoPhase,       dataArr, 'UniformOutput', false);
dataArr = cellfun(@nmr.processing.correctBaseline, dataArr, 'UniformOutput', false);

T      = nmr.ml.buildFeatureMatrix([dataArr{:}]);   % 均一ビニング + PQN 正規化
result = nmr.ml.runPCA(T);                           % スコア・ローディング・寄与率
```

---

## Automation Levels

NMR 測定条件・試料は多様であり、すべてのデータがデフォルト設定で処理できるわけではありません。
本ツールは次の 3 段階の自動化レベルを定義し、**利用者が自分のデータに必要な設定を事前に把握できるよう** しています。

| レベル | 意味 | 実験タイプ例 |
|---|---|---|
| 🟢 **Auto** | デフォルト設定で動作。追加設定不要 | 標準 ¹H (zg/zg30)、¹³C (s2pul)、¹⁹F、¹⁵N |
| 🟡 **Preset** | 実験タイプに合わせた設定が必要。`applyPreset` 1 行で適用 (v0.14 以降) | 水抑制 (presat / metnoesy / zgpr 系) |
| 🔵 **Manual** | 積分領域・参照化合物など、データ固有パラメータの指定が必要 | qNMR 定量、化合物帰属 |

実験タイプ別のプリセット一覧 → [`preset_catalog.md`](../preset_catalog.md)

### 🟡 Preset の例 — 水抑制実験

```matlab
% 水抑制系 (noesypr1d / metnoesy / presat / zgpr) — applyPreset 1 行で適用
nmrData = nmr.io.loadBruker("path/to/bruker/1");
nmrData = nmr.processing.applyPreset(nmrData, 'water_suppressed_1H');
nmr.visualization.plotSpectrum1D(nmrData, 'YLimFraction', 0.1);
```

実験タイプ別の詳細コード例 → [`scenario_validation.md`](../scenario_validation.md)

---

## Philosophy

NMRデータは本来、長期的に再利用可能な研究資産である。
しかし現実には、ベンダー固有フォーマットに閉じ、時間とともに「読めないデータ」になる。

**すべてのNMRデータを「読める状態」に戻すこと。** これが本プロジェクトの存在意義である。

- ベンダーに依存しない
- 環境構築に依存しない
- 時代に依存しない

### Design Principles

- **Robustness over completeness** — 壊れないことを優先する
- **Real data over synthetic assumptions** — 実データを基準に設計する
- **No silent failure** — 異常は必ず検出する

---

## Capability Matrix

> 詳細の互換マトリクス（ベンダー × 核種 × 実験タイプ × 機能）→ [`compatibility_matrix.md`](../compatibility_matrix.md)

### 対応フォーマット

| フォーマット | 1D FID | 1D スペクトル | 2D | 備考 |
|---|:---:|:---:|:---:|---|
| **Bruker** (TopSpin `fid`/`ser` + `acqus`) | ✅ | N/A¹ | ✅ | TopSpin 1.x–4.x / XWIN-NMR。GRPDLY 自動補正 |
| **Varian / Agilent** (`.fid` フォルダ) | ✅ | N/A¹ | ✅ | VnmrJ / DD2。multi-block 平均化対応 |
| **JEOL Delta** (`.jdf` バイナリ) | ✅ | N/A¹ | ✅ | Delta 5.x |
| **JCAMP-DX** (`.jdx` / `.dx`) | ✅ | ✅ | ⬜ | AFFN + ASDF (SQZ/DIF/DUP)。IUPAC 公式テスト検証済み |
| **nmrML** (`.nmrML` XML) | ✅ | ✅ | ⬜ | Complex128/64。nmrCV マッピング |

> ¹ ベンダーバイナリは FID (生データ) のみ読込。FFT 以降は本ツールで再実行する設計方針。

### 対応核種 × ベンダー

| 核種 | Bruker | Varian | JEOL | JCAMP-DX |
|---|:---:|:---:|:---:|:---:|
| **¹H** | ✅ | ✅ | ✅ | ✅ |
| **¹³C** | ✅ | ✅ | ⬜ | ✅ |
| **¹⁹F** | ⬜ | ✅ | ✅ | ⬜ |
| **³¹P** | ✅ | ⬜ | ⬜ | ⬜ |
| **¹⁵N** | ✅ | ✅ | ⬜ | ⬜ |
| **¹¹B / ²H / ²⁹Si / ²³Na / ¹⁷O** | △ | △ | △ | △ |

> ✅ = 実データ検証済み / ⬜ = 実装済み未検証 / △ = パーサー対応・実データ検証不可

### 対応 2D 実験タイプ × ベンダー

| 実験 | Bruker | Varian | JEOL |
|---|:---:|:---:|:---:|
| **COSY** | ✅ | ✅ | ⬜ |
| **DQF-COSY** | ✅ | ⬜ | ⬜ |
| **TOCSY** | ✅ | ✅ | ⬜ |
| **NOESY** | ✅ | ✅ | ⬜ |
| **ROESY** | ✅ | ⬜ | ⬜ |
| **HSQC** (¹H-¹³C) | ✅ | ✅ | ⬜ |
| **HMQC / HMBC** | ✅ | ⬜ | ⬜ |
| **¹⁵N-HSQC** | ✅ | ✅ | ⬜ |
| **J-resolved** | ✅ | ⬜ | ⬜ |
| **DEPT-HSQC** | ⚠️¹ | ⬜ | ⬜ |
| **DOSY** | ✅ | ✅ | ✅ |

> ¹ DEPT-HSQC: 読込・表示可。DEPT 分類済み。統合アトラスは将来予定。
> F1 検出モード: QF / TPPI / States / States-TPPI / Echo-AntiEcho すべて対応。

### 処理機能と自動化レベル

| 機能 | 1D | 2D | 自動化レベル | 備考 |
|---|:---:|:---:|:---:|---|
| **FFT** | ✅ | ✅ | 🟢 Auto | 常に正確 |
| **窓関数** | ✅ | ✅ | 🟡 Preset | lb 値は核種依存 (¹H: 0.3, ¹³C: 2.0, ¹⁹F: 1.0) |
| **ゼロフィリング** | ✅ | ✅ | 🟢 Auto | factor=2 デフォルト |
| **自動位相補正** | ✅ | ✅ | 🟢/🟡 | 標準実験は Auto。水抑制系は Preset (method='abs') |
| **手動位相補正** | ✅ | ✅ | 🔵 Manual | ph0/ph1 を明示指定 |
| **ベースライン補正** | ✅ | ⬜ | 🟡 Preset | method 選択推奨 (¹H → als、¹³C → snip) |
| **ピーク検出** | ✅ | ✅² | 🟢/🟡 | 標準実験は Auto。水抑制系は excludeRegions 指定 |
| **ピークフィッティング** | ✅ | ⬜ | 🟡 Preset | Lorentzian/Voigt 選択 |
| **ppm キャリブレーション** | ✅ | ✅ | 🔵 Manual | 参照化合物指定が必要 |
| **SNR 推定** | ✅ | ⬜ | 🟢 Auto | ノイズ領域の手動指定で精度向上 |
| **積分** | ✅ | ⬜ | 🔵 Manual | ppm 領域の指定が必要 |

> ² 2D クロスピーク検出 (`detectCorrelations`) 実装済み。
> 🟢 = デフォルトで動作 / 🟡 = 実験タイプ設定が必要 / 🔵 = データ固有パラメータが必要

### 解析・定量・ML

| 機能 | 状態 | 機能 | 状態 |
|---|:---:|---|:---:|
| **qNMR 内部標準法** | ✅ | **PCA** | ✅ |
| **GUM 不確かさ** | ✅ | **PLS-DA** | ✅ |
| **ICH Q2 バリデーション** | ✅ | **T1/T2 緩和フィッティング** | ✅ |
| **2D クロスピーク検出** | ✅ | **特徴量抽出 (ビニング/補間)** | ✅ |
| **DEPT 多重度分類** | ✅ | **手動帰属管理** | ✅ |
| **DOSY 拡散係数フィット** | ✅ | **DOSY 2D マップ可視化** | ✅ |

> ML 機能 (PCA/PLS-DA/ビニング) は **1D スペクトルのみ** 対応。

### エクスポート

JSON · PNG (300–600 DPI) · PDF (ベクター) · CSV · MAT — すべて ✅

---

## Key Features

- **Vendor Agnostic**: JEOL / Bruker / Varian を共通構造体 `nmrData` で統一処理
- **Legacy Support**: サポート終了した旧 Varian/Agilent 製装置のデータを救済
- **壊れ耐性**: 欠損パラメータ・truncated FID・endian 不一致等に対して silent failure 0 件
- **大規模検証**: 365+ 実データで検証済み (TopSpin 1.x–4.x, XWIN-NMR, Delta 5.x, VnmrJ, DD2)
- **Open Format Hub**: JCAMP-DX / nmrML → `nmrData` → JSON。ベンダーバイナリとオープン規格を統一

### 展望と既知の制限

下記は「実装可能だが現時点で進められていない」機能です。
データ寄贈 / Pull Requestがあれば対応できるものもあります。

| 機能 | 状態 | 制限の理由 |
|---|---|---|
| **DOSY 解析** | ✅ | Stejskal-Tanner 単一指数フィット。多成分フィット (CONTIN) は将来予定 |
| **2D JCAMP-DX (NTUPLES)** | ✅ | IUPAC テストスイート 8/8 PASS |
| **JEOL Arrayed FID (J-03)** | ✅ | T1/T2 多重 FID (旧 Delta フォーマット) 対応済み |
| **¹¹B 実データ検証** | 🚧 Blocked (Data) | 公開 DB に raw FID なし（Phase I–VI 調査済み）。データ寄贈歓迎 |
| **²H / ²⁹Si / ²³Na 実データ検証** | 🚧 Blocked (Data) | 公開 DB に raw FID なし。実機データ依存 |
| **Varian DQF-COSY / HMBC 実験 検証** | 🚧 Blocked (Data) | Zenodo / Figshare / Workbench / OSF / HMDB 全 DB 探索済み。公開 raw FID なし。データ寄贈歓迎 |
| **JEOL TOCSY / NOESY 実験 検証** | 🚧 Blocked (Data) | chemserv 4985件・MRRC・Zenodo 全探索済み。公開 raw FID なし。データ寄贈歓迎 |
| **Bruker/JEOL 方言 JCAMP-DX** | 🚧 Blocked (Data) | ベンダー固有フォーマットのサンプルデータが入手不可。データ寄贈歓迎 |
| **2D nmrML / NP-MRD 検証** | 🚧 Blocked (Data) | NP-MRD API 非公開。公開 raw 2D データなし |
| **RDKit 構造情報統合** | ❄️ 凍結 | Python 依存 + 大規模実装コスト |
| **Deep Learning** | ❄️ 凍結 | 訓練データ収集が障壁。実現手段なし |

> 🚧 = Blocked (Data) — データさえあれば解凍可。[CONTRIBUTING.md](../../CONTRIBUTING.md) の Wanted Data を参照。
> ❄️ = 凍結（設計・Python 依存等、データ以外の理由）。⬜ = 実装中または計画あり。

---

## Tech Stack

- MATLAB R2025b、Signal Processing Toolbox、Curve Fitting Toolbox
- Python 3.11（特定処理のみ、`venv/` 隔離）

## Directory Structure

```
ProjectRoot/
├─ main_nmr.m              # 単一フロント入口（セクション実行）
├─ scripts/
│   └─ quick_look.m        # 初回ユーザー向けクイック体験
├─ src/
│   ├─ +nmr/               # NMR 固有ロジック（MATLAB パッケージ）
│   │   ├─ +io/            # ベンダー別パーサー (nmr.io.loadVarian 等)
│   │   ├─ +processing/    # FFT・窓関数・位相補正・ベースライン補正
│   │   ├─ +visualization/ # プロット関数
│   │   ├─ +pipeline/      # オーケストレーション・成果物構築
│   │   └─ +util/          # ログヘルパー (nmr.util.log)
│   ├─ config/             # 設定ロード
│   └─ util/               # 共通ユーティリティ
├─ tests/
│   ├─ unit/               # matlab.unittest ベースの単体テスト (1,407 件)
│   ├─ smoke/              # 実データ依存スモークテスト
│   └─ regression/         # 回帰テスト
├─ data/                   # 外部NMR実データ (Git非追跡)
├─ result/                 # 実行成果物 (Git非追跡)
├─ config/
│   └─ settings.example.json
└─ docs/                   # 設計・仕様・リリースノート
```

## Key Conventions

- ロジックは `src/` 配下のみ。NMR固有ロジックは `src/+nmr/` パッケージ内に配置
- 全パーサーの出力は共通構造体 `nmrData` に正規化する
- 成果物は `result/runs/<YYYYMMDD_HHMMSS>/` に格納（Git非追跡）
- ログは `nmr.util.log.info` / `.warn` / `.err` / `.progress` を使用（`fprintf` 禁止）

## Documents

| ファイル | 内容 |
|---|---|
| `docs/algorithm_guide.md` | 全関数のアルゴリズム根拠・テスト検証戦略 |
| `docs/function_reference.md` | 全関数のシグネチャ・オプション一覧 |
| `docs/quickstart.md` | 実行手順・FAQ |
| `docs/adr.md` | 設計決定記録 (ADR) |
| `docs/nmr_data_spec.md` | `nmrData` 構造体仕様 |
| `docs/batch_validation.md` | バッチ検証結果・カバレッジ行列 |
| `docs/compatibility_matrix.md` | ベンダー × 核種 × 実験タイプの詳細互換マトリクス |
| `PLAN.md` | 未完了タスク・将来計画 |

---

## License

MIT License. See [LICENSE](../../LICENSE) for details.

This project implements algorithms described in published academic papers.
See [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md) for algorithm attributions.

---

## Data Policy

**本リポジトリには NMR 生データは含まれていません。**

- `data/external/` は空で配布されます。ユーザー各自のデータを配置してください
- MetaboLights / BMRB / HMDB 等の公開データベースから取得したデータの二次配布は行いません
- 本ツールはデータを外部に送信しません

---

## Disclaimer & Support

本プロジェクトは**個人の余暇活動**として開発・維持されています。

- 学術研究・教育目的での利用を想定していますが、結果の正確性については利用者の責任で検証してください
- サポートは best-effort です。応答に時間がかかる場合があります
- 本ソフトウェアは「現状のまま」提供されます（MIT License の免責条項を参照）

---

## Contributing

Issue での報告・リクエストを歓迎します。詳細は [CONTRIBUTING.md](../../CONTRIBUTING.md) をご参照ください。

- **バグ報告**: 再現手順とMATLABバージョンを記載してください
- **新ベンダー/実験タイプ対応**: 対象データの形式と公開データベースでの入手先（あれば）を記載してください
- **解析手法リクエスト**: 実装してほしい処理・解析手法があれば Issue で提案してください

Pull Request も歓迎しますが、事前に Issue で方針を相談してください。
