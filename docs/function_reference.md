# Function Reference — src/+nmr/

> **62 functions** (as of v1.0.0). Available as `nmr.*` after `addpath('src')`.
> Algorithm rationale and test validation strategies → [algorithm_guide.md](algorithm_guide.md)
> Design decisions → [adr.md](../adr.md), data structure spec → [nmr_data_spec.md](../nmr_data_spec.md)

---

## nmr.io — Data Loading & Export (10 functions)

Parsers encapsulate all vendor-specific preprocessing internally and output a clean `nmrData` struct.

| Function | Signature | Description |
|---|---|---|
| `loadAuto` | `nmrData = nmr.io.loadAuto(dataPath)` | Auto-detect vendor and load. Uses `detectVendor` then delegates to `loadBruker`/`loadVarian`/`loadJeol`/`loadJcampDx`/`loadNmrMl`. Standard entry point for App Designer GUI (M6-1) |
| `loadBruker` | `nmrData = nmr.io.loadBruker(dataPath)` | Load Bruker experiment folder. Reads `acqus`+`fid`/`ser`. Includes GRPDLY time-domain correction (ADR-002). For DOSY: sets `raw.grad` (T/m), `params.dosy_delta`, `params.dosy_Delta` from `difflist`/`vdlist` (ADR-030) |
| `loadVarian` | `nmrData = nmr.io.loadVarian(dataPath)` | Load Varian/Agilent `.fid` folder. Reads `procpar`+`fid`. Status-bit data type detection. For 2D: auto-detects ¹⁵N F1 channel via `dn2`/`dfrq2` gyromagnetic ratio (NUC-3). For DOSY: detects `array="gzlvl1"` → sets `raw.grad` (T/m) via `gzlvl1`×`DAC_to_G`×0.01, sets `params.dosy_delta`/`params.dosy_Delta` from `gt1`/`del` (ADR-030) |
| `loadJeol` | `nmrData = nmr.io.loadJeol(dataPath)` | Load JEOL `.jdf` file. Fixed 1024 B header. Supports both big-endian and little-endian. Auto-handles legacy Delta format (BF/SW unit conversion, arrayed multi-FID) (J-03). For DOSY: sets `raw.grad` (T/m) from companion files (`gradient_table.gdt/.gtb/.txt`) or `GRAD_AMP` block in same directory; sets `params.dosy_delta`/`params.dosy_Delta` from `DIFF_DELTA`/`DIFF_BIGDELTA` blocks (ADR-030, DOSY-D4) |
| `loadJcampDx` | `nmrData = nmr.io.loadJcampDx(filePath)` | Load JCAMP-DX `.jdx`/`.dx`. Supports AFFN + ASDF (SQZ/DIF/DUP). NMR FID → `raw.fid`; NMR SPECTRUM → `spec.data` + `proc.isFT=true` (ADR-025/026) |
| `loadNmrMl` | `nmrData = nmr.io.loadNmrMl(filePath)` | Load nmrML `.nmrML` XML. Base64+IEEE754 FID decoding (Complex128/Complex64). nmrCV vocabulary mapping (ADR-025/026) |
| `validateNmrData` | `nmr.io.validateNmrData(nmrData)` | Validate required fields in `nmrData` struct. Called after all parser outputs. Supports ADR-025 spectrum input mode. Exempts F1 parameter requirements for DOSY pseudo-2D data with `raw.grad` (ADR-030) |
| `exportJson` | `nmr.io.exportJson(nmrData, filePath, ...)` | Export `nmrData` params/info/proc/peaks/quant to JSON. `'IncludeData'` true also exports spec.data/raw.fid |
| `exportJcampdx` | `nmr.io.exportJcampdx(nmrData, filePath)` | Export JCAMP-DX 5.01 AFFN. FID (real/imag interleaved) or Spectrum (real only). Round-trips with `loadJcampDx` (ADR-029) |
| `exportNmrMl` | `nmr.io.exportNmrMl(nmrData, filePath)` | Export nmrML 1.0 XML. Complex128 base64 encoding. Round-trips with `loadNmrMl` (ADR-029) |

#### loadJcampDx — Supported LDRs
| LDR | Support | Notes |
|---|---|---|
| `##.OBSERVE FREQUENCY` | ✅ | → `params.bf` (MHz) |
| `##.OBSERVE NUCLEUS` | ✅ | Strips `^`, normalizes |
| `##.SWEEP WIDTH` | ✅ | → `params.sw_hz`. Estimated from X-axis if absent |
| `##ORIGIN` | ✅ | → `info.orig_vendor` |
| `##XYDATA` AFFN | ✅ | Space/comma-delimited numeric |
| `##XYDATA` ASDF SQZ | ✅ | `@`, `A-I`, `a-i` character encoding |
| `##XYDATA` ASDF DIF | ✅ | `J-R`, `j-r` difference encoding |
| `##XYDATA` ASDF DUP | ✅ | `S-Z` (S=9..Z=2) repeat encoding |
| `##XYDATA` PAC | ❌ | Not supported |
| NTUPLES (R+I pages) FID | ✅ | `##DATA CLASS=NTUPLES` + `##DATA TYPE=NMR FID`. Combines R/I pages into complex `raw.fid` (JDX-7) |
| NTUPLES (R+I pages) SPECTRUM | ✅ | `##DATA CLASS=NTUPLES` + `##DATA TYPE=NMR SPECTRUM`. Combines R/I pages into complex `spec.data` (JDX-7) |

### Common Parser Output

All parsers return an identical `nmrData` struct. Key fields:
- `raw.fid` (complex double), `raw.dim`, `raw.time`
- `params.bf`, `params.sw_hz`, `params.npts`, `params.nucleus`, `params.ref_ppm`
- `spec.*` (set after FFT); also pre-set for spectrum inputs (ADR-025)
- `proc.*`, `info.vendor`, `info.source_path`, `info.orig_header`

---

## nmr.processing — Spectral Processing (26 functions)

All processing functions follow `nmrData` in → `nmrData` out. Operations are automatically recorded in `proc.history`.
🟢 = Auto (default behavior) / 🟡 = Preset (experiment-type configured) / 🔵 = Manual (data-specific) → Details: [preset_catalog.md](../preset_catalog.md)

### Preset (Pipeline Batch Application)

| Function | Signature | Key Options | Automation | Description |
|---|---|---|:---:|---|
| `applyPreset` | `nmrData = nmr.processing.applyPreset(nmrData, presetName, ...)` | `'SkipPreFFT'` (false), `'SkipPhase'` (false) | 🟡 Preset | One-line experiment-type pipeline: applyWindow→zeroFill→doFFT→autoPhase→correctBaseline→pickPeaks. Supports 7 presets → [preset_catalog.md](../preset_catalog.md) |

### Pre-processing (Before FFT)

| Function | Signature | Key Options | Automation | Description |
|---|---|---|:---:|---|
| `applyWindow` | `nmrData = nmr.processing.applyWindow(nmrData, type, ...)` | `'lb'` (Hz), `'gf'` — type: `'em'`/`'gm'`/`'sine'`/`'matched'` | 🟡 Preset | Apply apodization window to FID. lb values are nucleus-dependent (¹H: 0.3, ¹³C: 2.0, ¹⁹F: 1.0). matched: `'t2star'`, `'lbScale'`, `'stat'` |
| `zeroFill` | `nmrData = nmr.processing.zeroFill(nmrData, ...)` | `'factor'` (2), `'npts'` (explicit) | 🟢 Auto | Zero-fill FID. Rounds up to next power of 2 |

### FFT

| Function | Signature | Key Options | Automation | Description |
|---|---|---|:---:|---|
| `doFFT` | `nmrData = nmr.processing.doFFT(nmrData, ...)` | `'inverse'` (false), `'firstPointCorr'` (true) | 🟢 Auto | 1D FFT/iFFT |
| `doFFT2D` | `nmrData = nmr.processing.doFFT2D(nmrData, ...)` | `'firstPointCorr'` (true) | 🟢 Auto | 2D FFT. Auto-detects FnMODE (States/TPPI/Echo-AntiEcho) |

### Phase Correction

| Function | Signature | Key Options | Automation | Description |
|---|---|---|:---:|---|
| `autoPhase` | `nmrData = nmr.processing.autoPhase(nmrData, ...)` | `'nStart'` (1), `'method'` | 🟢 / 🟡 | Entropy-minimization autophase (Chen 2002). Standard experiments: Auto. Water-suppressed: requires `method='abs', nStart=4, penalty=0.5` (Preset). `neg_integral_ratio` warning threshold: ¹H=0.10 / sparse (¹³C etc.)=0.60 (nucleus-dependent) |
| `correctPhase` | `nmrData = nmr.processing.correctPhase(nmrData, ph0, ph1, ...)` | `'pivot'` (0.5) | 🔵 Manual | Manual phase correction |
| `autoPhaseF1` | `nmrData = nmr.processing.autoPhaseF1(nmrData, ...)` | `'order'` (1), `'method'`, `'nStart'` (1), `'ph0_init'` (0), `'ph1_init'` (0) | 🟡 Preset | 2D F1 autophase via F2-integral projection entropy minimization. Auto-assigns `proc.phase_quality_f1` (ADR-024) |
| `correctPhaseF1` | `nmrData = nmr.processing.correctPhaseF1(nmrData, ph0, ph1, ...)` | `'pivot'` (0.5) | 🔵 Manual | Manual F1 phase correction. Applies uniformly across all F2 rows (broadcast). ADR-024 |
| `interactivePhase` | `nmrDataOut = nmr.processing.interactivePhase(nmrData, ...)` | `'Title'` | 🔵 Manual | uifigure slider UI (R2025a+, migrated in FUE-5) |

### Baseline & Reference

| Function | Signature | Key Options | Automation | Description |
|---|---|---|:---:|---|
| `correctBaseline` | `nmrData = nmr.processing.correctBaseline(nmrData, ...)` | `'method'` (`'poly'`/`'als'`/`'snip'`/`'auto'`), `'degree'`, `'lambda'`, `'p_asym'`, `'niter'` | 🟢 / 🟡 | Baseline correction. Default `'poly'` is Auto. `'auto'` selects nucleus-dependent method (¹H→als, else→snip) as Preset. `offset_ratio` warning threshold: ¹H=1.0 / sparse (¹³C etc.)=3.0 (nucleus-dependent). ADR-021 |
| `setReference` | `nmrData = nmr.processing.setReference(nmrData, refPpm, ...)` | `'peakPpm'` | 🔵 Manual | Non-destructive ppm reference shift (ADR-001) |
| `calibrateReference` | `nmrData = nmr.processing.calibrateReference(nmrData, ...)` | `'solvent'`, `'windowPpm'`, `'axis'` (`'F2'`) | 🟡 Preset | Automatic calibration using residual solvent peak |

### Peak Picking & Fitting

| Function | Signature | Key Options | Automation | Description |
|---|---|---|:---:|---|
| `pickPeaks` | `nmrData = nmr.processing.pickPeaks(nmrData, ...)` | `'minHeight'`, `'minProm'` (0.02), `'maxWidth'`, `'excludeRegions'` (Nx2, []) | 🟢 / 🟡 | `findpeaks` wrapper. Standard: Auto. Water-suppressed: requires `excludeRegions=[4.2 5.2], minProm=0.001` (Preset) |
| `fitPeaks` | `nmrData = nmr.processing.fitPeaks(nmrData, ...)` | `'model'` (`'lorentzian'`/`'voigt'`), `'fitMode'` (`'auto'`/`'individual'`), `'baselineModel'` (`'none'`/`'constant'`/`'linear'`), `'fitRange'` | 🟡 Preset | Lorentzian/pseudo-Voigt fitting. T2* calculation with simultaneous overlap fit (ADR-022) |
| `detectCorrelations` | `nmrData = nmr.processing.detectCorrelations(nmrData, ...)` | `'MinHeight'` (0.05), `'HalfWin'` (3), `'Type'` (`''`), `'UseAbs'` (false) | 🟡 Preset | Detect 2D cross-peak local maxima → stored in `nmrData.correlations`. No Image Processing Toolbox required (ADR-023 rev.1) |

#### detectCorrelations Output Fields (`nmrData.correlations(k)`, ADR-023 rev.1)

| Field | Type | Description |
|---|---|---|
| `ppm_f2` | double | F2 ppm coordinate |
| `ppm_f1` | double | F1 ppm coordinate |
| `intensity` | double | Normalized intensity (0–1, relative to max peak) |
| `type` | char | Experiment type: `'COSY'`/`'TOCSY'`/`'HSQC'`/`'HMBC'`/`'NOESY'`/`'unknown'` |
| `semantic_tag` | char | Semantic label: `'H-H_bond'`/`'H-C_1bond'`/`'H-C_longrange'`/`'H-H_spatial'`/`''` |
| `confidence` | double | Confidence score [0–1]. Equal to normalized intensity |
| `peak_idx_f2` | double | F2 grid index (optional field) |
| `peak_idx_f1` | double | F1 grid index (optional field) |

> **Precondition**: `proc.isFT=true`, `raw.dim=2`, `spec.ppm_f1` exists (satisfied after `doFFT2D`)

### SNR & T2* Estimation

| Function | Signature | Key Options | Automation | Description |
|---|---|---|:---:|---|
| `estimateSNR` | `nmrData = nmr.processing.estimateSNR(nmrData, ...)` | `'noiseRegion'` (ppm range) | 🟢 Auto | ASTM E386-90 compliant SNR. Sets `proc.snr` + `proc.snr_noise_region` |
| `estimateSNR2D` | `nmrData = nmr.processing.estimateSNR2D(nmrData, ...)` | `'noiseRegion'`, `'noiseRegion_f1'`, `'noiseFrac'` | 🟢 Auto | SNR estimation for 2D spectra. Corner-noise method. Adds F1 fields to `proc.snr_noise_region` |
| `estimateT2starFid` | `t2star = nmr.processing.estimateT2starFid(nmrData, ...)` | `'peakPpm'`, `'noiseFrac'` (0.1) | 🟡 Preset | T2* estimation via log-linear regression in time domain. No Toolbox required |
| `optimizeMatchedLbScale` | `result = nmr.processing.optimizeMatchedLbScale(nmrData, ...)` | `'lwPenaltyWeight'` (0.5), `'lwRefHz'` (2.5), `'lbCandidates'` | 🟡 Preset | Automatic matched-filter LB optimization using multiplicative penalty |

### qNMR

| Function | Signature | Key Options | Automation | Description |
|---|---|---|:---:|---|
| `integrate` | `nmrData = nmr.processing.integrate(nmrData, regions, ...)` | `'method'` (`'simpson'`/`'trapz'`), `'baselineCorr'` | 🔵 Manual | Integrate ppm regions using Simpson's rule. Stored in `quant.regions` |
| `quantify` | `nmrData = nmr.processing.quantify(nmrData, reference, targets, ...)` | `'scaleFactor'` (1.0), `'u_mass_mg'` (0.1), `'u_mass_ref_mg'`, `'u_purity_ref'`, `'u_mw_ref_rel'`, `'u_mw_x_rel'`, `'u_integral_rel'`, `'k_coverage'` (2.0) | 🔵 Manual | Internal standard qNMR. GUM 2008 compliant uncertainty propagation. Sets `quant.results` + `quant.reference` |
| `validateQuant` | `nmrData = nmr.processing.validateQuant(nmrData, ...)` | `'d1'`, `'t1max'`, `'Integrals'` (n×M), `'temp'` (K) | 🔵 Manual | Validate qNMR conditions (traffic-light logic). ADR-014/015 |

### DEPT Classification & Assignment

| Function | Signature | Key Options | Automation | Description |
|---|---|---|:---:|---|
| `classifyDeptMultiplicity` | `result = nmr.processing.classifyDeptMultiplicity(dept45, dept90, dept135, ...)` | `'MinHeight'` (0.02), `'PpmTol'` (0.1) | 🔵 Manual | Classify CH/CH₂/CH₃ from DEPT-45/90/135 three-angle measurements using sin^n rule. Returns struct array (`.ppm`, `.multiplicity`, `.intensity_*`) |
| `editHsqcWithDept` | `nmrData = nmr.processing.editHsqcWithDept(nmrData, deptResult, ...)` | `'PpmTol'` (0.1) | 🔵 Manual | Attach DEPT multiplicity classification to HSQC correlations. Sets `correlations(k).multiplicity` |
| `addAssignment` | `nmrData = nmr.processing.addAssignment(nmrData, peak_id, atom_label, ...)` | `'Source'` (`'manual'`), `'Notes'` (`''`) | 🔵 Manual | Append ADR-027 compliant assignment entry to `nmrData.assignments` |

---

## nmr.visualization — Visualization (7 functions)

All functions accept `'Parent'` (UIAxes compatible, ADR-008) and `'Visible'` (ADR-010).

| Function | Signature | Key Options | Description |
|---|---|---|---|
| `plotSpectrum1D` | `ax = nmr.visualization.plotSpectrum1D(nmrData, ...)` | `'XLim'`, `'Title'`, `'PeakAnnot'` (auto), `'PeakAnnotMaxN'` (10), `'PeakAnnotMinSpacing'` (0.05), `'YLimFraction'`, `'YLimExcludeRegions'`, `'Style'`, `'Parent'`, `'Visible'` | Plot 1D spectrum. XDir=reverse |
| `plotFid` | `ax = nmr.visualization.plotFid(nmrData, ...)` | `'Part'` (`'real'`/`'imag'`/`'abs'`/`'both'`), `'Title'`, `'Parent'`, `'Visible'` | Plot FID time domain |
| `overlaySpectra` | `ax = nmr.visualization.overlaySpectra(nmrDataArray, ...)` | `'Labels'`, `'Colors'`, `'Normalize'`, `'XLim'` | Overlay multiple spectra |
| `plotContour2D` | `[fig, ax] = nmr.visualization.plotContour2D(nmrData, ...)` | `'NLevels'`, `'ColorMap'`, `'Projections'` (true) | 2D contour plot with projections |
| `plotQNMR` | `fig = nmr.visualization.plotQNMR(nmrData, ...)` | | qNMR integration verification figure |
| `plotDOSY` | `[fig, ax] = nmr.visualization.plotDOSY(nmrData, ...)` | `'DRange'`, `'nLogD'` (256), `'SigmaLogD'` (0.05), `'Parent'`, `'Visible'`, `'Title'`, `'Colormap'` (`'hot'`) | 2D DOSY map (ppm × log D). Each ppm point rendered as Gaussian stripe. Requires `nmrData.dosy` + `nmrData.spec.ppm` (ADR-030) |
| `exportFigure` | `outPath = nmr.visualization.exportFigure(figOrAx, outPath, ...)` | `'Format'` (`'png'`/`'pdf'`/`'csv'`), `'DPI'` (300) | Export to PNG/PDF/CSV |

---

## nmr.ml — Multivariate Analysis (5 functions)

`toTable`/`buildFeatureMatrix` are pure transform functions that do not modify `nmrData` (ADR-016/017).

| Function | Signature | Key Options | Description |
|---|---|---|---|
| `toTable` | `T = nmr.ml.toTable(nmrDataArray, ...)` | `'PpmRange'`, `'NPts'` (1024), `'UseReal'` (true), `'Normalize'`, `'IncludeMeta'` | Convert nmrData array → interpolated MATLAB table. Columns `f0001`–`fN` (ADR-016) |
| `buildFeatureMatrix` | `T = nmr.ml.buildFeatureMatrix(nmrDataArray, ...)` | `'BinWidth'` (0.005), `'BinMethod'` (`'sum'`), `'Normalize'` (`'pqn'`), `'ExcludeRegions'` | Binned feature matrix + PQN normalization. Columns `b0001`–`bN` (ADR-017) |
| `runPCA` | `result = nmr.ml.runPCA(T, ...)` | `'NumComponents'` (3) | Principal Component Analysis. Returns `result.scores`/`loadings`/`explained` (ADR-018) |
| `runPLSDA` | `result = nmr.ml.runPLSDA(T, labels, ...)` | `'NumComponents'` (5), `'CVFolds'` | PLS-DA discriminant analysis. VIP scores + cross-validation (ADR-018) |
| `attachMl` | `nmrData = nmr.ml.attachMl(nmrData, mlData)` | | Store ML results in `nmrData.ml` (ADR-020) |

---

## nmr.relax — Relaxation Analysis (6 functions)

| Function | Signature | Key Options | Description |
|---|---|---|---|
| `fitRelaxation` | `result = nmr.relax.fitRelaxation(delays, intensities, experiment, ...)` | experiment: `'T1_IR'`/`'T1_SR'`/`'T2_SE'`/`'T2_CPMG'`/`'T2_biexp'` | T1/T2 relaxation fitting. Bi-exponential model + AIC/BIC model selection (ADR-019/028) |
| `plotRelaxation` | `fig = nmr.relax.plotRelaxation(result, ...)` | `'Parent'`, `'Visible'` | Visualize fitting curve. Supports T2_biexp component decomposition |
| `attachRelax` | `nmrData = nmr.relax.attachRelax(nmrData, relaxResult)` | | Store relaxation results in `nmrData.relax` (ADR-020) |
| `computeDosyB` | `bValues = nmr.relax.computeDosyB(nmrData)` | | Compute Stejskal-Tanner b-factor. `b = (γδg)²(Δ-δ/3)`. Uses `raw.grad`/`params.dosy_delta`/`params.dosy_Delta`/`params.nucleus` (ADR-030) |
| `fitDOSY` | `result = nmr.relax.fitDOSY(bValues, specMatrix, ...)` | `'MinSNR'` (3.0), `'MaxIter'` (1000), `'TolFun'` (1e-9), `'TolX'` (1e-9) | Mono-exponential DOSY fitting `I(b)=I₀·exp(-bD)`. Independent `fit()` per ppm point. Requires Curve Fitting Toolbox (ADR-030) |
| `attachDosy` | `nmrData = nmr.relax.attachDosy(nmrData, result)` | | Store DOSY fit results in `nmrData.dosy` (ADR-030) |

---

## nmr.util — Utilities (6 functions/classes)

| Function / Class | Signature | Description |
|---|---|---|
| `calcAxes` | `nmrData = nmr.util.calcAxes(nmrData)` | Idempotent recalculation of ppm/Hz axes from `bf`/`sw_hz`/`npts`/`ref_ppm` (ADR-001). Also handles 2D `_f1` axes |
| `detectVendor` | `vendor = nmr.util.detectVendor(dataPath)` | Auto-detect Varian/Bruker/JEOL from file/folder structure |
| `isVerified2D` | `tf = nmr.util.isVerified2D(nmrData)` | Check whether a 2D experiment type is verified across all vendors. Returns `false` for `raw.dim ~= 2` / undefined/empty `info.experiment` (fail-safe). Returns `true` only for rows with all-vendor ✅ in the compatibility matrix. Used for App GUI gray-out logic |
| `nucleusTable` | `classdef nmr.util.nucleusTable` | Nucleus constants for 10 nuclei. Methods: `gamma_rel`/`ppm_range`/`inferBf`/`isPpmInRange` |
| `log` | `classdef nmr.util.log` | Logging utility. Static methods: `.info`/`.warn`/`.err`/`.debug`/`.print`/`.progress` |
| `printMeta` | `nmr.util.printMeta(nmrData)` | Print nmrData metadata summary to console (VIS-7). Shows vendor, nucleus, BF, SW, Npts, solvent, processing state, SNR. Includes F1 parameters for 2D data |

---

## nmr.pipeline — Orchestration (2 functions)

| Function | Signature | Key Options | Description |
|---|---|---|---|
| `makeRunDir` | `runDir = nmr.pipeline.makeRunDir(...)` | `'Prefix'`, `'BaseDir'` | Create timestamped run directory (`result/runs/<ts>/`) |
| `runReproduction` | `report = nmr.pipeline.runReproduction(...)` | | M4.5 reproduction validation (10 cases: Varian/Bruker/JEOL × 1H/13C/2D) |

---

## Architecture Notes

- **Package invocation**: After `addpath('src')`, call as `nmr.io.loadVarian(path)`
- **nmrData-invariant functions**: `toTable`, `buildFeatureMatrix`, `runPCA`, `runPLSDA`, `fitRelaxation` do not modify `nmrData`
- **Attach pattern**: `attachMl`/`attachRelax`/`attachDosy` explicitly store sub-structs
- **Name-Value options**: All functions accept Name-Value pairs via MATLAB `inputParser`
- **Complex preservation**: `spec.data` is always complex. `real()` is applied only at plotting/export time
