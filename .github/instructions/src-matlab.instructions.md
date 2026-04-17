---
applyTo: "src/**/*.m"
---

## Build & Run

```matlab
% パス設定（main スクリプトが自動実行）
addpath(genpath("src"));

% フロント実行（MATLAB Run Section で段階実行）
main_nmr

% 個別パーサーの直接呼び出し例
nmrData = nmr.io.loadVarian("path/to/sample.fid");
nmrData = nmr.io.loadBruker("path/to/bruker/1");
nmrData = nmr.io.loadJeol("path/to/sample.jdf");

% 基本処理パイプライン
nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.5);
nmrData = nmr.processing.zeroFill(nmrData, 'factor', 2);
nmrData = nmr.processing.doFFT(nmrData);
nmrData = nmr.processing.autoPhase(nmrData);
nmrData = nmr.processing.correctBaseline(nmrData, 'degree', 3);
nmrData = nmr.processing.pickPeaks(nmrData);
nmrData = nmr.processing.setReference(nmrData, 0.0, 'peakPpm', 0.12);
```

> qNMR / ML / Relaxation / DOSY の API は `docs/function_reference.md` を参照。

## Logging Convention

| 関数 | 用途 |
|---|---|
| `nmr.util.log.info(msg, ...)` | 通常情報 |
| `nmr.util.log.warn(msg, ...)` | 警告 |
| `nmr.util.log.err(msg, ...)` | エラー |
| `nmr.util.log.debug(msg, ...)` | パーサー内部詳細（`NMR_LOG_VERBOSE=1` 時のみ）|
| `nmr.util.log.print(msg, ...)` | タイムスタンプなし（テーブル・サマリー用）|
| `nmr.util.log.progress(i,n,label)` | ループ進捗 |

書式: `[HH:MM:SS][LEVEL] メッセージ`。`msg` は `sprintf` 書式対応。詳細: `docs/log_format.md`

## 成果物ディレクトリ（makeRunDir）

| 実行種別 | 保存先 | `makeRunDir` 呼び出し例 |
|---|---|---|
| 通常実行 (`main_nmr.m`) | `result/runs/<ts>/` | `makeRunDir()` |
| スモークテスト | `result/runs/<ts>_smoke_<name>/` | `makeRunDir('Prefix','smoke_<name>')` |
| 回帰テスト PNG | `result/runs/<ts>_regression/` | `makeRunDir('Prefix','regression')` |
| 再現検証 (`runReproduction`) | `result/runs/<ts>_reproduction/` | `makeRunDir('Prefix','reproduction')` |
| バッチ検証 | `result/batch/<ts>/` | `makeRunDir('Prefix','...','BaseDir','result/batch')` |
| 共有中間物 | `result/intermediate/` | (固定パス、上書き前提) |

## アルゴリズム文書化規約

- 新関数を `src/+nmr/` に追加する際は `docs/algorithm_guide.md` の該当セクションを同時更新する
- 記載内容: アルゴリズムの数学的定義、引用文献、パラメータ選択の根拠
- テスト追加時は合成データの生成条件・検証閾値の科学的根拠を `algorithm_guide.md` に明記する
- `function_reference.md` = シグネチャ・使い方、`algorithm_guide.md` = なぜそう動くか・テストの意味
- 可視化・ユーティリティ等アルゴリズムを持たない関数も、設計意図・テスト戦略を簡潔に記載する

## ADR 準拠ルール

- `nmrData` のフィールド追加・命名変更を伴う実装を行う前に、`docs/adr.md` の関連 ADR を確認する
- ADR の決定と異なる実装が必要な場合、**先に ADR を rev.N で改訂**してから実装する。事後改訂は禁止
- マイルストーン完了時に `grep` ベースの命名パターン検査を実行し、ADR との整合を確認する
- 構造テスト `TestNmrDataConvention.m` が回帰テストに含まれ、命名逸脱を自動検出する

## 設定・Python

- 設定優先順位: 環境変数 > `config/settings.json` > デフォルト値
- 環境変数命名: `NMR_<SECTION>_<KEY>` (例: `NMR_INPUT_DATA_PATH`)
- Python は repo-local `venv/` のみ使用。入口は常に MATLAB から呼び出す構成を維持する
