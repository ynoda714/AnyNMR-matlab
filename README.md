# AnyNMR

**Open any NMR data.**

[![Open in MATLAB Online](https://www.mathworks.com/images/responsive/global/open-in-matlab-online.svg)](https://matlab.mathworks.com/open/github/v1?repo=ynoda714/AnyNMR&file=main_nmr.m)

---

## Philosophy

NMRデータは本来、長期的に再利用可能な研究資産である。

しかし現実には、
- ベンダー固有フォーマットに依存し
- 専用ソフトウェアに縛られ
- 時間とともに「読めないデータ」になる

結果として、多くのNMRデータは
「存在しているのに使えない」状態に置かれている。

---

本プロジェクトは、この問題を解決するために存在する。

**すべてのNMRデータを「読める状態」に戻すこと。**

- ベンダーに依存しない
- 環境構築に依存しない
- 時代に依存しない

---

## What This Is

本プロジェクトは解析ツールではない。

**NMRデータを「使える状態」にするための基盤である。**

- マルチベンダー対応（JEOL / Bruker / Varian）
- データの正規化（共通構造体 `nmrData`）
- MATLAB Desktop / Online で動作（環境構築不要）

解析・可視化・機械学習は、その上に成り立つ。

---

## Design Principles

- **Robustness over completeness**
  完璧さより、壊れないことを優先する

- **Real data over synthetic assumptions**
  実データを基準に設計する

- **No silent failure**
  異常は必ず検出する

---

## Why This Matters

NMRは日常的に使われる分析手法でありながら、
データの再利用性は極めて低い。

本プロジェクトは、

- 古いデータの再解析
- ベンダー横断での比較
- バッチ処理・機械学習への接続

を可能にする。

---

## Scope

日常的なNMR解析の大部分をカバーすることを目指す：

- **1D**: ¹H, ¹³C — FFT・位相補正・ベースライン補正・ピーク検出・qNMR 定量
- **2D**: COSY, HSQC, HMBC, J-resolved — 等高線プロット・投影
- **Open Formats** (planned): JCAMP-DX (`.jdx`)・nmrML — オープンデータ交換規格の読込

深い解析や特殊用途は対象外とし、拡張によって対応する。
`nmrData` を「フォーマットハブ」として、ベンダーバイナリとオープン規格の両方を統一的に扱う。

### Extensions (planned)

| 拡張 | 領域 |
|---|---|
| Open Formats | JCAMP-DX / nmrML 読込・エクスポート |
| ML | 統計解析・機械学習・メタボロミクス前処理 |
| RDKit | 構造情報との統合 |
| GNN | グラフニューラルネットワーク（研究用途） |

---

## Current Status

| 機能 | 状態 |
|---|---|
| マルチベンダーパーサー (1D + 2D) | ✅ |
| FFT・位相補正・ベースライン補正 | ✅ |
| 1D/2D 可視化 | ✅ |
| qNMR 積分・定量 | ✅ |
| 大規模検証 (354+ 実データ PASS, silent failure = 0) | ✅ |
| App Designer GUI | 将来 |
| MATLAB Web App Server 配信 | 将来 |

---

## Key Features

- **Vendor Agnostic**: JEOL (`.jdf`)、Bruker (`fid`/`ser` + `acqus`)、Varian (`.fid` フォルダ) を共通フォーマットで処理
- **全パーサー実装済み**: 3 ベンダー × 1D/2D、共通構造体 `nmrData` への正規化済み
- **Legacy Support**: サポート終了した旧 Varian/Agilent 製装置のデータを救済
- **壊れ耐性**: 欠損パラメータ・truncated FID・endian 不一致等の異常データに対して silent failure 0 件
- **大規模検証**: Bruker TopSpin 1.x–4.x / XWIN-NMR / JEOL Delta 5.x / Varian VnmrJ / DD2 の実データで検証済み

## Tech Stack

- MATLAB R2024b+、Signal Processing Toolbox、Curve Fitting Toolbox
- Python 3.11（特定処理のみ、`venv/` 隔離）

## Directory Structure

```
ProjectRoot/
├─ main_nmr.m              # 単一フロント入口（セクション実行）
├─ CLAUDE.md               # AI規約・アーキテクチャ・規約早見表
├─ PLAN.md                 # マイルストーン管理
├─ config/
│   └─ settings.example.json
├─ src/
│   ├─ +nmr/               # NMR 固有ロジック（MATLAB パッケージ）
│   │   ├─ +io/            # ベンダー別パーサー (nmr.io.loadVarian 等)
│   │   ├─ +processing/    # FFT・窓関数・位相補正・ベースライン補正
│   │   ├─ +visualization/ # プロット関数
│   │   ├─ +pipeline/      # オーケストレーション・成果物構築
│   │   └─ +util/          # ログヘルパー (nmr.util.log)
│   ├─ config/             # 設定ロード
│   └─ util/               # ログヘルパー・共通ユーティリティ
├─ data/
│   ├─ external/           # 外部NMR実データ (Git非追跡)
│   └─ list/               # サンプルデータリスト・マスタ情報
├─ result/
│   ├─ runs/               # 実行ごとの成果物 (Git非追跡)
│   ├─ batch/              # バッチ実行成果物 (Git非追跡)
│   └─ intermediate/       # 共有中間物 (Git非追跡)
├─ tests/
│   ├─ unit/               # matlab.unittest ベースの単体テスト
│   ├─ smoke/              # 実データ依存スモークテスト
│   ├─ regression/         # 代表 16 件の回帰テスト
│   └─ batch/              # 全件バッチ検証スクリプト
└─ docs/
    ├─ quickstart.md
    ├─ dev_history.md
    ├─ nmr_data_spec.md    # nmrData 構造体仕様書
    └─ release_process.md
```

## Quick Start

詳細は [docs/quickstart.md](docs/quickstart.md) を参照。

```matlab
% 1. パス設定
addpath(genpath("src"));

% 2. 各ベンダーデータ読み込み
nmrData = nmr.io.loadVarian("path/to/sample.fid");       % Varian
nmrData = nmr.io.loadBruker("path/to/bruker/1");          % Bruker
nmrData = nmr.io.loadJeol("path/to/sample.jdf");          % JEOL

% 3. 1D処理パイプライン
nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.3);
nmrData = nmr.processing.doFFT(nmrData);
nmr.visualization.plotSpectrum1D(nmrData);
```

## Key Conventions

- ロジックは `src/` 配下のみ。NMR固有ロジックは `src/+nmr/` パッケージ内に配置
- 全パーサーの出力は共通構造体 `nmrData` に正規化する
- 成果物は `result/runs/<YYYYMMDD_HHMMSS>/` に格納
- `result/` はGit追跡しない（`.gitkeep` のみ）
- ログは `nmr.util.log.info` / `.warn` / `.err` / `.progress` を使用（`fprintf` 禁止）

## Documents

| ファイル | 内容 |
|---|---|
| `PLAN.md` | マイルストーン・タスク管理 |
| `docs/quickstart.md` | 実行手順・FAQ |
| `docs/adr.md` | 設計決定記録 (ADR) |
| `docs/nmr_data_spec.md` | `nmrData` 構造体仕様 |
| `docs/release_process.md` | リリース手順 |
| `docs/batch_validation.md` | バッチ検証結果・カバレッジ行列 |
| `docs/data_inventory.md` | データ在庫・レジストリ管理 |
| `docs/log_format.md` | ログ形式仕様 |
| `docs/parser_investigation.md` | パーサーバグ調査 (M4.6) |

---

## License

MIT License. See [LICENSE](LICENSE) for details.

This project implements algorithms described in published academic papers.
See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for algorithm attributions.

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

Issue での報告・リクエストを歓迎します。詳細は [CONTRIBUTING.md](CONTRIBUTING.md) を専参照ください。

- **バグ報告**: 再現手順とMATLABバージョンを記載してください
- **新ベンダー/実験タイプ対応**: 対象データの形式と公開データベースでの入手先（あれば）を記載してください
- **解析手法リクエスト**: 実装してほしい処理・解析手法があれば Issue で提案してください

Pull Request も歓迎しますが、事前に Issue で方針を相談してください。
