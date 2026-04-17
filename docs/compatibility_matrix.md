# Compatibility Matrix — AnyNMR

> **Purpose**: Detailed matrix of vendor × nucleus × experiment type × feature — validation status
> and automation levels. The detailed counterpart to the Capability Matrix in README.
>
> Legend:
> - **✅** = Validated on real data
> - **⚠️** = Works but has known limitations or caveats
> - **⬜** = Implemented but not yet validated (or validation in progress)
> - **❌** = Not supported
> - **❄️** = Frozen (no implementation or validation planned)
> - Automation: **🟢 Auto** / **🟡 Preset** / **🔵 Manual**
>
> Batch validation results (SNR distributions, large-scale data) → [batch_validation.md](../batch_validation.md)  
> Example execution code by experiment type → [scenario_validation.md](../scenario_validation.md)  
> Preset configuration list → [preset_catalog.md](../preset_catalog.md)

---

## 1. Vendor × Basic Features

| Feature | Bruker | Varian/Agilent | JEOL Delta | JCAMP-DX | nmrML |
|---|:---:|:---:|:---:|:---:|:---:|
| 1D FID loading | ✅ | ✅ | ✅ | ✅ | ✅ |
| 1D spectrum loading | N/A¹ | N/A¹ | N/A¹ | ✅ | ✅ |
| 2D FID loading | ✅ | ✅ | ✅ | ❌ | ❌ |
| `params.bf` acquisition | ✅ | ✅ | ✅ | ✅ | ✅ |
| `params.sw_hz` acquisition | ✅ | ✅ | ✅ | ✅ | ✅ |
| `params.nucleus` acquisition | ✅ | ✅ | ✅ | ✅ | ✅ |
| `params.grpdly` acquisition | ✅ | N/A | N/A | N/A | N/A |
| F1 parameter acquisition (2D) | ✅ | ✅ | ✅ | ❌ | ❌ |
| DOSY parameter acquisition | ✅ | ✅ | ✅ | ❌ | ❌ |
| `validateNmrData` PASS | ✅ | ✅ | ✅ | ✅ | ✅ |

> ¹ Vendor binaries contain only FID (raw data). FFT and subsequent steps are performed by this tool.

---

## 2. Nucleus × Vendor × Validation Status

| Nucleus | Larmor (MHz/T) | Bruker | Varian | JEOL | JCAMP-DX | Notes |
|---|---|:---:|:---:|:---:|:---:|---|
| **¹H** | 42.577 | ✅ | ✅ | ✅ | ✅ | Validated on all vendors with real data |
| **¹³C** | 10.705 | ✅ | ✅ | ⬜ | ✅ | Includes DEPT. One JEOL dataset pending |
| **¹⁹F** | 40.052 | ⬜ | ✅ | ✅ | ⬜ | Validated: Varian 5 samples + JEOL 1 sample |
| **³¹P** | 17.235 | ✅ | ⬜ | ⬜ | ⬜ | Validated: Bruker 1 sample |
| **¹⁵N** | 4.314 | ✅ | ✅ | ⬜ | ⬜ | Validated via 2D ¹H-¹⁵N HSQC |
| **¹¹B** | 13.659 | △ | △ | △ | △ | ppm registered, ppm range check done. No real data |
| **²H** | 6.536 | △ | △ | △ | △ | Same as above |
| **²⁹Si** | 8.465 | △ | △ | △ | △ | Same as above |
| **²³Na** | 11.262 | △ | △ | △ | △ | Same as above |
| **¹⁷O** | 5.774 | △ | △ | △ | △ | Same as above |

> ✅ = Validated on real data / ⬜ = Implemented, not yet validated / △ = Parser-compatible, no real data available

---

## 3. Experiment Type × Vendor × Automation Level

### 3.1 1D Experiments

| Experiment Type | Bruker | Varian | JEOL | Recommended Preset | Automation |
|---|:---:|:---:|:---:|---|:---:|
| **zg / zg30** (standard ¹H) | ✅ | ✅ | ✅ | `standard_1H` | 🟢 Auto |
| **s2pul** (standard ¹H / ¹³C) | ✅ | ✅ | ⬜ | `standard_1H` / `standard_13C` | 🟢/🟡 |
| **noesypr1d** (water-suppressed ¹H) | ✅ | ⬜ | ⬜ | `water_suppressed_1H` | 🟡 Preset |
| **presat** (water-suppressed ¹H) | ✅ | ⬜ | ⬜ | `water_suppressed_1H` | 🟡 Preset |
| **metnoesy** (metabolite ¹H) | ✅ | ⬜ | ⬜ | `water_suppressed_1H` | 🟡 Preset |
| **zgpr** (water-suppressed ¹H) | ✅ | ⬜ | ⬜ | `water_suppressed_1H` | 🟡 Preset |
| **dept135 / dept90 / dept45** | ✅ | ✅ | ⬜ | `standard_13C` | 🟡 Preset |
| **¹⁹F 1D** | ⬜ | ✅ | ✅ | `standard_19F` | 🟡 Preset |
| **³¹P 1D** | ✅ | ⬜ | ⬜ | (refer to ¹³C preset) | 🟡 Preset |
| **High-resolution qNMR** | ✅ | ⬜ | ⬜ | `high_res_1H` | 🟡 Preset |
| **T1-inversion recovery** | ✅ | ✅ | ✅² | (manual relaxation fit) | 🔵 Manual |
| **T2-CPMG** | ✅ | ⬜ | ⬜ | (manual relaxation fit) | 🔵 Manual |

> ² JEOL: Arrayed FID supported (J-03, v0.12.0)

### 3.2 2D Experiments

| Experiment Type | Bruker | Varian | JEOL | Recommended Preset | Automation |
|---|:---:|:---:|:---:|---|:---:|
| **COSY** | ✅ | ✅ | ⬜ | `2D_homonuclear` | 🟡 Preset |
| **DQF-COSY** | ✅ | ⬜ | ⬜ | `2D_homonuclear` | 🟡 Preset |
| **TOCSY** | ✅ | ✅ | ⬜ | `2D_homonuclear` | 🟡 Preset |
| **NOESY** | ✅ | ✅ | ⬜ | `2D_homonuclear` | 🟡 Preset |
| **ROESY** | ✅ | ⬜ | ⬜ | `2D_homonuclear` | 🟡 Preset |
| **HSQC** (¹H-¹³C) | ✅ | ✅ | ⬜ | `2D_heteronuclear` | 🟡 Preset |
| **HMQC** (¹H-¹³C) | ✅ | ⬜ | ⬜ | `2D_heteronuclear` | 🟡 Preset |
| **HMBC** (¹H-¹³C) | ✅ | ⬜ | ⬜ | `2D_heteronuclear` | 🟡 Preset |
| **¹⁵N-HSQC** (¹H-¹⁵N) | ✅ | ✅ | ⬜ | `2D_heteronuclear` | 🟡 Preset |
| **J-resolved** | ✅ | ⬜ | ⬜ | `2D_homonuclear` | 🟡 Preset |
| **DEPT-HSQC** | ⚠️³ | ⬜ | ⬜ | `2D_heteronuclear` + DEPT post-processing | 🔵 Manual |
| **DOSY** (gradient experiment) | ✅ | ✅ | ✅ | `2D_heteronuclear` + `fitDOSY` | 🟡 Preset + Manual |

> ³ DEPT-HSQC: Loading and display are possible. Use `classifyDeptMultiplicity` + `editHsqcWithDept` for combined analysis. Integrated atlas view is planned for a future release.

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
| **Baseline correction (poly)** | `correctBaseline` | ✅ | ⬜ | 🟢 Auto | Default is sufficient for standard experiments |
| **Baseline correction (als)** | `correctBaseline` | ✅ | ⬜ | 🟡 Preset | Recommended for dense ¹H spectra |
| **Baseline correction (snip)** | `correctBaseline` | ✅ | ⬜ | 🟡 Preset | Recommended for sparse ¹³C/¹⁹F spectra |
| **Baseline correction (auto)** | `correctBaseline` | ✅ | ⬜ | 🟡 Preset | Nucleus-dependent selection (preset behavior) |
| **Peak picking (standard)** | `pickPeaks` | ✅ | N/A | 🟢 Auto | Standard experiments |
| **Peak picking (water-suppressed)** | `pickPeaks` | ✅ | N/A | 🟡 Preset | excludeRegions=[4.2 5.2] required |
| **2D cross-peak detection** | `detectCorrelations` | N/A | ✅ | 🟡 Preset | Type specification recommended (COSY/HSQC, etc.) |
| **Peak fitting** | `fitPeaks` | ✅ | ⬜ | 🟡 Preset | Lorentzian/Voigt selection |
| **ppm calibration** | `setReference` | ✅ | ✅ | 🔵 Manual | Reference peak position required |
| **Solvent residual calibration** | `calibrateReference` | ✅ | ✅ | 🟡 Preset | Auto-calibration by solvent name |
| **SNR estimation** | `estimateSNR` | ✅ | ⬜ | 🟢 Auto | Improved accuracy with noise region specification |
| **T2* estimation** | `estimateT2starFid` | ✅ | ⬜ | 🟡 Preset | Peak position specification recommended |
| **Integration** | `integrate` | ✅ | ⬜ | 🔵 Manual | ppm region specification required |
| **qNMR quantification** | `quantify` | ✅ | ⬜ | 🔵 Manual | Internal standard and target specification required |
| **qNMR condition validation** | `validateQuant` | ✅ | ⬜ | 🔵 Manual | d1, t1max specification required |
| **DEPT multiplicity classification** | `classifyDeptMultiplicity` | ✅ | ⬜ | 🔵 Manual | Requires dept45/90/135 (3 datasets) |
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

> JEOL: `DataAxisMode` = `Complex` is handled as States-equivalent.

---

## 6. Export × Support Status

| Format | Function | FID | Spectrum | Notes |
|---|---|:---:|:---:|---|
| **JSON** | `exportJson` | ✅ | ✅ | All fields: params/proc/peaks/quant |
| **JCAMP-DX** | `exportJcampdx` | ✅ | ✅ | AFFN format. Round-trips with `loadJcampDx` |
| **nmrML** | `exportNmrMl` | ✅ | ✅ | Complex128 base64. Round-trips with `loadNmrMl` |
| **PNG** | `exportFigure` | N/A | ✅ | 300–600 DPI |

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
| [batch_validation.md](batch_validation.md) | Batch validation results, SNR distribution, 365+ dataset coverage |
| [scenario_validation.md](scenario_validation.md) | S-01–S-12 scenario execution code and results |
| [function_reference.md](function_reference.md) | Signatures and options for all 59 functions |
| [algorithm_guide.md](algorithm_guide.md) | Algorithm rationale and test strategy for all functions |
| [data_inventory.md](data_inventory.md) | Registry of real datasets used |
