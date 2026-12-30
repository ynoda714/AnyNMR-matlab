[← README](../README.md) | 🇯🇵 [日本語](ja/function_catalog.ja.md)

# Function Catalog — AnyNMR

> **66 functions** across 7 packages (v2.0.0).
> Full API signatures and options → [function_reference.md](function_reference.md)  
> Algorithm rationale and test strategy → [algorithm_guide.md](algorithm_guide.md)
>
> Usage: `addpath(genpath("src"))` then call as `nmr.<package>.<function>(...)`.

---

## Automation Levels

| Symbol | Meaning |
|:---:|---|
| 🟢 Auto | Works with default settings — no configuration needed |
| 🟡 Preset | Requires experiment-type configuration (`applyPreset` or named options) |
| 🔵 Manual | Requires data-specific parameters (integration regions, reference compound, etc.) |

---

## nmr.io — Data I/O (10 functions)

Parsers use a common `nmrData` structure; spectrum inputs set `spec` and leave `raw.fid` empty. Vendor preprocessing is performed by the loaders.

| # | Function | Signature | Description |
|---|---|---|---|
| 1 | `loadAuto` | `nmrData = nmr.io.loadAuto(dataPath)` | Auto-detect vendor via `detectVendor` and delegate to the appropriate loader. Primary entry point for App Designer GUI. |
| 2 | `loadBruker` | `nmrData = nmr.io.loadBruker(dataPath)` | Loads Bruker data with GRPDLY correction. For DOSY, when available: gradients from `difflist`, δ from P[30], Δ from D[20]. |
| 3 | `loadVarian` | `nmrData = nmr.io.loadVarian(dataPath)` | Load Varian/Agilent `.fid` folder (`procpar` + `fid`). Status-bit dtype detection. 2D: auto-detects ¹⁵N F1 channel via gyromagnetic ratio. DOSY: `gzlvl1` array detection. |
| 4 | `loadJeol` | `nmrData = nmr.io.loadJeol(dataPath)` | Reads JEOL JDF fixed header fields through at least byte 1296, checks the endian flag and reads data in the byte order it gives. Handles legacy arrayed FID and DOSY metadata. |
| 5 | `loadJcampDx` | `nmrData = nmr.io.loadJcampDx(filePath)` | Load JCAMP-DX `.jdx`/`.dx`. AFFN + ASDF (SQZ/DIF/DUP) encoding. NTuples R+I pages. |
| 6 | `loadNmrMl` | `nmrData = nmr.io.loadNmrMl(filePath)` | Load nmrML 1.0 XML. Base64+IEEE754 FID decode (Complex128/64). nmrCV vocabulary mapping. |
| 7 | `validateNmrData` | `nmr.io.validateNmrData(nmrData)` | Validate `nmrData` struct: required fields, types, and consistency. Called after every parser. |
| 8 | `exportJson` | `nmr.io.exportJson(nmrData, filePath, ...)` | Exports metadata; `IncludeData` defaults to false. When true, includes `orig_header`, the real spectrum and FID real part as `raw_fid_real`. |
| 9 | `exportJcampdx` | `nmr.io.exportJcampdx(nmrData, filePath)` | Exports 1D FID or spectrum; spectrum round-trip preserves only the real part. The ppm reference is kept. |
| 10 | `exportNmrMl` | `nmr.io.exportNmrMl(nmrData, filePath)` | Exports 1D data as nmrML; the ppm reference is kept when AnyNMR reads the file back. |

---

## nmr.processing — Spectral Processing (30 functions)

Many processing functions update `nmrData` and record history; some return values or result structs, and a no-op can return without a history entry.

### Pipeline Preset

| # | Function | Signature | Auto | Description |
|---|---|---|:---:|---|
| 11 | `applyPreset` | `nmrData = nmr.processing.applyPreset(nmrData, presetName, ...)` | 🟡 | Apply a named processing pipeline in one call. 7 presets: `standard_1H`, `water_suppressed_1H`, `standard_13C`, `high_res_1H`, `standard_19F`, `2D_homonuclear`, `2D_heteronuclear`. |

### Pre-FFT

| # | Function | Signature | Auto | Description |
|---|---|---|:---:|---|
| 12 | `applyWindow` | `nmrData = nmr.processing.applyWindow(nmrData, type, ...)` | 🟡 | Apply `em`, `gm`, `sine` or `matched` window. Default LB: em 0.5 Hz, gm 0; presets specify their own values. |
| 13 | `defaultLineBroadening` | `lb = nmr.processing.defaultLineBroadening(nucleus)` | 🟢 | App default LB (Hz): 13C 2.0, 19F 1.0, 31P 5.0, others 0.5. |
| 14 | `zeroFill` | `nmrData = nmr.processing.zeroFill(nmrData, ...)` | 🟢 | Factor mode rounds to the next power of two (default factor 2); positive `npts` uses the explicit size, with no change if not larger. |

### FFT

| # | Function | Signature | Auto | Description |
|---|---|---|:---:|---|
| 15 | `processFid` | `nmrData = nmr.processing.processFid(nmrData, winFunc, lb, zf)` | 🟡 | Apply window, zero fill and transform. |
| 16 | `doFFT` | `nmrData = nmr.processing.doFFT(nmrData, ...)` | 🟢 | 1D FFT/iFFT. First-point correction applies only forward and may be skipped automatically via `first_point_corr_skip`. |
| 17 | `transformFid` | `nmrData = nmr.processing.transformFid(nmrData)` | 🟢 | Run 2D or 1D FFT according to data dimension. |
| 18 | `doFFT2D` | `nmrData = nmr.processing.doFFT2D(nmrData, ...)` | 🟢 | 2D FFT according to required `params.fnmode_f1`. |

### Phase Correction

| # | Function | Signature | Auto | Description |
|---|---|---|:---:|---|
| 19 | `autoPhase` | `nmrData = nmr.processing.autoPhase(nmrData, ...)` | 🟢/🟡 | Entropy-minimization automatic phase correction (Chen 2002). Standard experiments: Auto. Water-suppressed: Preset (`method='abs'`). |
| 20 | `setPhase` | `nmrData = nmr.processing.setPhase(phaseRef, ph0, ph1)` | 🔵 | Set absolute phase angles relative to recorded phase. |
| 21 | `correctPhase` | `nmrData = nmr.processing.correctPhase(nmrData, ph0, ph1, ...)` | 🔵 | Manual phase correction with explicit ph0/ph1. |
| 22 | `autoPhaseF1` | `nmrData = nmr.processing.autoPhaseF1(nmrData, ...)` | 🟡 | Automatic F1 phase correction for 2D spectra via F2-integral-projection entropy minimization. |
| 23 | `correctPhaseF1` | `nmrData = nmr.processing.correctPhaseF1(nmrData, ph0, ph1, ...)` | 🔵 | Manual F1 phase correction applied uniformly to all F2 rows. |
| 24 | `interactivePhase` | `nmrDataOut = nmr.processing.interactivePhase(nmrData, ...)` | 🔵 | uifigure slider UI for interactive phase adjustment. |

### Baseline and Reference

| # | Function | Signature | Auto | Description |
|---|---|---|:---:|---|
| 25 | `correctBaseline` | `nmrData = nmr.processing.correctBaseline(nmrData, ...)` | 🟢/🟡 | Baseline correction. Methods: `'poly'` (Auto), `'als'`, `'snip'`, `'auto'` (nucleus-dependent Preset). |
| 26 | `setReference` | `nmrData = nmr.processing.setReference(nmrData, refPpm, ...)` | 🔵 | Non-destructive ppm reference calibration. Recalculates axes without modifying data. |
| 27 | `calibrateReference` | `nmrData = nmr.processing.calibrateReference(nmrData, ...)` | 🟡 | Auto-calibrate ppm reference using solvent residual peak. |

### Peak Detection and Fitting

| # | Function | Signature | Auto | Description |
|---|---|---|:---:|---|
| 28 | `pickPeaks` | `nmrData = nmr.processing.pickPeaks(nmrData, ...)` | 🟢/🟡 | `findpeaks` wrapper. Standard: Auto. Water-suppressed: Preset (`excludeRegions=[4.2 5.2]`). |
| 29 | `fitPeaks` | `nmrData = nmr.processing.fitPeaks(nmrData, ...)` | 🟡 | Lorentzian/pseudo-Voigt peak fitting with T2* computation. Simultaneous fit for overlapping peaks. |
| 30 | `detectCorrelations` | `nmrData = nmr.processing.detectCorrelations(nmrData, ...)` | 🟡 | 2D cross-peak detection via pure-MATLAB local maxima (no Image Processing Toolbox). Outputs → `nmrData.correlations`. |

### SNR and T2* Estimation

| # | Function | Signature | Auto | Description |
|---|---|---|:---:|---|
| 31 | `estimateSNR` | `nmrData = nmr.processing.estimateSNR(nmrData, ...)` | 🟢 | Divide the maximum real signal by the noise standard deviation after MAD outlier removal; stores SNR and noise region. |
| 32 | `estimateSNR2D` | `nmrData = nmr.processing.estimateSNR2D(nmrData, ...)` | 🟢 | 2D SNR via corner-noise method. Adds F1 fields to `proc.snr_noise_region`. |
| 33 | `estimateT2starFid` | `t2star = nmr.processing.estimateT2starFid(nmrData, ...)` | 🟡 | T2* estimation from FID time-domain log-linear regression. No Toolbox required. |
| 34 | `optimizeMatchedLbScale` | `result = nmr.processing.optimizeMatchedLbScale(nmrData, ...)` | 🟡 | Automatic matched-filter LB optimization using a multiplicative penalty. |

### qNMR

| # | Function | Signature | Auto | Description |
|---|---|---|:---:|---|
| 35 | `integrate` | `nmrData = nmr.processing.integrate(nmrData, regions, ...)` | 🔵 | Integrate ppm regions with trapz by default; Simpson is selectable. Results in `quant.regions`. |
| 36 | `quantify` | `nmrData = nmr.processing.quantify(nmrData, reference, targets, ...)` | 🔵 | Internal-standard qNMR. Uncertainty propagation. |
| 37 | `validateQuant` | `nmrData = nmr.processing.validateQuant(nmrData, ...)` | 🔵 | Validate d1/T1, SNR, integration, pulse, repeated-integration RSD, temperature and experiment type. |

### DEPT and Assignment

| # | Function | Signature | Auto | Description |
|---|---|---|:---:|---|
| 38 | `classifyDeptMultiplicity` | `result = nmr.processing.classifyDeptMultiplicity(dept45, dept90, dept135, ...)` | 🔵 | Classify CH/CH₂/CH₃/unknown from DEPT45 peaks and DEPT90/135; quaternary carbons are not detected. |
| 39 | `editHsqcWithDept` | `nmrData = nmr.processing.editHsqcWithDept(nmrData, deptResult, ...)` | 🔵 | Annotate HSQC correlations with DEPT multiplicity results. |
| 40 | `addAssignment` | `nmrData = nmr.processing.addAssignment(nmrData, peak_id, atom_label, ...)` | 🔵 | Append a manual assignment entry to `nmrData.assignments`. |

---

## nmr.visualization — Visualization (7 functions)

Plot functions accept `Parent` and `Visible`, except `plotQNMR` accepts only `Visible`; `exportFigure` accepts neither. `plotContour2D` accepts a figure or UIAxes as `Parent`; UIAxes omits projections and interaction.

| # | Function | Signature | Description |
|---|---|---|---|
| 41 | `plotSpectrum1D` | `ax = nmr.visualization.plotSpectrum1D(nmrData, ...)` | 1D spectrum plot (XDir=reverse). Peak annotation optional. |
| 42 | `plotFid` | `ax = nmr.visualization.plotFid(nmrData, ...)` | FID time-domain plot. Modes: `'real'`/`'imag'`/`'abs'`/`'both'`. |
| 43 | `overlaySpectra` | `ax = nmr.visualization.overlaySpectra(nmrDataArray, ...)` | Overlay multiple spectra with optional normalization. |
| 44 | `plotContour2D` | `[axC, hFig] = nmr.visualization.plotContour2D(nmrData, ...)` | 2D contour with F1/F2 projections; UIAxes omits projections and interaction. |
| 45 | `plotQNMR` | `fig = nmr.visualization.plotQNMR(nmrData, ...)` | qNMR integration verification figure. |
| 46 | `plotDOSY` | `[fig, ax] = nmr.visualization.plotDOSY(nmrData, ...)` | DOSY map using `dosy.D`, `dosy.I0`, `dosy.signalMask`; Gaussian stripes only for masked points with finite positive D and positive I0. |
| 47 | `exportFigure` | `outPath = nmr.visualization.exportFigure(figOrAx, outPath, ...)` | Export figure to PNG (300 DPI default), PDF (vector), or CSV. |

---

## nmr.ml — Multivariate Analysis (5 functions)

`toTable` and `buildFeatureMatrix` are pure transform functions that do not modify `nmrData`.

| # | Function | Signature | Description |
|---|---|---|---|
| 48 | `toTable` | `T = nmr.ml.toTable(nmrDataArray, ...)` | Convert nmrData array to MATLAB table by interpolation. Columns `f0001`…`fN`. |
| 49 | `buildFeatureMatrix` | `T = nmr.ml.buildFeatureMatrix(nmrDataArray, ...)` | Binning feature matrix + PQN normalization. Columns `b0001`…`bN`. |
| 50 | `runPCA` | `result = nmr.ml.runPCA(T, ...)` | Principal Component Analysis. Returns scores, loadings, explained variance. |
| 51 | `runPLSDA` | `result = nmr.ml.runPLSDA(T, labels, ...)` | PLS-DA with VIP scores; cross-validation is optional and disabled by default. |
| 52 | `attachMl` | `nmrData = nmr.ml.attachMl(nmrData, mlData)` | Attach ML result to `nmrData.ml`. |

---

## nmr.relax — Relaxation Analysis (6 functions)

| # | Function | Signature | Description |
|---|---|---|---|
| 53 | `fitRelaxation` | `result = nmr.relax.fitRelaxation(delays, intensities, experiment, ...)` | Fit T1/T2 models: `T1_IR`, `T1_SR`, `T2_CPMG`, `T2_biexp`. Returns AIC/BIC for comparison. |
| 54 | `plotRelaxation` | `fig = nmr.relax.plotRelaxation(result, ...)` | Relaxation curve visualization. T2_biexp component decomposition display. |
| 55 | `attachRelax` | `nmrData = nmr.relax.attachRelax(nmrData, relaxResult)` | Attach relaxation result to `nmrData.relax`. |
| 56 | `computeDosyB` | `bValues = nmr.relax.computeDosyB(nmrData)` | Compute Stejskal-Tanner b-factors: `b = (γδg)²(Δ−δ/3)`. Uses `raw.grad`, `params.dosy_delta/Delta`, `params.nucleus`. |
| 57 | `fitDOSY` | `result = nmr.relax.fitDOSY(bValues, specMatrix, ...)` | Single-exponential DOSY fit `I(b)=I₀·exp(−bD)` per ppm point. Requires Curve Fitting Toolbox. |
| 58 | `attachDosy` | `nmrData = nmr.relax.attachDosy(nmrData, result)` | Attach DOSY fit result to `nmrData.dosy`. |

---

## nmr.util — Utilities (6 functions/classes)

| # | Function | Signature | Description |
|---|---|---|---|
| 59 | `calcAxes` | `nmrData = nmr.util.calcAxes(nmrData)` | Idempotently recalculate ppm/Hz axes from `bf`/`sw_hz`/`npts`/`ref_ppm`. 2D `_f1` axes also supported. |
| 60 | `detectVendor` | `vendor = nmr.util.detectVendor(dataPath)` | Detect Bruker, Varian, JEOL, JCAMP-DX or nmrML from file or folder. |
| 61 | `isVerified2D` | `tf = nmr.util.isVerified2D(nmrData)` | Check whether a 2D experiment is verified across all vendors. |
| 62 | `nucleusTable` | `classdef nmr.util.nucleusTable` | Static methods: `get`, `isKnown`, `inferBf`, `isPpmInRange`, `list`; `get` returns fields including `gamma_rel`. |
| 63 | `log` | `classdef nmr.util.log` | Logging utility with static methods: `.info`, `.warn`, `.err`, `.debug`, `.print`, `.progress`. |
| 64 | `printMeta` | `nmr.util.printMeta(nmrData)` | Print vendor, nucleus, BF, SW, Npts, processing state, SNR, optional solvent and 2D F1 parameters. |

---

## nmr.pipeline — Orchestration (2 functions)

| # | Function | Signature | Description |
|---|---|---|---|
| 65 | `makeRunDir` | `runDir = nmr.pipeline.makeRunDir(...)` | Create a timestamped directory under `result/runs/` by default; `BaseDir` changes the base. Returns an existing same-name directory. |
| 66 | `runReproduction` | `report = nmr.pipeline.runReproduction(...)` | Validate 1H and 13C for Varian, Bruker and JEOL, and COSY and HSQC for Bruker and JEOL. |

---

`nmr.app` is an app-internal package and is excluded from the tables and total.

## Package Summary

| Package | Count | Scope |
|---|:---:|---|
| `nmr.io` | 10 | File I/O: parsers (Bruker/Varian/JEOL/JCAMP-DX/nmrML) + exporters (JSON/JCAMP/nmrML) |
| `nmr.processing` | 30 | Full processing pipeline: pre-FFT → FFT → phase → baseline → peaks → qNMR → DEPT |
| `nmr.visualization` | 7 | 1D/2D plots, DOSY map, export |
| `nmr.ml` | 5 | PCA, PLS-DA, feature extraction, table conversion |
| `nmr.relax` | 6 | T1/T2 fitting, DOSY diffusion fitting |
| `nmr.util` | 6 | Axes calculation, vendor detection, logging, nucleus constants |
| `nmr.pipeline` | 2 | Run directory management, reproduction validation |
| **Total** | **66** | |

---

## See Also

- [function_reference.md](function_reference.md) — Full API: signatures, all options, output fields
- [algorithm_guide.md](algorithm_guide.md) — Algorithm rationale and test validation strategy
- [preset_catalog.md](preset_catalog.md) — Preset definitions by experiment type
- [quickstart.md](quickstart.md) — Step-by-step usage guide
