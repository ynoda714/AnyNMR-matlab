# AnyNMR

🇬🇧 [English](../../README.md)

**Bruker・Varian・JEOL の NMR データを MATLAB で開く。**

[![Open in MATLAB Online](https://www.mathworks.com/images/responsive/global/open-in-matlab-online.svg)](https://matlab.mathworks.com/open/github/v1?repo=ynoda714/AnyNMR-matlab&file=main_nmr.m)

> *個人の余暇プロジェクトです。MathWorks とは無関係です。結果は利用者自身で確認してください。*

![NMR Analyzer App](../assets/app_gui.png)

## これは何か

AnyNMR は NMR の生データを読み込み、共通の MATLAB 構造体（`nmrData`）にそろえて、FFT からピーク検出、定量、多変量解析までを行います。

- **複数ベンダーを同じ手順で扱う。** 古いアーカイブを含め、どの装置で測ったデータでも同じ処理関数を使います。
- **FID から処理する。** Bruker、Varian、JEOL のデータは、ベンダーのソフトで処理済みのスペクトルを読まず、FFT 以降をここでやり直します。
- **365 件を超える実データで検証。** 対応の度合いはベンダー、核種、実験によって違います（下記）。
- **R2026b（Windows デスクトップ）でテスト済み。**

想定する読者は、MATLAB を使う研究者と学生、複数ベンダーのデータを扱う共通機器室の担当者です。

## 対応範囲

| 形式 | 1D | 2D | 備考 |
|---|:---:|:---:|---|
| Bruker（`fid` / `ser` + `acqus`） | ✅ | ✅ | TopSpin、XWIN-NMR |
| Varian / Agilent（`.fid` フォルダ） | ✅ | ✅ | |
| JEOL Delta（`.jdf`） | ✅ | ✅ | 2D は検証済みの実験の種類が少ない |
| JCAMP-DX（`.jdx`、`.dx`） | ⚠️ | — | 仕様のテストファイルのみで検証 |
| nmrML（`.nmrML`） | ⚠️ | — | 仕様のテストファイルのみで検証 |

✅ 実データで検証済み ／ ⚠️ 装置が出力したファイルでは未検証 ／ — 非対応

核種、実験の種類、処理機能、未対応の項目は[対応表](compatibility_matrix.ja.md)にまとめています。

## 必要なもの

| 項目 | デスクトップ | MATLAB Online |
|---|---|---|
| MATLAB | R2026b | R2026b |
| Signal Processing Toolbox | ピーク検出 | 同じ |
| Curve Fitting Toolbox | ピーク・緩和・DOSY のフィッティング | 同じ |
| Statistics and Machine Learning Toolbox | PCA、PLS-DA | 同じ |

古い版でも起動できる場合はありますが、動作確認はしていません。

## はじめ方

小さな合成データ（1D と COSY）を `data/sample/` に同梱しているので、手元にデータがなくても試せます。

### MATLAB Online

1. 上の **Open in MATLAB Online** をクリックします。このリポジトリのコピーが開きます。
2. 下のアプリかコードを実行します。

### デスクトップ

1. クローンします: `git clone https://github.com/ynoda714/AnyNMR-matlab.git`
2. MATLAB で、リポジトリのルートを現在のフォルダーにします。
3. 下のアプリかコードを実行します。

### アプリ

```matlab
addpath(genpath("src"));
nmr.app.NmrAnalyzerApp
```

アプリで `data/sample/bruker_1h/1` フォルダーを読み込み、タブを左から順に進めます。

### コード

```matlab
addpath(genpath("src"));

% 1D
nmrData = nmr.io.loadAuto("data/sample/bruker_1h/1");
nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.3);
nmrData = nmr.processing.zeroFill(nmrData, 'factor', 2);
nmrData = nmr.processing.doFFT(nmrData);
nmrData = nmr.processing.autoPhase(nmrData);
nmrData = nmr.processing.correctBaseline(nmrData);
nmrData = nmr.processing.pickPeaks(nmrData);
nmr.visualization.plotSpectrum1D(nmrData);

% 2D COSY
cosy = nmr.io.loadAuto("data/sample/bruker_cosy/1");
cosy = nmr.processing.doFFT2D(cosy);
nmr.visualization.plotContour2D(cosy);
```

`main_nmr.m` ではデータをセクションごとに処理して結果を保存できます（**セクションの実行**、Ctrl+Enter を使います）。ベースライン補正は既定でオフです。使う場合は第 1 節の `NMR_BASELINE` を設定します。2D データでは 2D FFT、等高線図、出力だけを行います。詳しくは[クイックスタート](quickstart.ja.md)を参照してください。

## 自分のデータを読む

`nmr.io.loadAuto` はパスから形式を判定します。

| 形式 | 指定するパス |
|---|---|
| Bruker | `acqus` がある実験フォルダー（例: `sample/1`） |
| Varian / Agilent | `fid` と `procpar` があるフォルダー |
| JEOL | `.jdf` ファイル |
| JCAMP-DX、nmrML | ファイル |

読み込み関数を指定する場合は `nmr.io.loadBruker`、`loadVarian`、`loadJeol`、`loadJcampDx`、`loadNmrMl` を使います。データは Git の対象外の `data/external/` に置くか、任意の場所に置けます。

既定の設定は標準的な ¹H スペクトル向けです。水抑制、¹³C、¹⁹F、2D のデータは別の設定が必要です。[プリセット一覧](preset_catalog.ja.md)を参照してください。

## パッケージ

| パッケージ | 内容 |
|---|---|
| `nmr.io` | ベンダー形式と公開形式の読み込み、JSON / JCAMP-DX / nmrML の書き出し |
| `nmr.processing` | 窓関数、FFT、位相、ベースライン、ピーク、積分、qNMR |
| `nmr.visualization` | 1D、FID、2D 等高線、DOSY の描画、図の書き出し |
| `nmr.ml` | 特徴量の表、PCA、PLS-DA |
| `nmr.relax` | T1、T2、DOSY のフィッティング |
| `nmr.util`、`nmr.pipeline` | ログ、形式の判定、実行フォルダー |

引数と戻り値は[関数リファレンス](function_reference.ja.md)を参照してください。

## ディレクトリ構成

```
main_nmr.m      入口。セクションごとに実行する
scripts/        quick_look、使用例、サンプルデータの生成
src/+nmr/       NMR の関数とアプリ
src/config/     設定の読み込み
mlapp/          アプリの .mlapp 版
config/         設定ファイルの見本
tests/          単体・smoke・回帰テスト
data/sample/    合成サンプルデータ
data/external/  自分のデータ（Git の対象外）
docs/           文書（日本語は docs/ja/）
result/         実行ごとの出力（Git の対象外）
```

## 制限、データ、ライセンス

**制限**

- 特徴量の表、PCA、PLS-DA は 1D スペクトルのみです。
- 2D データのベースライン補正と積分はできません。
- 公開された生データがないため、未検証の核種と実験があります。[データの提供](../../CONTRIBUTING.md)を歓迎します。

**データ。** このリポジトリに実測の NMR データは含まれません（合成サンプルのみ）。ツールはデータを外部に送信しません。

**ライセンス。** [MIT License](../../LICENSE)。アルゴリズムの出典は [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md) に記載しています。

**貢献。** 不具合の報告と要望は Issue で受け付けます。プルリクエストは、先に Issue で相談してください。[CONTRIBUTING.md](../../CONTRIBUTING.md) を参照してください。

## 文書の一覧

| やりたいこと | 日本語 | English |
|---|---|---|
| 手順と FAQ を知る | [クイックスタート](quickstart.ja.md) | [Quick start](../quickstart.md) |
| 検証状況を調べる | [対応表](compatibility_matrix.ja.md) | [Compatibility matrix](../compatibility_matrix.md) |
| 実験に合う設定を選ぶ | [プリセット一覧](preset_catalog.ja.md) | [Preset catalog](../preset_catalog.md) |
| 関数を探す | [関数カタログ](function_catalog.ja.md) | [Function catalog](../function_catalog.md) |
| 引数と戻り値を知る | [関数リファレンス](function_reference.ja.md) | [Function reference](../function_reference.md) |
| 計算の根拠を知る | [アルゴリズム解説](algorithm_guide.ja.md) | [Algorithm guide](../algorithm_guide.md) |
| テストの内容を知る | [テストカタログ](test_catalog.ja.md) | [Test catalog](../test_catalog.md) |
| 変更点を知る | [変更履歴](CHANGELOG.ja.md) | [Changelog](../../CHANGELOG.md) |
