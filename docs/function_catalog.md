# Function Catalog — AnyNMR

> 🇯🇵 [日本語](ja/function_catalog.ja.md)

> **60 functions** across 7 packages (v0.14.0).  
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

## nmr.io — Data I/O (9 functions)

All parsers produce a normalized `nmrData` struct. Vendor-specific preprocessing is fully
encapsulated inside each parser so that `raw.fid` is a clean FID ready for FFT.

| # | Function | Signature | Description |
|---|---|---|---|
| 1 | `loadBruker` | `nmrData = nmr.io.loadBruker(dataPath)` | Load Bruker experiment folder (`fid`/`ser` + `acqus`). GRPDLY digital filter correction applied automatically. DOSY: reads `difflist`/`vdlist` → `raw.grad` (T/m). |
| 2 | `loadVarian` | `nmrData = nmr.io.loadVarian(dataPath)` | Load Varian/Agilent `.fid` folder (`procpar` + `fid`). Status-bit dtype detection. 2D: auto-detects ¹⁵N F1 channel via gyromagnetic ratio. DOSY: `gzlvl1` array detection. |
| 3 | `loadJeol` | `nmrData = nmr.io.loadJeol(filePath)` | Load JEOL `.jdf` binary (1024 B header, BE/LE, Delta 5.x). Legacy Delta format auto-detection for arrayed FID (J-03). DOSY: companion file or `GRAD_AMP` block. |
| 4 | `loadJcampDx` | `nmrData = nmr.io.loadJcampDx(filePath)` | Load JCAMP-DX `.jdx`/`.dx`. AFFN + ASDF (SQZ/DIF/DUP) encoding. NTuples R+I pages (JDX-7). |
| 5 | `loadNmrMl` | `nmrData = nmr.io.loadNmrMl(filePath)` | Load nmrML 1.0 XML. Base64+IEEE754 FID decode (Complex128/64). nmrCV vocabulary mapping. |
| 6 | `validateNmrData` | `nmr.io.validateNmrData(nmrData)` | Validate `nmrData` struct: required fields, types, and consistency. Called after every parser. |
| 7 | `exportJson` | `nmr.io.exportJson(nmrData, filePath, ...)` | Export `nmrData` params/info/proc/peaks/quant to JSON. `'IncludeData'` true adds `spec.data`/`raw.fid`. |
| 8 | `exportJcampdx` | `nmr.io.exportJcampdx(nmrData, filePath)` | Export to JCAMP-DX 5.01 AFFN (FID or spectrum). Round-trips with `loadJcampDx` (ADR-029). |
| 9 | `exportNmrMl` | `nmr.io.exportNmrMl(nmrData, filePath)` | Export to nmrML 1.0 XML, Complex128 base64. Round-trips with `loadNmrMl` (ADR-029). |

---

## nmr.processing — Spectral Processing (26 functions)

All processing functions take `nmrData` in and return `nmrData` out. Operations are logged
automatically to `proc.history` (operation, params, timestamp).

### Pipeline Preset

| # | Function | Signature | Auto | Description |
|---|---|---|:---:|---|
| 10 | `applyPreset` | `nmrData = nmr.processing.applyPreset(nmrData, presetName, ...)` | 🟡 | Apply a named processing pipeline in one call. 7 presets: `standard_1H`, `water_suppressed_1H`, `standard_13C`, `high_res_1H`, `standard_19F`, `2D_homonuclear`, `2D_heteronuclear`. |

### Pre-FFT

| # | Function | Signature | Auto | Description |
|---|---|---|:---:|---|
| 11 | `applyWindow` | `nmrData = nmr.processing.applyWindow(nmrData, type, ...)` | 🟡 | Apply window function to FID. Types: `'em'`, `'gm'`, `'sine'`. Default lb is nucleus-dependent (¹H: 0.3, ¹³C: 2.0 Hz). |
| 12 | `zeroFill` | `nmrData = nmr.processing.zeroFill(nmrData, ...)` | 🟢 | Zero-fill FID to next power of 2. Default factor=2. |

### FFT

| # | Function | Signature | Auto | Description |
|---|---|---|:---:|---|
| 13 | `doFFT` | `nmrData = nmr.processing.doFFT(nmrData, ...)` | 🟢 | 1D FFT/iFFT with first-point correction. |
| 14 | `doFFT2D` | `nmrData = nmr.processing.doFFT2D(nmrData, ...)` | 🟢 | 2D FFT with FnMODE auto-detection (States/TPPI/Echo-AntiEcho). |

### Phase Correction

| # | Function | Signature | Auto | Description |
|---|---|---|:---:|---|
| 15 | `autoPhase` | `nmrData = nmr.processing.autoPhase(nmrData, ...)` | 🟢/🟡 | Entropy-minimization automatic phase correction (Chen 2002). Standard experiments: Auto. Water-suppressed: Preset (`method='abs'`). |
| 16 | `correctPhase` | `nmrData = nmr.processing.correctPhase(nmrData, ph0, ph1, ...)` | 🔵 | Manual phase correction with explicit ph0/ph1. |
| 17 | `autoPhaseF1` | `nmrData = nmr.processing.autoPhaseF1(nmrData, ...)` | 🟡 | Automatic F1 phase correction for 2D spectra via F2-integral-projection entropy minimization (ADR-024). |
| 18 | `correctPhaseF1` | `nmrData = nmr.processing.correctPhaseF1(nmrData, ph0, ph1, ...)` | 🔵 | Manual F1 phase correction applied uniformly to all F2 rows. ADR-024. |
| 19 | `interactivePhase` | `nmrDataOut = nmr.processing.interactivePhase(nmrData, ...)` | 🔵 | uifigure slider UI for interactive phase adjustment (R2025a+). |

### Baseline and Reference

| # | Function | Signature | Auto | Description |
|---|---|---|:---:|---|
| 20 | `correctBaseline` | `nmrData = nmr.processing.correctBaseline(nmrData, ...)` | 🟢/🟡 | Baseline correction. Methods: `'poly'` (Auto), `'als'`, `'snip'`, `'auto'` (nucleus-dependent Preset). ADR-021. |
| 21 | `setReference` | `nmrData = nmr.processing.setReference(nmrData, refPpm, ...)` | 🔵 | Non-destructive ppm reference calibration. Recalculates axes without modifying data (ADR-001). |
| 22 | `calibrateReference` | `nmrData = nmr.processing.calibrateReference(nmrData, ...)` | 🟡 | Auto-calibrate ppm reference using solvent residual peak. |

### Peak Detection and Fitting

| # | Function | Signature | Auto | Description |
|---|---|---|:---:|---|
| 23 | `pickPeaks` | `nmrData = nmr.processing.pickPeaks(nmrData, ...)` | 🟢/🟡 | `findpeaks` wrapper. Standard: Auto. Water-suppressed: Preset (`excludeRegions=[4.2 5.2]`). |
| 24 | `fitPeaks` | `nmrData = nmr.processing.fitPeaks(nmrData, ...)` | 🟡 | Lorentzian/pseudo-Voigt peak fitting with T2* computation. Simultaneous fit for overlapping peaks (ADR-022). |
| 25 | `detectCorrelations` | `nmrData = nmr.processing.detectCorrelations(nmrData, ...)` | 🟡 | 2D cross-peak detection via pure-MATLAB local maxima (no Image Processing Toolbox). Outputs → `nmrData.correlations` (ADR-023). |

### SNR and T2* Estimation

| # | Function | Signature | Auto | Description |
|---|---|---|:---:|---|
| 26 | `estimateSNR` | `nmrData = nmr.processing.estimateSNR(nmrData, ...)` | 🟢 | SNR estimation per ASTM E386-90. Sets `proc.snr` and `proc.snr_noise_region`. |
| 27 | `estimateSNR2D` | `nmrData = nmr.processing.estimateSNR2D(nmrData, ...)` | 🟢 | 2D SNR via corner-noise method. Adds F1 fields to `proc.snr_noise_region`. |
| 28 | `estimateT2starFid` | `t2star = nmr.processing.estimateT2starFid(nmrData, ...)` | 🟡 | T2* estimation from FID time-domain log-linear regression. No Toolbox required. |
| 29 | `optimizeMatchedLbScale` | `result = nmr.processing.optimizeMatchedLbScale(nmrData, ...)` | 🟡 | Automatic matched-filter LB optimization using a multiplicative penalty. |

### qNMR

| # | Function | Signature | Auto | Description |
|---|---|---|:---:|---|
| 30 | `integrate` | `nmrData = nmr.processing.integrate(nmrData, regions, ...)` | 🔵 | Integrate specified ppm regions (Simpson's rule). Results stored in `quant.regions`. |
| 31 | `quantify` | `nmrData = nmr.processing.quantify(nmrData, reference, targets, ...)` | 🔵 | Internal-standard qNMR. GUM 2008 uncertainty propagation. |
| 32 | `validateQuant` | `nmrData = nmr.processing.validateQuant(nmrData, ...)` | 🔵 | qNMR condition validation (traffic-light logic): d1/T1, temperature, linewidth. ADR-014/015. |

### DEPT and Assignment

| # | Function | Signature | Auto | Description |
|---|---|---|:---:|---|
| 33 | `classifyDeptMultiplicity` | `nmrData = nmr.processing.classifyDeptMultiplicity(nmrData, dept45, dept90, dept135, ...)` | 🔵 | Classify CH/CH₂/CH₃/quaternary from DEPT-45/90/135 by sin^n rule. |
| 34 | `editHsqcWithDept` | `nmrData = nmr.processing.editHsqcWithDept(nmrData, deptResult, ...)` | 🔵 | Annotate HSQC correlations with DEPT multiplicity results. |
| 35 | `addAssignment` | `nmrData = nmr.processing.addAssignment(nmrData, peak_id, atom_label, ...)` | 🔵 | Append a manual assignment entry to `nmrData.assignments` (ADR-027). |

---

## nmr.visualization — Visualization (7 functions)

All visualization functions accept `'Parent'` (UIAxes-compatible, ADR-008) and `'Visible'` (ADR-010).

| # | Function | Signature | Description |
|---|---|---|---|
| 36 | `plotSpectrum1D` | `ax = nmr.visualization.plotSpectrum1D(nmrData, ...)` | 1D spectrum plot (XDir=reverse). Peak annotation optional. |
| 37 | `plotFid` | `ax = nmr.visualization.plotFid(nmrData, ...)` | FID time-domain plot. Modes: `'real'`/`'imag'`/`'abs'`/`'both'`. |
| 38 | `overlaySpectra` | `ax = nmr.visualization.overlaySpectra(nmrDataArray, ...)` | Overlay multiple spectra with optional normalization. |
| 39 | `plotContour2D` | `[fig, ax] = nmr.visualization.plotContour2D(nmrData, ...)` | 2D contour plot with F1/F2 projections. |
| 40 | `plotQNMR` | `fig = nmr.visualization.plotQNMR(nmrData, ...)` | qNMR integration verification figure. |
| 41 | `plotDOSY` | `[fig, ax] = nmr.visualization.plotDOSY(nmrData, ...)` | 2D DOSY map (ppm × log₁₀D). Gaussian stripe projection per ppm point (ADR-030). |
| 42 | `exportFigure` | `outPath = nmr.visualization.exportFigure(figOrAx, outPath, ...)` | Export figure to PNG (300 DPI default), PDF (vector), or CSV. |

---

## nmr.ml — Multivariate Analysis (5 functions)

`toTable` and `buildFeatureMatrix` are pure transform functions that do not modify `nmrData`.

| # | Function | Signature | Description |
|---|---|---|---|
| 43 | `toTable` | `T = nmr.ml.toTable(nmrDataArray, ...)` | Convert nmrData array to MATLAB table by interpolation. Columns `f0001`…`fN` (ADR-016). |
| 44 | `buildFeatureMatrix` | `T = nmr.ml.buildFeatureMatrix(nmrDataArray, ...)` | Binning feature matrix + PQN normalization. Columns `b0001`…`bN` (ADR-017). |
| 45 | `runPCA` | `result = nmr.ml.runPCA(T, ...)` | Principal Component Analysis. Returns scores, loadings, explained variance (ADR-018). |
| 46 | `runPLSDA` | `result = nmr.ml.runPLSDA(T, labels, ...)` | PLS-DA discriminant analysis with VIP scores and cross-validation (ADR-018). |
| 47 | `attachMl` | `nmrData = nmr.ml.attachMl(nmrData, mlData)` | Attach ML result to `nmrData.ml` (ADR-020). |

---

## nmr.relax — Relaxation Analysis (6 functions)

| # | Function | Signature | Description |
|---|---|---|---|
| 48 | `fitRelaxation` | `result = nmr.relax.fitRelaxation(delays, intensities, experiment, ...)` | T1/T2 relaxation fitting. Experiments: `'T1_IR'`, `'T1_SR'`, `'T2_SE'`, `'T2_CPMG'`, `'T2_biexp'`. AIC/BIC model selection (ADR-019/028). |
| 49 | `plotRelaxation` | `fig = nmr.relax.plotRelaxation(result, ...)` | Relaxation curve visualization. T2_biexp component decomposition display. |
| 50 | `attachRelax` | `nmrData = nmr.relax.attachRelax(nmrData, relaxResult)` | Attach relaxation result to `nmrData.relax` (ADR-020). |
| 51 | `computeDosyB` | `bValues = nmr.relax.computeDosyB(nmrData)` | Compute Stejskal-Tanner b-factors: `b = (γδg)²(Δ−δ/3)`. Uses `raw.grad`, `params.dosy_delta/Delta`, `params.nucleus` (ADR-030). |
| 52 | `fitDOSY` | `result = nmr.relax.fitDOSY(bValues, specMatrix, ...)` | Single-exponential DOSY fit `I(b)=I₀·exp(−bD)` per ppm point. Requires Curve Fitting Toolbox (ADR-030). |
| 53 | `attachDosy` | `nmrData = nmr.relax.attachDosy(nmrData, result)` | Attach DOSY fit result to `nmrData.dosy` (ADR-030). |

---

## nmr.util — Utilities (5 functions/classes)

| # | Function | Signature | Description |
|---|---|---|---|
| 54 | `calcAxes` | `nmrData = nmr.util.calcAxes(nmrData)` | Idempotently recalculate ppm/Hz axes from `bf`/`sw_hz`/`npts`/`ref_ppm`. 2D `_f1` axes also supported (ADR-001). |
| 55 | `detectVendor` | `vendor = nmr.util.detectVendor(dataPath)` | Auto-detect Bruker/Varian/JEOL/JCAMP-DX from file/folder structure. |
| 56 | `nucleusTable` | `classdef nmr.util.nucleusTable` | Nucleus constants for 10 nuclei: `gamma_rel`, `ppm_range`, `inferBf`, `isPpmInRange`. |
| 57 | `log` | `classdef nmr.util.log` | Logging utility with static methods: `.info`, `.warn`, `.err`, `.debug`, `.print`, `.progress`. |
| 58 | `printMeta` | `nmr.util.printMeta(nmrData)` | Print nmrData metadata summary to console: vendor, nucleus, BF, SW, Npts, solvent, processing state, SNR. 2D F1 parameters also shown. |

---

## nmr.pipeline — Orchestration (2 functions)

| # | Function | Signature | Description |
|---|---|---|---|
| 59 | `makeRunDir` | `runDir = nmr.pipeline.makeRunDir(...)` | Create a timestamped run directory under `result/runs/<ts>/`. |
| 60 | `runReproduction` | `report = nmr.pipeline.runReproduction(...)` | Full-pipeline reproduction validation across 10 reference cases (Varian/Bruker/JEOL × 1H/13C/2D). |

---

## Package Summary

| Package | Count | Scope |
|---|:---:|---|
| `nmr.io` | 9 | File I/O: parsers (Bruker/Varian/JEOL/JCAMP-DX/nmrML) + exporters (JSON/JCAMP/nmrML) |
| `nmr.processing` | 26 | Full processing pipeline: pre-FFT → FFT → phase → baseline → peaks → qNMR → DEPT |
| `nmr.visualization` | 7 | 1D/2D plots, DOSY map, export |
| `nmr.ml` | 5 | PCA, PLS-DA, feature extraction, table conversion |
| `nmr.relax` | 6 | T1/T2 fitting, DOSY diffusion fitting |
| `nmr.util` | 5 | Axes calculation, vendor detection, logging, nucleus constants |
| `nmr.pipeline` | 2 | Run directory management, reproduction validation |
| **Total** | **60** | |

---

## See Also

- [function_reference.md](function_reference.md) — Full API: signatures, all options, output fields
- [algorithm_guide.md](algorithm_guide.md) — Algorithm rationale and test validation strategy
- [preset_catalog.md](preset_catalog.md) — Preset definitions by experiment type
- [quickstart.md](quickstart.md) — Step-by-step usage guide
