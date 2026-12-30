[← README](README.ja.md) | 🇬🇧 [English](../quickstart.md)

# Quick Start Guide — AnyNMR

> バージョン: v2.0.0 / 更新: 2026-12-29

---

## 前提条件

| 項目 | 内容 |
|---|---|
| MATLAB | R2026b |
| Toolbox | Signal Processing Toolbox, Curve Fitting Toolbox, Statistics and Machine Learning Toolbox |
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
NMR_DATA_PATH         = 'path/to/your/data';  % '' = 設定パスまたはダイアログ
NMR_WINDOW            = 'em';    % 'em' | 'gm' | 'sine' | 'matched' | 'none'
NMR_LINE_BROAD        = 0.3;     % LB (Hz)
NMR_AUTO_PHASE        = true;    % 自動位相補正
NMR_INTERACTIVE_PHASE = false;   % true = スライダー UI が開く
NMR_BASELINE          = 'none';  % 'none' | 'snip' | 'als' | 'poly'
NMR_PEAK_PICKING      = true;    % ピーク検出
```

| Quick Settings 変数 | 説明 | 既定値 |
|---|---|---|
| `NMR_DATA_PATH` | データのパス。`''` なら設定のパスを使用し、それも空ならダイアログを開く（`.jdf` ファイルかフォルダを選択） | `''` |
| `NMR_WINDOW` | 窓関数種別 | `'em'` |
| `NMR_LINE_BROAD` | EM / GM の LB (Hz) | `0.3` |
| `NMR_AUTO_PHASE` | 自動位相補正 | `true` |
| `NMR_INTERACTIVE_PHASE` | `true` でスライダー UI を開く | `false` |
| `NMR_BASELINE` | ベースライン補正種別 | `'none'` |
| `NMR_PEAK_PICKING` | ピーク検出 | `true` |

> 高度な設定（matched フィルタのパラメータ等）は `config/settings.json` で行います。
> `config/settings.example.json` をコピーして使用してください。

**Step 2. main_nmr.m の各セクションを Run Section する**

MATLAB エディタ上で各セクション内にカーソルを置き、Ctrl+Enter で実行します。

**Step 3. 成果物を確認する**

```
result/runs/<YYYYMMDD_HHMMSS>/
  ├─ spectrum.png          ← 1Dスペクトル画像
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

## 2D 処理

```matlab
addpath(genpath("src"));

% 2D データの読み込み
nmrData = nmr.io.loadBruker("path/to/bruker/2d_exp");

% 2D FFT（読み込まれた fnmode_f1 を使用）
nmrData = nmr.processing.doFFT2D(nmrData);

% 等高線プロット
nmr.visualization.plotContour2D(nmrData);
```

---

## qNMR 定量

```matlab
% 1D 処理後、積分領域がまだ登録されていない nmrData に対して:

% 積分領域指定 (ppm 範囲)
nmrData = nmr.processing.integrate(nmrData, [3.3 3.5; 7.2 7.6]);

% 純度を算出（例の領域と値は測定データに置き換える）
ref = struct('region_idx',1, 'nH',6, 'mw',94.13, 'purity',0.999, 'mass_mg',5.23, 'name','DMSO2');
tgt = struct('region_idx',2, 'nH',1, 'mw',610.52, 'mass_mg',3.08, 'name','Rutin');
nmrData = nmr.processing.quantify(nmrData, ref, tgt);

% 定量パラメータ検証
nmrData = nmr.processing.validateQuant(nmrData, 'd1', 5.0, 't1max', 0.8);
```


---

## 自動化レベル

必要な設定は実験の種類で変わります。

| レベル | 意味 | 例 |
|---|---|---|
| 🟢 **Auto** | 既定の設定で動く | 標準的な ¹H（zg / zg30） |
| 🟡 **Preset** | `applyPreset` を 1 回呼ぶ | 水抑制、¹³C、¹⁹F、2D |
| 🔵 **Manual** | データごとのパラメータが必要 | 積分範囲、qNMR、基準合わせ |

```matlab
nmrData = nmr.io.loadBruker("path/to/bruker/1");
nmrData = nmr.processing.applyPreset(nmrData, 'water_suppressed_1H');
nmr.visualization.plotSpectrum1D(nmrData, 'YLimFraction', 0.1);
```

各プリセットの設定 → [プリセット一覧](preset_catalog.ja.md)

---

## 一括変換

```matlab
addpath(genpath("src"));

fidDirs = dir("path/to/archive/**/*.fid");      % Varian の .fid フォルダーをすべて探す
outDir  = nmr.pipeline.makeRunDir('Prefix', 'batch');
for k = 1:numel(fidDirs)
    nmrData = nmr.io.loadVarian(fullfile(fidDirs(k).folder, fidDirs(k).name));
    nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.5);
    nmrData = nmr.processing.doFFT(nmrData);
    nmrData = nmr.processing.autoPhase(nmrData);
    nmr.io.exportJson(nmrData, fullfile(outDir, sprintf('sample_%03d.json', k)));
end
```

---

## 特徴量の表と PCA

```matlab
addpath(genpath("src"));

dirs = ["path/to/sample_A/1", "path/to/sample_B/1", "path/to/sample_C/1"];
dataArr = cell(size(dirs));
for k = 1:numel(dirs)
    d = nmr.io.loadAuto(dirs(k));
    d = nmr.processing.applyWindow(d, 'em');
    d = nmr.processing.doFFT(d);
    d = nmr.processing.autoPhase(d);
    dataArr{k} = nmr.processing.correctBaseline(d);
end

T      = nmr.ml.buildFeatureMatrix([dataArr{:}]);   % 等幅ビニング + PQN
result = nmr.ml.runPCA(T);                          % result.score, result.coeff, result.explained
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

例（値はデータによって異なります）：

```
[HH:MM:SS][INFO] Varian data loaded: /path/to/sample.fid (32768 pts x 1 blocks, 1H, 400.0 MHz, dim=1)
[HH:MM:SS][INFO] doFFT: FFT applied (32768 pts)
[HH:MM:SS][WARN] acqus: DTYPA not found; defaulting to int32 (DTYPA=0). Float64 instruments may produce garbled FID.
```

`nmr.io.loadAuto` に不明な形式を渡すと、ログではなくエラーが発生します。Bruker の GRPDLY が欠落または正でない場合は警告せずに 0 に設定されます。
