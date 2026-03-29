# Quick Start Guide — AnyNMR

> バージョン: v1.1.0 (M3.9 FUE 完了) / 更新: 2026-04-01

---

## 前提条件

| 項目 | 内容 |
|---|---|
| MATLAB | R2025a 以降 |
| Toolbox | Signal Processing Toolbox, Curve Fitting Toolbox |
| `config/settings.json` | 任意。Quick Settings (Section 1) で上書きできるため、初回は不要 |
| NMR データ | JEOL (.jdf) / Bruker (fid+acqus) / Varian (.fid フォルダ) |

### MATLAB Online での使用

README の "Open in MATLAB Online" ボタンでリポジトリを MATLAB Drive にクローン。
NMR データは MATLAB Drive にアップロードしてから解析する。

---

## 実行モード

```
main_nmr.m
  ├─ Section 1: Setup         ← Quick Settings で即起動；コンフィグ上書き
  ├─ Section 2: Load Data     ← ベンダー自動判定 → nmrData 構築（ダイアログ対応）
  ├─ Section 3: Processing    ← 窓関数・FFT・位相補正（インタラクティブ UI）・ベースライン
  ├─ Section 4: Visualization ← スペクトル描画＋診断メッセージ＋ピーク表
  └─ Section 5: Export        ← 成果物保存
```

> 再現検証は `scripts/run_reproduction.m` に分離されています（`main_nmr.m` には含まれません）。

> ⚠️ 「Run」（F5）ではなく **「Run Section」（Ctrl+Enter）** を使うこと。  
> F5 で実行すると全セクションが評価されます。

---

## 手順

**Step 1. `main_nmr.m` の Section 1「Quick Settings」を編集する**

`config/settings.json` の編集は不要です。Section 1 のパラメータ行を直接書き換えてください：

```matlab
%% Section 1: Setup
% =========================================================
%  Quick Settings — Edit here then Run Section (Ctrl+Enter)
% =========================================================
NMR_DATA_PATH         = 'path/to/your/data';  % '' = フォルダ選択ダイアログ
NMR_WINDOW            = 'em';    % 'em' | 'gm' | 'sine' | 'matched' | 'none'
NMR_LINE_BROAD        = 0.3;     % LB (Hz)
NMR_AUTO_PHASE        = true;    % 自動位相補正
NMR_INTERACTIVE_PHASE = false;   % true = スライダー UI が開く (R2025a+)
NMR_BASELINE          = 'none';  % 'none' | 'snip' | 'als' | 'poly'
NMR_PEAK_PICKING      = true;    % ピーク検出
```

| Quick Settings 変数 | 説明 | 既定値 |
|---|---|---|
| `NMR_DATA_PATH` | データフォルダのパス。`''` でダイアログ起動 | `''` |
| `NMR_WINDOW` | 窓関数種別 | `'em'` |
| `NMR_LINE_BROAD` | EM / GM の LB (Hz) | `0.3` |
| `NMR_AUTO_PHASE` | 自動位相補正 | `true` |
| `NMR_INTERACTIVE_PHASE` | `true` でスライダー UI を開く（R2025a+） | `false` |
| `NMR_BASELINE` | ベースライン補正種別 | `'none'` |
| `NMR_PEAK_PICKING` | ピーク検出 | `true` |

> 高度な設定（matched フィルタのパラメータ等）は `config/settings.json` で行います。
> `config/settings.example.json` をコピーして使用してください。

**Step 2. main_nmr.m の各セクションを Run Section する**

MATLAB エディタ上で各セクション内にカーソルを置き、Ctrl+Enter で実行します。

**Step 3. 成果物を確認する**

```
result/runs/<YYYYMMDD_HHMMSS>/
  ├─ spectrum_1d.png       ← 1Dスペクトル画像
  ├─ fid_plot.png          ← FID プロット
  ├─ nmrData.mat           ← 処理済み構造体
  └─ run_meta.json         ← 実行メタデータ
```

---

## 個別パーサーの直接使用

```matlab
addpath(genpath("src"));

% Varian
nmrData = nmr.io.loadVarian("path/to/sample.fid");

% Bruker
nmrData = nmr.io.loadBruker("path/to/bruker/1");

% JEOL
nmrData = nmr.io.loadJeol("path/to/sample.jdf");
```

---

## Processing 関数の個別使用

```matlab
addpath(genpath("src"));
nmrData = nmr.io.loadVarian("path/to/sample.fid");

% 窓関数 → ゼロ充填 → FFT
nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.5);
nmrData = nmr.processing.zeroFill(nmrData, 'factor', 2);
nmrData = nmr.processing.doFFT(nmrData);

% 自動位相補正 → ベースライン補正
nmrData = nmr.processing.autoPhase(nmrData);
nmrData = nmr.processing.correctBaseline(nmrData, 'degree', 3);

% ピーク検出
nmrData = nmr.processing.pickPeaks(nmrData);
disp(nmrData.peaks.ppm);

% 化学シフト参照
nmrData = nmr.processing.setReference(nmrData, 0.0, 'peakPpm', 0.12);

% SNR 推定（診断用途）
nmrData = nmr.processing.estimateSNR(nmrData);
fprintf('SNR = %.1f\n', nmrData.proc.snr);
```

---

## 2D 処理 (M4)

```matlab
addpath(genpath("src"));

% 2D データの読み込み（ベンダー自動判定で 1D/2D を切り替え）
nmrData = nmr.io.loadBruker("path/to/bruker/2d_exp");

% 2D FFT (States/TPPI/QF/Echo-AntiEcho 自動検出)
nmrData = nmr.processing.doFFT2D(nmrData);

% 等高線プロット
nmr.visualization.plotContour2D(nmrData);
```

---

## qNMR 定量 (M4)

```matlab
% 1D 処理後の nmrData に対して:

% 積分領域指定 (ppm 範囲)
nmrData = nmr.processing.integrate(nmrData, [3.3 3.5; 7.2 7.6]);

% 定量算出
ref = struct('regionIdx',1, 'purity',0.99, 'mw',194.18, 'protons',3, 'knownConc_mM',5.0);
tgt = struct('regionIdx',2, 'mw',610.52, 'protons',2);
nmrData = nmr.processing.quantify(nmrData, ref, tgt);

% 定量パラメータ検証
nmrData = nmr.processing.validateQuant(nmrData, 'd1', 5.0, 't1max', 0.8);
```

```matlab
addpath(genpath('src')); addpath('tests/batch');

% 全データ (status=pending) を一括処理
run_batch_validation();

% 特定 ID のみ dry_run
run_batch_validation('ids', {'V001','B001','J001'}, 'dry_run', true);

% ベンダー・核種で絞り込み
run_batch_validation('filter_vendor', 'Bruker', 'filter_nucleus', '1H');
```

結果は `result/batch/<YYYYMMDD_HHMMSS>/` に出力されます：

```
result/batch/<timestamp>/
  ├─ batch_report.json   ← 全エントリーの pass/warn/fail と SNR
  ├─ <dataset_id>/
  │    └─ spectrum_1d.png   ← 可視化画像 (save_png=true の場合)
  └─ failures/
       └─ <id>_error.txt    ← 失敗時の診断ログ
```

**台帳ファイル**: `data/list/dataset_registry.csv` (551 エントリー)

```
dataset_id, vendor, instrument, software_version, nucleus, experiment, dim, source_dataset, rel_path, status, notes
V001, Varian, ...
B001–B006, Bruker TopSpin 2.1 (MTBLS1), ...
J001–J002, JEOL ECZ400S (Rutin), ...
XU001–XU120, Bruker TopSpin 3.2 (Xu et al. 1D, 118件), ...
```

---

## トラブルシューティング（FAQ）

**Q: パスエラーが出る**  
A: `main_nmr.m` を開いた状態で実行。プロジェクトルートが MATLAB カレントフォルダであることを確認。

**Q: 「ファイルが見つかりません」と出る**  
A: Varian の場合は `.fid` **フォルダ** を指定。フォルダ内に `fid` と `procpar` ファイルがあることを確認。

**Q: スペクトルが歪む / 位相がおかしい**  
A: 窓関数パラメータ（lb）の調整、位相補正の手動実行を試す。Bruker の場合は GRPDLY 値が正しく読み込まれているか確認。

**Q: 成果物が見つからない**  
A: `result/runs/` 配下の最新タイムスタンプフォルダを確認。

---

## ログ出力形式

```
[HH:MM:SS][INFO]  Loaded Varian data: /path/to/sample.fid (32768 pts)
[HH:MM:SS][INFO]  FFT completed, spectrum range: 12.5 to -2.5 ppm
[HH:MM:SS][WARN]  GRPDLY not found in acqus, using default
[HH:MM:SS][ERROR] Unsupported file format: /path/to/unknown
```
