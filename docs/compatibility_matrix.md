[← README](../README.md) | 🇯🇵 [日本語](ja/compatibility_matrix.ja.md)

# Compatibility Matrix — AnyNMR

> **Purpose**: Detailed matrix of vendor × nucleus × experiment type × feature — validation status
> and automation levels. The detailed counterpart to the support table in README.
>
> Legend:
> - **✅** = Validated on real data
> - **⚠️** = Works but has known limitations or caveats
> - **⬜** = Implemented but not yet validated (or validation in progress)
> - **❌** = Not supported
> - **❄️** = Frozen (no implementation or validation planned)
> - Automation: **🟢 Auto** / **🟡 Preset** / **🔵 Manual**
>
> Preset configuration list → [preset_catalog.md](preset_catalog.md)

---

## 1. Vendor × Basic Features

| Feature | Bruker | Varian/Agilent | JEOL Delta | JCAMP-DX | nmrML |
|---|:---:|:---:|:---:|:---:|:---:|
| 1D FID loading | ✅ | ✅ | ✅ | ⚠️ | ⚠️ |
| 1D spectrum loading | N/A¹ | N/A¹ | N/A¹ | ⚠️ | ⚠️ |
| 2D FID loading | ✅ | ✅ | ✅ | ❌ | ❌ |
| `params.bf` acquisition | ✅ | ✅ | ✅ | ⚠️ | ⚠️ |
| `params.sw_hz` acquisition | ✅ | ✅ | ✅ | ⚠️ | ⚠️ |
| `params.nucleus` acquisition | ✅ | ✅ | ✅ | ⚠️ | ⚠️ |
| `params.grpdly` acquisition | ✅ | N/A | ✅ | N/A | N/A |
| F1 parameter acquisition (2D) | ✅ | ✅ | ✅ | ❌ | ❌ |
| DOSY parameter acquisition | ✅ | ✅ | ⬜ | ❌ | ❌ |
| `validateNmrData` PASS | ✅ | ✅ | ✅ | ⚠️ | ⚠️ |

> ¹ Only the FID (raw data) is read from vendor formats. FFT and subsequent steps are performed by this tool.
> **JCAMP-DX / nmrML ⚠️**: verified with specification test files and synthetic files only, not with files written by an instrument.

---

## 2. Nucleus × Vendor × Validation Status

| Nucleus | Larmor (MHz/T) | Bruker | Varian | JEOL | JCAMP-DX | Notes |
|---|---|:---:|:---:|:---:|:---:|---|
| **¹H** | 42.577 | ✅ | ✅ | ✅ | ⚠️ | Real data on three vendors |
| **¹³C** | 10.705 | ✅ | ✅ | ✅ | ⚠️ | Includes JEOL DEPT data |
| **¹⁹F** | 40.052 | ✅ | ✅ | ✅ | ⬜ | Real 1D data on three vendors |
| **³¹P** | 17.235 | ✅ | ✅ | ✅ | ⬜ | Real 1D data on three vendors |
| **¹⁵N** | 4.314 | ✅ | ✅ | ❄️ | ⬜ | Verified via 2D ¹H-¹⁵N HSQC |
| **¹¹B** | 13.659 | △ | ✅ | △ | △ | Real 1D data on Varian |
| **²H** | 6.536 | △ | △ | △ | △ | ppm range registered. No real data |
| **²⁹Si** | 8.465 | ✅ | △ | △ | △ | Real 1D data on Bruker (one sample) |
| **²³Na** | 11.262 | △ | △ | △ | △ | ppm range registered. No real data |
| **¹⁷O** | 5.774 | △ | △ | △ | △ | ppm range registered. No real data |

> ✅ = Validated on real data / ⬜ = Implemented, not yet validated / ⚠️ = Specification test files only / △ = Parser-compatible, no real data / ❄️ = Frozen

---

## 3. Experiment Type × Vendor × Automation Level

### 3.1 1D Experiments

| Experiment Type | Bruker | Varian | JEOL | Recommended Preset | Automation |
|---|:---:|:---:|:---:|---|:---:|
| **zg / zg30** (standard ¹H) | ✅ | ✅ | ✅ | `standard_1H` | 🟢 Auto |
| **s2pul** (standard ¹H / ¹³C) | N/A | ✅ | N/A | `standard_1H` / `standard_13C` | 🟢/🟡 |
| **noesypr1d** (water-suppressed ¹H) | ✅ | ⬜ | ⬜ | `water_suppressed_1H` | 🟡 Preset |
| **presat** (water-suppressed ¹H) | ✅ | ✅ | ⬜ | `water_suppressed_1H` | 🟡 Preset |
| **metnoesy** (metabolite ¹H) | N/A | ✅ | N/A | `water_suppressed_1H` | 🟡 Preset |
| **zgpr** (water-suppressed ¹H) | ✅ | N/A | N/A | `water_suppressed_1H` | 🟡 Preset |
| **dept135 / dept90 / dept45** | ⬜ | ⬜ | ✅ | `standard_13C` | 🟡 Preset |
| **¹⁹F 1D** | ✅ | ✅ | ✅ | `standard_19F` | 🟡 Preset |
| **³¹P 1D** | ✅ | ✅ | ✅ | (refer to ¹³C preset) | 🟡 Preset |
| **High-resolution qNMR** | ✅ | ⬜ | ✅ | `high_res_1H` | 🟡 Preset |
| **T1-inversion recovery** | ⬜ | ⬜ | ✅² | (manual relaxation fit) | 🔵 Manual |
| **T2-CPMG** | ⬜ | ⬜ | ⬜ | (manual relaxation fit) | 🔵 Manual |

> ² JEOL: loading of arrayed FIDs is verified with real data; the relaxation fit is tested with synthetic data only.

### 3.2 2D Experiments

| Experiment Type | Bruker | Varian | JEOL | Recommended Preset | Automation |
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
| **DEPT-HSQC** | ⬜ | ⬜ | ⬜ | `2D_heteronuclear` + DEPT post-processing | 🔵 Manual |
| **DOSY** (gradient experiment) | ✅ | ✅ | ⬜ | 1D pipeline (`doFFT`) + `fitDOSY` | 🔵 Manual |

> DEPT-HSQC: combine `classifyDeptMultiplicity` and `editHsqcWithDept`. Tested with synthetic data only.

---

## 4. Processing Features × Automation Level × Use Case

| Feature | Function | 1D | 2D | Automation | Notes |
|---|---|:---:|:---:|:---:|---|
| **Window function (EM)** | `applyWindow` | ✅ | ✅ | 🟡 Preset | lb value depends on nucleus; preset recommended |
| **Window function (GM)** | `applyWindow` | ✅ | ✅ | 🔵 Manual | lb/gf require manual tuning |
| **Window function (sine bell)** | `applyWindow` | ✅ | ✅ | 🟢 Auto | Default choice for 2D experiments |
| **Zero filling** | `zeroFill` | ✅ | ✅ | 🟢 Auto | factor=2 default |
| **1D FFT** | `doFFT` | ✅ | N/A | 🟢 Auto | grpdly correction applied automatically |
| **2D FFT** | `doFFT2D` | N/A | ✅ | 🟢 Auto | FnMODE auto-detection |
| **Auto phase correction (standard)** | `autoPhase` | ✅ | N/A | 🟢 Auto | Standard zg/s2pul experiments |
| **Auto phase correction (water-suppressed)** | `autoPhase` | ✅ | N/A | 🟡 Preset | method='abs', nStart=4 required |
| **Manual phase correction** | `correctPhase` | ✅ | ✅ | 🔵 Manual | Explicit ph0/ph1 required |
| **F1 auto phase correction** | `autoPhaseF1` | N/A | ✅ | 🟡 Preset | Recommended for 2D post-processing |
| **Baseline correction (poly)** | `correctBaseline` | ✅ | ❌ | 🟢 Auto | Default is sufficient for standard experiments |
| **Baseline correction (als)** | `correctBaseline` | ✅ | ❌ | 🟡 Preset | Recommended for dense ¹H spectra |
| **Baseline correction (snip)** | `correctBaseline` | ✅ | ❌ | 🟡 Preset | Recommended for sparse ¹³C/¹⁹F spectra |
| **Baseline correction (auto)** | `correctBaseline` | ✅ | ❌ | 🟡 Preset | Nucleus-dependent selection (preset behavior) |
| **Peak picking (standard)** | `pickPeaks` | ✅ | N/A | 🟢 Auto | Standard experiments |
| **Peak picking (water-suppressed)** | `pickPeaks` | ✅ | N/A | 🟡 Preset | excludeRegions=[4.2 5.2] required |
| **2D cross-peak detection** | `detectCorrelations` | N/A | ✅ | 🟡 Preset | Type specification recommended (COSY/HSQC, etc.) |
| **Peak fitting** | `fitPeaks` | ✅ | ❌ | 🟡 Preset | Lorentzian/Voigt selection |
| **ppm calibration** | `setReference` | ✅ | ✅ | 🔵 Manual | Reference peak position required |
| **Solvent residual calibration** | `calibrateReference` | ✅ | ✅ | 🟡 Preset | Auto-calibration by solvent name |
| **SNR estimation** | `estimateSNR` | ✅ | ❌ | 🟢 Auto | Improved accuracy with noise region specification |
| **T2* estimation** | `estimateT2starFid` | ✅ | ❌ | 🟡 Preset | One value for the whole FID |
| **Integration** | `integrate` | ✅ | ❌ | 🔵 Manual | ppm region specification required |
| **qNMR quantification** | `quantify` | ✅ | ❌ | 🔵 Manual | Internal standard and target specification required |
| **qNMR condition validation** | `validateQuant` | ✅ | ❌ | 🔵 Manual | d1, t1max specification required |
| **DEPT multiplicity classification** | `classifyDeptMultiplicity` | ⚠️ | ❌ | 🔵 Manual | Requires dept45/90/135 (3 datasets). Real data: CH and CH₃ on one sample; CH₂ not verified |
| **HSQC-DEPT integration** | `editHsqcWithDept` | N/A | ✅ | 🔵 Manual | DEPT results and HSQC correlations required |
| **DOSY fitting** | `nmr.relax.fitDOSY` | ⬜ | ✅ | 🟡 Preset | b values and grad parameters auto-acquired |

---

## 5. F1 Detection Mode × Vendor

| FnMODE | Bruker Code | Varian Code | Support |
|---|---|---|:---:|
| **QF** (absolute / magnitude) | `0` | `qf` | ✅ |
| **TPPI** | `1` | `tppi` | ✅ |
| **States** | `3` | `states` | ✅ |
| **States-TPPI** | `4` | — | ✅ |
| **Echo-AntiEcho** | `5` | `echo-antiecho` | ✅ |

> JEOL: the mode follows from the number of data sections in the file. Four sections are read as Echo-AntiEcho, two as N-type (`QF-N`, the F1 frequency sign reversed). See [algorithm_guide.md](algorithm_guide.md#23-loadjeol).

---

## 6. Export × Support Status

| Format | Function | FID | Spectrum | Notes |
|---|---|:---:|:---:|---|
| **JSON** | `exportJson` | ✅ | ✅ | params/proc/peaks/quant; `IncludeData` adds the real part of `spec.data` and `raw.fid` |
| **JCAMP-DX** | `exportJcampdx` | ✅ | ✅ | AFFN format, 1D only. Spectrum export keeps the real part |
| **nmrML** | `exportNmrMl` | ✅ | ✅ | Complex128 base64, 1D only. The ppm reference is stored in AnyNMR `userParam` elements, which other software ignores |
| **PNG** | `exportFigure` | N/A | ✅ | 300–600 DPI |
| **PDF** | `exportFigure` | N/A | ✅ | Vector format |
| **CSV** | `exportFigure` | N/A | ✅ | ppm + intensity columns |
| **MAT** | (standard MATLAB) | ✅ | ✅ | Saves the `nmrData` struct as it is |

---

## Known limitations and open items

| Item | State | Reason |
|---|---|---|
| ²H, ²³Na, ¹⁷O validation | Waiting for data | No real data in the project |
| Varian COSY / DQF-COSY / TOCSY / NOESY / HMBC validation | Waiting for data | No verified raw 2D data |
| Bruker DQF-COSY / TOCSY / NOESY / ROESY / HMQC, JEOL TOCSY / NOESY validation | Waiting for data | No verification record on real data |
| DEPT on Bruker / Varian, T1 / T2 relaxation data | Waiting for data | No verification record on real data |
| Bruker / JEOL JCAMP-DX dialects | Waiting for data | Instrument-exported samples unavailable |
| 2D nmrML / NP-MRD | Waiting for data | No raw 2D data available |
| Non-uniformly sampled (NUS) 2D data | Not supported | Loading stops with an error |
| Processed JEOL spectra (`.jdf` with the axis in ppm or Hz) | Not supported | Only the measured FID is read |
| Bruker data converted to `.jdf` | Known limitation | A spectrum centre written in Hz or kHz is not applied to the ppm axis. The axis-reversal flags (`x_freq_flip`, `y_freq_flip`) are not read, so the spectrum may appear mirrored (not confirmed against the original Bruker data) |
| Multi-component DOSY (CONTIN) | Planned | Only the single-exponential Stejskal-Tanner fit is available |
| Deep learning | Frozen | Collecting training data is the barrier |

Data for the items marked "Waiting for data" is welcome: see [CONTRIBUTING.md](../CONTRIBUTING.md).

---

## Legend Summary

| Symbol | Meaning |
|---|---|
| ✅ | Verified with real data |
| ⚠️ | Works but has limitations or caveats |
| ⬜ | Implemented but unverified (or under verification) |
| ❌ | Not supported |
| ❄️ | Frozen (no implementation/verification planned) |
| △ | Parser supported; real-data verification unavailable |
| N/A | Not applicable |
| 🟢 Auto | Works accurately with default settings |
| 🟡 Preset | Requires `applyPreset` or manual settings |
| 🔵 Manual | Requires data-specific parameter input |

---

## Related Documents

| File | Description |
|---|---|
| [preset_catalog.md](preset_catalog.md) | Per-experiment-type preset settings |
| [function_reference.md](function_reference.md) | Signatures and options for all functions |
| [algorithm_guide.md](algorithm_guide.md) | Algorithm rationale and test strategy for all functions |
