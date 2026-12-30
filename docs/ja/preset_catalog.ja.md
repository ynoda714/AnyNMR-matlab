[← README](README.ja.md) | 🇬🇧 [English](../preset_catalog.md)

# Preset Catalog — nmr.processing.applyPreset

> **役割**: `nmr.processing.applyPreset` が適用する実験タイプ別パイプライン設定の一覧。
> 各プリセットの適用条件・パラメータ・使用例・注意事項を説明する。
>
> API リファレンス → [function_reference.ja.md](function_reference.ja.md)
> 自動化レベル定義 → [クイックスタート](quickstart.ja.md#自動化レベル)

---

## プリセット一覧

| プリセット名 | 対象実験タイプ (例) | 核種 | 次元 | 自動化レベル |
|---|---|---|---|:---:|
| [`standard_1H`](#standard_1h) | zg / zg30 / s2pul | ¹H | 1D | 🟢 Auto |
| [`water_suppressed_1H`](#water_suppressed_1h) | noesypr1d / presat / metnoesy / zgpr | ¹H | 1D | 🟡 Preset |
| [`standard_13C`](#standard_13c) | s2pul / dept135 | ¹³C | 1D | 🟡 Preset |
| [`high_res_1H`](#high_res_1h) | zg (高分解能 qNMR) | ¹H | 1D | 🟡 Preset |
| [`standard_19F`](#standard_19f) | 各種 ¹⁹F 実験 | ¹⁹F | 1D | 🟡 Preset |
| [`2D_homonuclear`](#2d_homonuclear) | COSY / NOESY / TOCSY | ¹H-¹H | 2D | 🟡 Preset |
| [`2D_heteronuclear`](#2d_heteronuclear) | HSQC / HMBC / ¹⁵N-HSQC | ¹H-X | 2D | 🟡 Preset |

---

## パイプライン概要

### 1D プリセット

```
applyWindow('em', lb=<preset>) → zeroFill(factor=<preset>) → doFFT
  → autoPhase(method=<preset>, nStart=<preset>, penalty=<preset>)
  → correctBaseline(method=<preset>)
  → pickPeaks(minProm=<preset>, excludeRegions=<preset>)
```

### 2D プリセット

```
applyWindow('em', lb=<preset>) → zeroFill(factor=<preset>) → doFFT2D
```

> **注**: 1D プリセットは、`method`・`nStart`・`penalty` が `autoPhase` の既定値（`'deriv'`、1、1）と違う場合だけ指定して渡す。既定値の場合は `autoPhase` がデータに応じて方式を選ぶ（群遅延を除いた JEOL の ¹⁹F 以外はピーク位相の当てはめ）。

> **注意**: 2D プリセットでは位相補正・ベースライン補正・ピーク検出は実行しない。
> 2D 位相補正は `autoPhaseF1` / `correctPhaseF1` を別途呼び出す。
> 2D クロスピーク検出は `detectCorrelations` を別途呼び出す。

---

## 各プリセット詳細

### `standard_1H`

**対象**: zg / zg30 / s2pul など、水抑制なし標準 ¹H 実験

| パラメータ | 値 | 関数 |
|---|---|---|
| lb | 0.3 Hz | `applyWindow('em', 'lb', 0.3)` |
| zeroFill factor | 2 | `zeroFill('factor', 2)` |
| phase method | `'deriv'` | `autoPhase('method','deriv')` |
| nStart | 1 | `autoPhase('nStart', 1)` |
| penalty | 1 | `autoPhase('penalty', 1)` |
| baseline method | `'poly'`, degree=2 | `correctBaseline('method','poly','degree',2)` |
| minProm | 0.01 | `pickPeaks('minProm', 0.01)` |
| excludeRegions | なし | — |

**使用例**:

```matlab
nmrData = nmr.io.loadBruker("path/to/bruker/1");
nmrData = nmr.processing.applyPreset(nmrData, 'standard_1H');
nmr.visualization.plotSpectrum1D(nmrData);
```

---

### `water_suppressed_1H`

**対象**: noesypr1d / presat / metnoesy / zgpr など、水抑制系 ¹H 実験

| パラメータ | 値 | 関数 |
|---|---|---|
| lb | 0.3 Hz | `applyWindow('em', 'lb', 0.3)` |
| zeroFill factor | 2 | `zeroFill('factor', 2)` |
| phase method | `'abs'` | `autoPhase('method','abs')` |
| nStart | 4 | `autoPhase('nStart', 4)` |
| penalty | 0.5 | `autoPhase('penalty', 0.5)` |
| baseline method | `'als'` | `correctBaseline('method','als')` |
| minProm | 0.001 | `pickPeaks('minProm', 0.001)` |
| excludeRegions | [4.2 5.2] ppm | `pickPeaks('excludeRegions', [4.2 5.2])` |

**可視化例** (applyPreset には含まれない):

```matlab
nmr.visualization.plotSpectrum1D(nmrData, 'YLimFraction', 0.1);
```

> `YLimFraction=0.1` は表示 ppm 範囲内の実強度の 0.1 分位点の 1.1 倍を
> y 軸上限にする。残留水ピークを切り詰められるが、目的のシグナルも切れる
> 場合があるため、データに合わせて値を調整する。上限が最小値以下なら軸は変更しない。

**使用例**:

```matlab
nmrData = nmr.io.loadBruker("path/to/presat/1");
nmrData = nmr.processing.applyPreset(nmrData, 'water_suppressed_1H');
nmr.visualization.plotSpectrum1D(nmrData, 'YLimFraction', 0.1);
```

**選定根拠**:
- `method='abs'` (|real(s)| のエントロピー最小化) は残留水ピーク優位スペクトルで
  `'deriv'` より局所最小値に落ちにくい。
- `nStart=4` は初期推定値に加えて 4 個の等間隔なゼロ次位相の開始点を使う。
  一次位相の開始値は変わらない。
- `excludeRegions=[4.2 5.2]` は水シグナル (4.7 ppm 付近) を minProm 計算から除外し、
  代謝物ピークを検出可能にする。

---

### `standard_13C`

**対象**: s2pul / dept135 など標準 ¹³C 実験

| パラメータ | 値 | 関数 |
|---|---|---|
| lb | 2.0 Hz | `applyWindow('em', 'lb', 2.0)` |
| zeroFill factor | 2 | `zeroFill('factor', 2)` |
| phase method | `'deriv'` | `autoPhase('method','deriv')` |
| nStart | 1 | `autoPhase('nStart', 1)` |
| penalty | 1 | `autoPhase('penalty', 1)` |
| baseline method | `'snip'` | `correctBaseline('method','snip')` |
| minProm | 0.01 | `pickPeaks('minProm', 0.01)` |
| excludeRegions | なし | — |

**使用例**:

```matlab
nmrData = nmr.io.loadVarian("path/to/sample.fid");
nmrData = nmr.processing.applyPreset(nmrData, 'standard_13C');
nmr.visualization.plotSpectrum1D(nmrData);
```

**選定根拠**:
- `lb=2.0 Hz` は ¹³C の典型的な線幅 (1–5 Hz) に合わせた標準値。
  ¹H (0.3 Hz) より大きいのは ¹³C の自然線幅・カップリングが広いため。
- `method='snip'` は疎なピーク分布 (¹³C は広い化学シフト範囲に少数のピーク) で
  安定したベースライン推定を与える (Ryan et al. 1988)。

---

### `high_res_1H`

**対象**: qNMR 用高分解能 ¹H 実験 (zg, 長時間取り込み)

| パラメータ | 値 | 関数 |
|---|---|---|
| lb | 0.1 Hz | `applyWindow('em', 'lb', 0.1)` |
| zeroFill factor | 4 | `zeroFill('factor', 4)` |
| phase method | `'abs'` | `autoPhase('method','abs')` |
| nStart | 2 | `autoPhase('nStart', 2)` |
| penalty | 1 | `autoPhase('penalty', 1)` |
| baseline method | `'poly'`, degree=5 | `correctBaseline('method','poly','degree',5)` |
| minProm | 0.005 | `pickPeaks('minProm', 0.005)` |
| excludeRegions | なし | — |

**使用例**:

```matlab
nmrData = nmr.io.loadBruker("path/to/qnmr/1");
nmrData = nmr.processing.applyPreset(nmrData, 'high_res_1H');
nmrData = nmr.processing.integrate(nmrData, [1.0 1.2; 7.1 7.5]);
```

**選定根拠**:
- `lb=0.1 Hz` は積分精度を最大化するため線幅の広がりを最小限に抑える。
- `factor=4` は qNMR に要求される高デジタル分解能を確保する。
- `degree=5` の多項式ベースラインは広い周波数範囲にわたるゆるやかな傾きを補正する。

---

### `standard_19F`

**対象**: 各種 ¹⁹F NMR 実験

| パラメータ | 値 | 関数 |
|---|---|---|
| lb | 1.0 Hz | `applyWindow('em', 'lb', 1.0)` |
| zeroFill factor | 2 | `zeroFill('factor', 2)` |
| phase method | `'deriv'` | `autoPhase('method','deriv')` |
| nStart | 1 | `autoPhase('nStart', 1)` |
| penalty | 1 | `autoPhase('penalty', 1)` |
| baseline method | `'snip'` | `correctBaseline('method','snip')` |
| minProm | 0.01 | `pickPeaks('minProm', 0.01)` |
| excludeRegions | なし | — |

**使用例**:

```matlab
nmrData = nmr.io.loadJeol("path/to/sample_19F.jdf");
nmrData = nmr.processing.applyPreset(nmrData, 'standard_19F');
nmr.visualization.plotSpectrum1D(nmrData);
```

**選定根拠**:
- `lb=1.0 Hz` は ¹⁹F の典型的な線幅に対応する中間値。
- `method='snip'` は ¹⁹F での広いスイープ幅と疎なピーク分布に適する。

---

### `2D_homonuclear`

**対象**: COSY / DQF-COSY / NOESY / TOCSY など同核 2D 実験

| パラメータ | 値 | 関数 |
|---|---|---|
| lb (F2) | 0.5 Hz | `applyWindow('em', 'lb', 0.5)` |
| zeroFill factor | 2 | `zeroFill('factor', 2)` |
| 2D FFT | FnMODE 自動判定 | `doFFT2D()` |

> 位相補正・ベースライン補正・ピーク検出は含まない。
> F1 位相補正が必要な場合: `nmr.processing.autoPhaseF1(nmrData)`
> クロスピーク検出: `nmr.processing.detectCorrelations(nmrData, 'Type','COSY')`

**使用例**:

```matlab
nmrData = nmr.io.loadBruker("path/to/cosy/1");
nmrData = nmr.processing.applyPreset(nmrData, '2D_homonuclear');
nmrData = nmr.processing.autoPhaseF1(nmrData);
nmr.visualization.plotContour2D(nmrData);
```

---

### `2D_heteronuclear`

**対象**: HSQC / HMBC / ¹⁵N-HSQC など異核 2D 実験

| パラメータ | 値 | 関数 |
|---|---|---|
| lb (F2) | 0.5 Hz | `applyWindow('em', 'lb', 0.5)` |
| zeroFill factor | 2 | `zeroFill('factor', 2)` |
| 2D FFT | FnMODE 自動判定 | `doFFT2D()` |

> 位相補正・ベースライン補正・ピーク検出は含まない。
> クロスピーク検出: `nmr.processing.detectCorrelations(nmrData, 'Type','HSQC')`

**使用例**:

```matlab
nmrData = nmr.io.loadVarian("path/to/hsqc.fid");
nmrData = nmr.processing.applyPreset(nmrData, '2D_heteronuclear');
nmrData = nmr.processing.detectCorrelations(nmrData, 'Type', 'HSQC');
nmr.visualization.plotContour2D(nmrData);
```

---

## 手動上書きパターン

プリセット適用後にパラメータを調整したい場合:

```matlab
% プリセットの位相補正をスキップして手動補正
nmrData = nmr.processing.applyPreset(nmrData, 'standard_1H', 'SkipPhase', true);
nmrData = nmr.processing.correctPhase(nmrData, ph0, ph1);

% FFT 済みのデータにベースライン補正とピーク検出を再適用
nmrData = nmr.processing.applyPreset(nmrData, 'water_suppressed_1H');
% → proc.isFT=true を自動検出して applyWindow/zeroFill/doFFT をスキップ
```

1D データでは `proc.isPhased` と `SkipPhase` がともに false なら自動位相補正も実行する。
`proc.isPhased` が true の場合、`SkipPhase=false` でも再位相補正は強制されない。
追加の補正には `correctPhase` を別途使う。

---

## 関連ドキュメント

| ファイル | 内容 |
|---|---|
| [function_reference.ja.md](function_reference.ja.md) | `applyPreset` API リファレンス |
| [algorithm_guide.ja.md](algorithm_guide.ja.md) | 各処理ステップのアルゴリズム根拠 |
| [compatibility_matrix.ja.md](compatibility_matrix.ja.md) | ベンダー×実験タイプ×自動化レベル詳細表 |
