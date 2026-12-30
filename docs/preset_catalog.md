[← README](../README.md) | 🇯🇵 [日本語](ja/preset_catalog.ja.md)

# Preset Catalog — nmr.processing.applyPreset

> **Purpose**: A catalog of experiment-specific pipeline settings applied by `nmr.processing.applyPreset`.
> It describes the applicability, parameters, examples, and notes for each preset.
>
> API reference → [function_reference.md](function_reference.md)
> Automation level definitions → [quickstart.md](quickstart.md#automation-levels)

---

## Preset List

| Preset name | Target experiment types (examples) | Nucleus | Dimension | Automation level |
|---|---|---|---|:---:|
| [`standard_1H`](#standard_1h) | zg / zg30 / s2pul | ¹H | 1D | 🟢 Auto |
| [`water_suppressed_1H`](#water_suppressed_1h) | noesypr1d / presat / metnoesy / zgpr | ¹H | 1D | 🟡 Preset |
| [`standard_13C`](#standard_13c) | s2pul / dept135 | ¹³C | 1D | 🟡 Preset |
| [`high_res_1H`](#high_res_1h) | zg (high-resolution qNMR) | ¹H | 1D | 🟡 Preset |
| [`standard_19F`](#standard_19f) | Various ¹⁹F experiments | ¹⁹F | 1D | 🟡 Preset |
| [`2D_homonuclear`](#2d_homonuclear) | COSY / NOESY / TOCSY | ¹H-¹H | 2D | 🟡 Preset |
| [`2D_heteronuclear`](#2d_heteronuclear) | HSQC / HMBC / ¹⁵N-HSQC | ¹H-X | 2D | 🟡 Preset |

---

## Pipeline Overview

### 1D Presets

```
applyWindow('em', lb=<preset>) → zeroFill(factor=<preset>) → doFFT
  → autoPhase(method=<preset>, nStart=<preset>, penalty=<preset>)
  → correctBaseline(method=<preset>)
  → pickPeaks(minProm=<preset>, excludeRegions=<preset>)
```

### 2D Presets

```
applyWindow('em', lb=<preset>) → zeroFill(factor=<preset>) → doFFT2D
```

> **Note**: in 1D presets, `method`, `nStart` and `penalty` are passed to `autoPhase` only when they differ from its defaults (`'deriv'`, 1, 1). With default values `autoPhase` chooses its method for the data: JEOL spectra without their group delay (except ¹⁹F) are phased by the peak-phase fit.

> **Note**: 2D presets do not perform phase correction, baseline correction, or peak picking.
> Call `autoPhaseF1` / `correctPhaseF1` separately for 2D phase correction.
> Call `detectCorrelations` separately for 2D cross-peak detection.

---

## Preset Details

### `standard_1H`

**Target**: Standard ¹H experiments without water suppression, such as zg / zg30 / s2pul

| Parameter | Value | Function |
|---|---|---|
| lb | 0.3 Hz | `applyWindow('em', 'lb', 0.3)` |
| zeroFill factor | 2 | `zeroFill('factor', 2)` |
| phase method | `'deriv'` | `autoPhase('method','deriv')` |
| nStart | 1 | `autoPhase('nStart', 1)` |
| penalty | 1 | `autoPhase('penalty', 1)` |
| baseline method | `'poly'`, degree=2 | `correctBaseline('method','poly','degree',2)` |
| minProm | 0.01 | `pickPeaks('minProm', 0.01)` |
| excludeRegions | None | — |

**Example**:

```matlab
nmrData = nmr.io.loadBruker("path/to/bruker/1");
nmrData = nmr.processing.applyPreset(nmrData, 'standard_1H');
nmr.visualization.plotSpectrum1D(nmrData);
```

---

### `water_suppressed_1H`

**Target**: Water-suppressed ¹H experiments, such as noesypr1d / presat / metnoesy / zgpr

| Parameter | Value | Function |
|---|---|---|
| lb | 0.3 Hz | `applyWindow('em', 'lb', 0.3)` |
| zeroFill factor | 2 | `zeroFill('factor', 2)` |
| phase method | `'abs'` | `autoPhase('method','abs')` |
| nStart | 4 | `autoPhase('nStart', 4)` |
| penalty | 0.5 | `autoPhase('penalty', 0.5)` |
| baseline method | `'als'` | `correctBaseline('method','als')` |
| minProm | 0.001 | `pickPeaks('minProm', 0.001)` |
| excludeRegions | [4.2 5.2] ppm | `pickPeaks('excludeRegions', [4.2 5.2])` |

**Visualization example** (not included in applyPreset):

```matlab
nmr.visualization.plotSpectrum1D(nmrData, 'YLimFraction', 0.1);
```

> `YLimFraction=0.1` sets the upper y-axis bound to 1.1 times the 0.1 quantile
> of real intensities in the visible ppm range. It can clip the residual water peak,
> but may also clip signals of interest; adjust the fraction for the data. The axis
> is unchanged if the resulting upper bound is not greater than the minimum.

**Example**:

```matlab
nmrData = nmr.io.loadBruker("path/to/presat/1");
nmrData = nmr.processing.applyPreset(nmrData, 'water_suppressed_1H');
nmr.visualization.plotSpectrum1D(nmrData, 'YLimFraction', 0.1);
```

**Selection rationale**:
- `method='abs'` (entropy minimization of |real(s)|) is less prone to local minima than
  `'deriv'` in spectra dominated by residual water peaks.
- `nStart=4` adds four evenly spaced zero-order phase starting points to the initial
  estimate; the first-order starting value is unchanged.
- `excludeRegions=[4.2 5.2]` excludes the water signal (around 4.7 ppm) from the minProm calculation,
  enabling detection of metabolite peaks.

---

### `standard_13C`

**Target**: Standard ¹³C experiments, such as s2pul / dept135

| Parameter | Value | Function |
|---|---|---|
| lb | 2.0 Hz | `applyWindow('em', 'lb', 2.0)` |
| zeroFill factor | 2 | `zeroFill('factor', 2)` |
| phase method | `'deriv'` | `autoPhase('method','deriv')` |
| nStart | 1 | `autoPhase('nStart', 1)` |
| penalty | 1 | `autoPhase('penalty', 1)` |
| baseline method | `'snip'` | `correctBaseline('method','snip')` |
| minProm | 0.01 | `pickPeaks('minProm', 0.01)` |
| excludeRegions | None | — |

**Example**:

```matlab
nmrData = nmr.io.loadVarian("path/to/sample.fid");
nmrData = nmr.processing.applyPreset(nmrData, 'standard_13C');
nmr.visualization.plotSpectrum1D(nmrData);
```

**Selection rationale**:
- `lb=2.0 Hz` is a standard value matched to typical ¹³C linewidths (1–5 Hz).
  It is larger than for ¹H (0.3 Hz) because ¹³C has broader natural linewidths and coupling.
- `method='snip'` provides stable baseline estimation for sparse peak distributions
  (¹³C has few peaks over a wide chemical shift range) (Ryan et al. 1988).

---

### `high_res_1H`

**Target**: High-resolution ¹H experiments for qNMR (zg, long acquisition)

| Parameter | Value | Function |
|---|---|---|
| lb | 0.1 Hz | `applyWindow('em', 'lb', 0.1)` |
| zeroFill factor | 4 | `zeroFill('factor', 4)` |
| phase method | `'abs'` | `autoPhase('method','abs')` |
| nStart | 2 | `autoPhase('nStart', 2)` |
| penalty | 1 | `autoPhase('penalty', 1)` |
| baseline method | `'poly'`, degree=5 | `correctBaseline('method','poly','degree',5)` |
| minProm | 0.005 | `pickPeaks('minProm', 0.005)` |
| excludeRegions | None | — |

**Example**:

```matlab
nmrData = nmr.io.loadBruker("path/to/qnmr/1");
nmrData = nmr.processing.applyPreset(nmrData, 'high_res_1H');
nmrData = nmr.processing.integrate(nmrData, [1.0 1.2; 7.1 7.5]);
```

**Selection rationale**:
- `lb=0.1 Hz` minimizes line broadening to maximize integration accuracy.
- `factor=4` provides the high digital resolution required for qNMR.
- A polynomial baseline with `degree=5` corrects gradual slopes over a wide frequency range.

---

### `standard_19F`

**Target**: Various ¹⁹F NMR experiments

| Parameter | Value | Function |
|---|---|---|
| lb | 1.0 Hz | `applyWindow('em', 'lb', 1.0)` |
| zeroFill factor | 2 | `zeroFill('factor', 2)` |
| phase method | `'deriv'` | `autoPhase('method','deriv')` |
| nStart | 1 | `autoPhase('nStart', 1)` |
| penalty | 1 | `autoPhase('penalty', 1)` |
| baseline method | `'snip'` | `correctBaseline('method','snip')` |
| minProm | 0.01 | `pickPeaks('minProm', 0.01)` |
| excludeRegions | None | — |

**Example**:

```matlab
nmrData = nmr.io.loadJeol("path/to/sample_19F.jdf");
nmrData = nmr.processing.applyPreset(nmrData, 'standard_19F');
nmr.visualization.plotSpectrum1D(nmrData);
```

**Selection rationale**:
- `lb=1.0 Hz` is an intermediate value corresponding to typical ¹⁹F linewidths.
- `method='snip'` is suitable for the wide sweep width and sparse peak distribution of ¹⁹F.

---

### `2D_homonuclear`

**Target**: Homonuclear 2D experiments, such as COSY / DQF-COSY / NOESY / TOCSY

| Parameter | Value | Function |
|---|---|---|
| lb (F2) | 0.5 Hz | `applyWindow('em', 'lb', 0.5)` |
| zeroFill factor | 2 | `zeroFill('factor', 2)` |
| 2D FFT | Automatic FnMODE detection | `doFFT2D()` |

> Phase correction, baseline correction, and peak picking are not included.
> If F1 phase correction is needed: `nmr.processing.autoPhaseF1(nmrData)`
> Cross-peak detection: `nmr.processing.detectCorrelations(nmrData, 'Type','COSY')`

**Example**:

```matlab
nmrData = nmr.io.loadBruker("path/to/cosy/1");
nmrData = nmr.processing.applyPreset(nmrData, '2D_homonuclear');
nmrData = nmr.processing.autoPhaseF1(nmrData);
nmr.visualization.plotContour2D(nmrData);
```

---

### `2D_heteronuclear`

**Target**: Heteronuclear 2D experiments, such as HSQC / HMBC / ¹⁵N-HSQC

| Parameter | Value | Function |
|---|---|---|
| lb (F2) | 0.5 Hz | `applyWindow('em', 'lb', 0.5)` |
| zeroFill factor | 2 | `zeroFill('factor', 2)` |
| 2D FFT | Automatic FnMODE detection | `doFFT2D()` |

> Phase correction, baseline correction, and peak picking are not included.
> Cross-peak detection: `nmr.processing.detectCorrelations(nmrData, 'Type','HSQC')`

**Example**:

```matlab
nmrData = nmr.io.loadVarian("path/to/hsqc.fid");
nmrData = nmr.processing.applyPreset(nmrData, '2D_heteronuclear');
nmrData = nmr.processing.detectCorrelations(nmrData, 'Type', 'HSQC');
nmr.visualization.plotContour2D(nmrData);
```

---

## Manual Override Patterns

To adjust parameters after applying a preset:

```matlab
% Skip preset phase correction and correct manually
nmrData = nmr.processing.applyPreset(nmrData, 'standard_1H', 'SkipPhase', true);
nmrData = nmr.processing.correctPhase(nmrData, ph0, ph1);

% Reapply baseline correction and peak picking to Fourier-transformed data
nmrData = nmr.processing.applyPreset(nmrData, 'water_suppressed_1H');
% → Automatically detects proc.isFT=true and skips applyWindow/zeroFill/doFFT
```

For 1D data, automatic phasing also runs if `proc.isPhased` is false and
`SkipPhase` is false. If `proc.isPhased` is true, `SkipPhase=false` does not
force rephasing; use `correctPhase` separately for an additional correction.

---

## Related Documents

| File | Description |
|---|---|
| [function_reference.md](function_reference.md) | `applyPreset` API reference |
| [algorithm_guide.md](algorithm_guide.md) | Algorithmic rationale for each processing step |
| [compatibility_matrix.md](compatibility_matrix.md) | Detailed vendor × experiment type × automation level table |
