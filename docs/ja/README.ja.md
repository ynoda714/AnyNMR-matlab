# AnyNMR

> 🇬🇧 [English](../../README.md)

**Open any NMR data.**

[![Open in MATLAB Online](https://www.mathworks.com/images/responsive/global/open-in-matlab-online.svg)](https://matlab.mathworks.com/open/github/v1?repo=ynoda714/AnyNMR-matlab&file=main_nmr.m)

> **3 ベンダー** (Bruker / Varian / JEOL) × **1D + 2D** × **10 核種** 対応。
> 365+ 実データ検証済み、silent failure = 0。**1,485 テスト PASS**。
> MATLAB Desktop / Online で即実行（環境構築不要）。

---

## Processing Pipeline

```
  Bruker  ─┐
  Varian  ─┤  nmr.io       ┌──────────┐     ┌────────────┐     ┌──────────┐
  JEOL    ─┼─ load*() ────→│ nmrData  │────→│ Processing │────→│ Analysis │
  JCAMP-DX ┤  (正規化)      │ (共通構造)│     │            │     │          │
  nmrML   ─┘               └──────────┘     └────────────┘     └──────────┘
                                 │                │                   │
                                 │          ┌─────┴─────┐      ┌─────┴─────┐
                                 │          │ FFT       │      │ qNMR      │
                                 │          │ 窓関数     │      │ PCA/PLS-DA│
                                 │          │ 位相補正   │      │ T1/T2     │
                                 │          │ ベースライン│     │ 2D帰属    │
                                 │          │ ピーク検出  │     │ DEPT分類  │
                                 │          └───────────┘      └───────────┘
                                 │
                           ┌─────┴─────┐
                           │ Export    │
                           │ JSON/PNG/ │
                           │ PDF/CSV   │
                           └───────────┘
```

すべての関数は `nmrData` を受け取り `nmrData` を返す。パイプライン合成可能。
詳細は [algorithm_guide.md](../algorithm_guide.md) を参照。

---

## このリポジトリに需要はありますか？誰が興味を持ちますか？

はい。主に「ベンダー混在・旧装置データ再利用」の実務課題に需要があります。

- **興味を持ちやすい層**: 共通機器室、旧Varian/JEOLデータを保有する研究室、代謝解析/ qNMR 利用者、複数ベンダー運用ラボ
- **相談方法**: バグ報告・機能要望・解析手法の相談は Issue で受け付けています（[CONTRIBUTING.md](../../CONTRIBUTING.md)）
- **サポート方針**: 個人開発のため best-effort（回答に時間がかかる場合あり）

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
- **大規模検証**: 354+ 実データで検証済み (TopSpin 1.x–4.x, XWIN-NMR, Delta 5.x, VnmrJ, DD2)
- **Open Format Hub**: JCAMP-DX / nmrML → `nmrData` → JSON。ベンダーバイナリとオープン規格を統一

### 展望と既知の制限

下記は「実装可能だが現時点で進められていない」機能を公開します。
貢献（データ寄贈 / Pull Request）があれば対応できるものもあります。

| 機能 | 状態 | 制限の理由 |
|---|---|---|
| **App Designer GUI** | ❄️ 凍結 | 開発リソース不足（個人余暇プロジェクト）。バックエンドは完全。UI 貢献歓迎 |
| **MATLAB Web App 配信** | ❄️ 凍結 | 同上 |
| **DOSY 解析** | ✅ v0.13.0 実装済み | Stejskal-Tanner 単一指数フィット。多成分フィット (CONTIN) は将来予定 |
| **2D JCAMP-DX (NTUPLES)** | ✅ v0.12.0 実装済み | IUPAC テストスイート 8/8 PASS |
| **JEOL Arrayed FID (J-03)** | ✅ v0.12.0 実装済み | T1/T2 多重 FID (旧 Delta フォーマット) 対応済み |
| **¹¹B 実データ検証** | ❄️ 凍結 | 公開 DB に raw FID なし（Phase I–VI 調査済み）。データ寄贈歓迎 |
| **²H / ²⁹Si / ²³Na 実データ検証** | ❄️ 凍結 | 公開 DB に raw FID なし。実機データ依存 |
| **Bruker/JEOL 方言 JCAMP-DX** | ❄️ 凍結 | ベンダー固有フォーマットのサンプルデータが入手不可。データ寄贈歓迎 |
| **2D nmrML / NP-MRD 検証** | ❄️ 凍結 | NP-MRD API 非公開。公開 raw 2D データなし |
| **RDKit 構造情報統合** | ❄️ 凍結 | Python 依存 + 大規模実装コスト。協力者必要 |
| **Deep Learning** | ❄️ 凍結 | 訓練データ収集が障壁。実現手段なし |

> ❄️ = 実装を進められる状態にない。⬜ = 実装中または計画あり。
> 「凍結」タスクへの貢献は [CONTRIBUTING.md](../../CONTRIBUTING.md) を先にお読みください。

---

## Tech Stack

- MATLAB R2024b+、Signal Processing Toolbox、Curve Fitting Toolbox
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
