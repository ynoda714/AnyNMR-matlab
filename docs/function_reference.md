[← README](../README.md) | 🇯🇵 [日本語](ja/function_reference.ja.md)

# Function Reference — src/+nmr/

> Available as `nmr.*` after `addpath('src')`.
> Algorithm rationale and test validation strategies → [algorithm_guide.md](algorithm_guide.md)

---

## The nmrData structure

Parsers use this common structure; fields vary with the input and vendor. Many processing functions take and return it.

| Field | Contents |
|---|---|
| `raw.fid`, `raw.dim`, `raw.time` | Complex FID (points × increments), 1 or 2, time axis (s) |
| `spec.data` | Complex spectrum (after FFT) |
| `spec.ppm`, `spec.hz` | Direct-dimension axes |
| `spec.ppm_f1`, `spec.hz_f1` | Indirect-dimension axes (2D) |
| `params.bf`, `params.sw_hz`, `params.npts` | Frequency (MHz), spectral width (Hz), number of points |
| `params.nucleus`, `params.ref_ppm` | Nucleus such as `'1H'`, chemical shift at the centre of the axis |
| `proc.isFT`, `proc.isPhased`, `proc.ph0`, `proc.ph1`, `proc.history` | Processing state and history |
| `peaks`, `quant` | Added by peak picking and quantification |
| `info.vendor`, `info.source_path` | Origin of the data |

---

## nmr.io — Data Loading & Export

Parsers return a common `nmrData` structure with input- and vendor-dependent fields. Spectrum inputs have an empty `raw.fid` and populated `spec` fields.

| Function | Signature | Description |
|---|---|---|
| `loadAuto` | `nmrData = nmr.io.loadAuto(dataPath)` | Auto-detect vendor and load. Uses `detectVendor` then delegates to `loadBruker`/`loadVarian`/`loadJeol`/`loadJcampDx`/`loadNmrMl`. Standard entry point of the app |
| `loadBruker` | `nmrData = nmr.io.loadBruker(dataPath)` | Load Bruker experiment folder. Reads `acqus`+`fid`/`ser`. Includes GRPDLY time-domain correction. For DOSY: sets `raw.grad` (T/m), `params.dosy_delta`, `params.dosy_Delta` when available: `raw.grad` from `difflist`, `params.dosy_delta` from P[30], and `params.dosy_Delta` from D[20]. 2D data with non-uniform sampling (NUS) stop with an `unsupportedNus` error: there is no reconstruction. |
| `loadVarian` | `nmrData = nmr.io.loadVarian(dataPath)` | Load Varian/Agilent `.fid` folder. Reads `procpar`+`fid`. Status-bit data type detection. For 2D: auto-detects ¹⁵N F1 channel via `dn2`/`dfrq2` gyromagnetic ratio. For DOSY: detects `array="gzlvl1"` → sets `raw.grad` (T/m) via `gzlvl1`×`DAC_to_G`×0.01, sets `params.dosy_delta`/`params.dosy_Delta` from `gt1`/`del`. 2D data with non-uniform sampling (NUS) stop with an `unsupportedNus` error: there is no reconstruction. |
| `loadJeol` | `nmrData = nmr.io.loadJeol(dataPath)` | Load JEOL `.jdf` file. Reads fixed header fields through at least byte 1296, checks and stores the endian flag, and reads data in the byte order it gives. The digital filter group delay is computed from the filter parameters and removed; `params.grpdly` keeps the fraction. Without readable filter parameters the warning `nmr:io:loadJeol:filterUnknown` is raised and the FID is not shifted. Auto-handles legacy Delta format (BF/SW unit conversion, arrayed multi-FID). For DOSY: sets `raw.grad` (T/m) from companion files (`gradient_table.gdt/.gtb/.txt`) or `GRAD_AMP` block in same directory; sets `params.dosy_delta`/`params.dosy_Delta` from `DIFF_DELTA`/`DIFF_BIGDELTA` blocks. 2D data with non-uniform sampling (NUS) stop with an `unsupportedNus` error: there is no reconstruction. |
| `loadJcampDx` | `nmrData = nmr.io.loadJcampDx(filePath)` | Load JCAMP-DX `.jdx`/`.dx`. Supports AFFN + ASDF (SQZ/DIF/DUP). NMR FID → `raw.fid`; NMR SPECTRUM → `spec.data` + `proc.isFT=true` |
| `loadNmrMl` | `nmrData = nmr.io.loadNmrMl(filePath)` | Load nmrML `.nmrML` XML. Base64+IEEE754 FID decoding (Complex128/Complex64). nmrCV vocabulary mapping |
| `validateNmrData` | `nmr.io.validateNmrData(nmrData)` | Validate required fields in `nmrData` struct. Called after all parser outputs. Supports spectrum input mode. Exempts F1 parameter requirements for DOSY pseudo-2D data with nonempty `raw.grad` |
| `exportJson` | `nmr.io.exportJson(nmrData, filePath, ...)` | Export `nmrData` params/info/proc/peaks/quant to JSON. `'IncludeData'` defaults to false; true includes `orig_header` and the real parts of `spec.data` and `raw.fid` (JSON key `raw_fid_real`) |
| `exportJcampdx` | `nmr.io.exportJcampdx(nmrData, filePath)` | Export JCAMP-DX 5.01 AFFN. FID (real/imag interleaved) or Spectrum (real only). 1D only; spectrum round-trip preserves the real part only. Spectrum X values are Hz from the ppm reference; `ref_ppm`, group delay and first-point settings are kept in `##$ANYNMR_` labels |
| `exportNmrMl` | `nmr.io.exportNmrMl(nmrData, filePath)` | Export nmrML 1.0 XML. Complex128 base64 encoding. 1D only. `ref_ppm`, group delay and first-point settings are kept in `userParam` elements named `AnyNMR:`; the spectrum axis is regenerated from them. Other software ignores these elements |

#### loadJcampDx — Supported LDRs
| LDR | Support | Notes |
|---|---|---|
| `##.OBSERVE FREQUENCY` | ✅ | → `params.bf` (MHz) |
| `##.OBSERVE NUCLEUS` | ✅ | Strips `^`, normalizes |
| `##.SWEEP WIDTH` | ✅ | → `params.sw_hz`. Estimated from X-axis if absent; falls back to 5000 Hz if estimation is unavailable |
| `##ORIGIN` | ✅ | → `info.orig_vendor` |
| `##XYDATA` AFFN | ✅ | Space/comma-delimited numeric |
| `##XYDATA` ASDF SQZ | ✅ | `@`, `A-I`, `a-i` character encoding |
| `##XYDATA` ASDF DIF | ✅ | `J-R`, `j-r` difference encoding |
| `##XYDATA` ASDF DUP | ✅ | `S-Z` repeat counts: 1–8; `s` = 9; further digits may follow |
| `##XYDATA` PAC | Partial | Sequential signed numbers without separators are parsed; complete PAC coverage is unverified |
| NTUPLES (R+I pages) FID | ✅ | `##DATA CLASS=NTUPLES` + `##DATA TYPE=NMR FID`. Combines R/I pages into complex `raw.fid` |
| NTUPLES (R+I pages) SPECTRUM | ✅ | `##DATA CLASS=NTUPLES` + `##DATA TYPE=NMR SPECTRUM`. Combines R/I pages into complex `spec.data` |

### Common Parser Output

Parsers use a common `nmrData` structure; fields vary by input and vendor. Spectrum input has empty `raw.fid` and populated `spec` fields. Key fields:
- `raw.fid` (complex double), `raw.dim`, `raw.time`
- `params.bf`, `params.sw_hz`, `params.npts`, `params.nucleus`, `params.ref_ppm`
- `spec.*` (set after FFT); also pre-set for spectrum inputs
- `proc.*`, `info.vendor`, `info.source_path`, `info.orig_header`

---

## nmr.processing — Spectral Processing

`correctBaseline`, `integrate`, `pickPeaks` and `estimateSNR` raise `nmr:processing:<function>:not1D` for a 2D spectrum; a stack of 1D spectra (DOSY, T1) is accepted.

Many processing functions take and return `nmrData` and record operations in `proc.history`. Others return values or result structs, including `defaultLineBroadening`, `estimateT2starFid`, `optimizeMatchedLbScale`, and `classifyDeptMultiplicity`; a no-op such as an undersized `zeroFill` can return without a history entry.
🟢 = Auto (default behavior) / 🟡 = Preset (experiment-type configured) / 🔵 = Manual (data-specific) → Details: [preset_catalog.md](preset_catalog.md)

### Preset (Pipeline Batch Application)

| Function | Signature | Key Options | Automation | Description |
|---|---|---|:---:|---|
| `applyPreset` | `nmrData = nmr.processing.applyPreset(nmrData, presetName, ...)` | `'SkipPreFFT'` (false), `'SkipPhase'` (false) | 🟡 Preset | For 1D: applyWindow→zeroFill→doFFT→autoPhase→correctBaseline→pickPeaks. For 2D, uses doFFT2D and skips phase, baseline and peak picking. Existing processing and skip options can omit steps. Supports 7 presets → [preset_catalog.md](preset_catalog.md) |

### Pre-processing (Before FFT)

| Function | Signature | Key Options | Automation | Description |
|---|---|---|:---:|---|
| `applyWindow` | `nmrData = nmr.processing.applyWindow(nmrData, type, ...)` | `'lb'` (Hz), `'gf'` — type: `'em'`/`'gm'`/`'sine'`/`'matched'` | 🟡 Preset | Apply apodization window to FID. Function defaults: em lb 0.5 Hz, gm lb 0; presets specify nucleus-dependent values (¹H: 0.3, ¹³C: 2.0, ¹⁹F: 1.0). matched: `'t2star'`, `'lbScale'`, `'stat'` |
| `zeroFill` | `nmrData = nmr.processing.zeroFill(nmrData, ...)` | `'factor'` (2), `'npts'` (explicit) | 🟢 Auto | Zero-fill FID. Factor-based size rounds up to a power of 2; positive `npts` uses the specified size, with no change if it is at or below the current size |
| `defaultLineBroadening` | `lb = nmr.processing.defaultLineBroadening(nucleus)` | — | 🟢 Auto | Line broadening (Hz) the app uses by default: ¹³C 2.0, ¹⁹F 1.0, ³¹P 5.0, others 0.5 |
| `processFid` | `nmrData = nmr.processing.processFid(nmrData, winFunc, lb, zf)` | — | 🟡 Preset | `applyWindow` → `zeroFill` → `transformFid` in one call |

### FFT

| Function | Signature | Key Options | Automation | Description |
|---|---|---|:---:|---|
| `doFFT` | `nmrData = nmr.processing.doFFT(nmrData, ...)` | `'inverse'` (false), `'firstPointCorr'` (true) | 🟢 Auto | 1D FFT/iFFT. First-point correction applies only forward; when omitted, `proc.first_point_corr_skip` can disable it |
| `doFFT2D` | `nmrData = nmr.processing.doFFT2D(nmrData, ...)` | `'firstPointCorr'` (true) | 🟢 Auto | 2D FFT. Uses the required `params.fnmode_f1` to select States/TPPI/Echo-AntiEcho/QF/QF-N processing. When `'firstPointCorr'` is omitted, `proc.first_point_corr_skip` disables it in F2 only |
| `transformFid` | `nmrData = nmr.processing.transformFid(nmrData)` | — | 🟢 Auto | `doFFT2D` for 2D data, `doFFT` otherwise |

### Phase Correction

| Function | Signature | Key Options | Automation | Description |
|---|---|---|:---:|---|
| `autoPhase` | `nmrData = nmr.processing.autoPhase(nmrData, ...)` | `'nStart'` (1), `'method'`, `'order'` (1), `'ph0_init'` ([]), `'ph1_init'` (0), `'penalty'` (1), `'initFromFid'` (true) | 🟢 / 🟡 | Entropy-minimization autophase (Chen 2002). Standard experiments: Auto. Water-suppressed preset uses `method='abs', nStart=4, penalty=0.5`. `neg_integral_ratio` warning threshold: DOSY=0.50 (takes precedence), ¹H=0.10, other nuclei=0.60. In an inversion-recovery series the last column is made positive. For JEOL data without its group delay (except ¹⁹F), ph0/ph1 are fitted to the peak phases unless a search option is given (algorithm guide 3.5) |
| `correctPhase` | `nmrData = nmr.processing.correctPhase(nmrData, ph0, ph1, ...)` | `'pivot'` (0.5) | 🔵 Manual | Manual phase correction |
| `setPhase` | `nmrData = nmr.processing.setPhase(phaseRef, ph0, ph1)` | — | 🔵 Manual | Set the phase to absolute angles (degrees), relative to the angles recorded in `phaseRef.proc` |
| `autoPhaseF1` | `nmrData = nmr.processing.autoPhaseF1(nmrData, ...)` | `'order'` (1), `'method'`, `'nStart'` (1), `'ph0_init'` (0), `'ph1_init'` (0), `'penalty'` (1) | 🟡 Preset | 2D F1 autophase via F2-integral projection entropy minimization. Auto-assigns `proc.phase_quality_f1` |
| `correctPhaseF1` | `nmrData = nmr.processing.correctPhaseF1(nmrData, ph0, ph1, ...)` | `'pivot'` (0.5) | 🔵 Manual | Manual F1 phase correction. Applies uniformly across all F2 rows (broadcast). |
| `interactivePhase` | `nmrDataOut = nmr.processing.interactivePhase(nmrData, ...)` | `'Title'` | 🔵 Manual | uifigure slider UI |

### Baseline & Reference

| Function | Signature | Key Options | Automation | Description |
|---|---|---|:---:|---|
| `correctBaseline` | `nmrData = nmr.processing.correctBaseline(nmrData, ...)` | `'method'` (`'poly'`/`'als'`/`'snip'`/`'auto'`), `'degree'`, `'lambda'`, `'p_asym'`, `'niter'`, `'regions'`, `'threshold'` (0.05) | 🟢 / 🟡 | Baseline correction. Default `'poly'` is Auto. `'auto'` selects nucleus-dependent method (¹H→als, else→snip) as Preset. `offset_ratio` warning threshold: ¹H=1.0 / sparse (¹³C etc.)=3.0 (nucleus-dependent). |
| `setReference` | `nmrData = nmr.processing.setReference(nmrData, refPpm, ...)` | `'peakPpm'` | 🔵 Manual | Non-destructive ppm reference shift |
| `calibrateReference` | `nmrData = nmr.processing.calibrateReference(nmrData, ...)` | `'solvent'`, `'windowPpm'`, `'axis'` (`'F2'`) | 🟡 Preset | Automatic calibration using residual solvent peak |

### Peak Picking & Fitting

| Function | Signature | Key Options | Automation | Description |
|---|---|---|:---:|---|
| `pickPeaks` | `nmrData = nmr.processing.pickPeaks(nmrData, ...)` | `'minHeight'`, `'minProm'` (0.02), `'maxWidth'`, `'excludeRegions'` (Nx2, []) | 🟢 / 🟡 | `findpeaks` wrapper. Standard: Auto. Water-suppressed: requires `excludeRegions=[4.2 5.2], minProm=0.001` (Preset) |
| `fitPeaks` | `nmrData = nmr.processing.fitPeaks(nmrData, ...)` | `'model'` (`'lorentzian'`/`'voigt'`), `'fitMode'` (`'auto'`/`'individual'`), `'baselineModel'` (`'none'`/`'constant'`/`'linear'`), `'fitRange'` | 🟡 Preset | Lorentzian/pseudo-Voigt fitting. T2* calculation with simultaneous overlap fit |
| `detectCorrelations` | `nmrData = nmr.processing.detectCorrelations(nmrData, ...)` | `'MinHeight'` (0.05), `'HalfWin'` (3), `'Type'` (`''`), `'UseAbs'` (false) | 🟡 Preset | Detect 2D cross-peak local maxima → stored in `nmrData.correlations`. No Image Processing Toolbox required |

#### detectCorrelations Output Fields (`nmrData.correlations(k)`)

| Field | Type | Description |
|---|---|---|
| `ppm_f2` | double | F2 ppm coordinate |
| `ppm_f1` | double | F1 ppm coordinate |
| `intensity` | double | Normalized intensity (0–1, relative to max peak) |
| `type` | char | Experiment type: `'COSY'`/`'TOCSY'`/`'HSQC'`/`'N-HSQC'`/`'HMBC'`/`'NOESY'`/`'unknown'` |
| `semantic_tag` | char | Semantic label: `'H-H_bond'`/`'H-C_1bond'`/`'H-N_1bond'`/`'H-C_longrange'`/`'H-H_spatial'`/`''` |
| `confidence` | double | Confidence score [0–1]. Equal to normalized intensity |

Grid index fields `peak_idx_f2` and `peak_idx_f1` are not set by this function.

> **Precondition**: `proc.isFT=true`, `raw.dim=2`, `spec.ppm_f1` exists (satisfied after `doFFT2D`)

### SNR & T2* Estimation

| Function | Signature | Key Options | Automation | Description |
|---|---|---|:---:|---|
| `estimateSNR` | `nmrData = nmr.processing.estimateSNR(nmrData, ...)` | `'noiseRegion'` (ppm range), `'noiseFrac'` (0.05), `'threshold'` | 🟢 Auto | SNR: maximum real signal divided by the noise standard deviation after MAD outlier removal. Sets `proc.snr` + `proc.snr_noise_region` |
| `estimateSNR2D` | `nmrData = nmr.processing.estimateSNR2D(nmrData, ...)` | `'noiseRegion'`, `'noiseRegion_f1'`, `'noiseFrac'`, `'threshold'` | 🟢 Auto | SNR estimation for 2D spectra. Corner-noise method. Adds F1 fields to `proc.snr_noise_region` |
| `estimateT2starFid` | `t2star = nmr.processing.estimateT2starFid(nmrData, ...)` | `'peakPpm'`, `'noiseFrac'` (0.1), `'snrThreshold'` (3.0) | 🟡 Preset | T2* estimation via log-linear regression in time domain. No Toolbox required |
| `optimizeMatchedLbScale` | `result = nmr.processing.optimizeMatchedLbScale(nmrData, ...)` | `'lwPenaltyWeight'` (0.5), `'lwRefHz'` (2.5), `'lbCandidates'` | 🟡 Preset | Automatic matched-filter LB optimization using multiplicative penalty. `'firstPointCorr'` is passed to `doFFT` only when given |

### qNMR

| Function | Signature | Key Options | Automation | Description |
|---|---|---|:---:|---|
| `integrate` | `nmrData = nmr.processing.integrate(nmrData, regions, ...)` | `'method'` (`'simpson'`/`'trapz'`), `'baselineCorr'`, `'nH'`, `'label'`, `'sensitivity'` (false) | 🔵 Manual | Integrate ppm regions using trapz by default or Simpson's rule when selected. Stored in `quant.regions` |
| `quantify` | `nmrData = nmr.processing.quantify(nmrData, reference, targets, ...)` | `'scaleFactor'` (1.0), `'u_mass_mg'` (0.1), `'u_mass_ref_mg'`, `'u_purity_ref'`, `'u_mw_ref_rel'`, `'u_mw_x_rel'`, `'u_integral_rel'`, `'k_coverage'` (2.0) | 🔵 Manual | Internal standard qNMR. Combines relative uncertainty contributions in quadrature and applies the coverage factor. Sets `quant.results` + `quant.reference` |
| `validateQuant` | `nmrData = nmr.processing.validateQuant(nmrData, ...)` | `'d1'`, `'t1max'`, `'Integrals'` (n×M), `'temp'` (K), `'snr'` | 🔵 Manual | Validate qNMR conditions (traffic-light logic). |

### DEPT Classification & Assignment

| Function | Signature | Key Options | Automation | Description |
|---|---|---|:---:|---|
| `classifyDeptMultiplicity` | `result = nmr.processing.classifyDeptMultiplicity(dept45, dept90, dept135, ...)` | `'MinHeight'` (0.02), `'PpmTol'` (0.1) | 🔵 Manual | Classify CH/CH₂/CH₃ from DEPT-45/90/135 three-angle measurements using sin^n rule. Returns struct array (`.ppm`, `.multiplicity`, `.intensity_*`) |
| `editHsqcWithDept` | `nmrData = nmr.processing.editHsqcWithDept(nmrData, deptResult, ...)` | `'PpmTol'` (0.1) | 🔵 Manual | Attach DEPT multiplicity classification to HSQC correlations. Sets `correlations(k).multiplicity` |
| `addAssignment` | `nmrData = nmr.processing.addAssignment(nmrData, peak_id, atom_label, ...)` | `'Source'` (`'manual'`), `'Notes'` (`''`) | 🔵 Manual | Append an assignment entry to `nmrData.assignments` |

---

## nmr.visualization — Visualization

Plot functions accept `Parent` and `Visible` as listed below, except `plotQNMR` accepts only `Visible` and `exportFigure` accepts neither. `plotContour2D` accepts a figure or UIAxes; UIAxes omits projections and interactive features.

| Function | Signature | Key Options | Description |
|---|---|---|---|
| `plotSpectrum1D` | `ax = nmr.visualization.plotSpectrum1D(nmrData, ...)` | `'XLim'`, `'Title'`, `'PeakAnnot'` (auto), `'PeakAnnotMaxN'` (10), `'PeakAnnotMinSpacing'` (0.05), `'YLimFraction'`, `'YLimExcludeRegions'`, `'Style'`, `'Parent'`, `'Visible'` | Plot 1D spectrum. XDir=reverse |
| `plotFid` | `ax = nmr.visualization.plotFid(nmrData, ...)` | `'Part'` (`'real'`/`'imag'`/`'abs'`/`'both'`), `'Title'`, `'Parent'`, `'Visible'` | Plot FID time domain |
| `overlaySpectra` | `ax = nmr.visualization.overlaySpectra(nmrDataArray, ...)` | `'Labels'`, `'Colors'`, `'Normalize'`, `'XLim'`, `'NormExclude'`, `'YLimFraction'`, `'Parent'`, `'Visible'`, `'Title'` | Overlay multiple spectra |
| `plotContour2D` | `axC = nmr.visualization.plotContour2D(nmrData, ...)`<br>`[axC, hFig] = nmr.visualization.plotContour2D(nmrData, ...)` | `'Parent'` (figure or UIAxes), `'Mode'` (`'abs'`/`'real'`), `'Base'`, `'Factor'`, `'NLevels'` (16), `'ColorMode'` (`'standard'`/`'cbf'`/`'publication'`), `'ShowNeg'` (true), `'Interactive'` (true), `'Style'` (`'default'`/`'publication'`), `'Visible'` | 2D contour plot with projections; UIAxes omits projections and interactivity |
| `plotQNMR` | `fig = nmr.visualization.plotQNMR(nmrData, ...)` | `'Visible'`, `'Title'`, `'ShowIntCurve'` (true), `'ShowStatus'` (true) | qNMR integration verification figure |
| `plotDOSY` | `[fig, ax] = nmr.visualization.plotDOSY(nmrData, ...)` | `'DRange'`, `'nLogD'` (256), `'SigmaLogD'` (0.05), `'Parent'`, `'Visible'`, `'Title'`, `'Colormap'` (`'hot'`) | 2D DOSY map (ppm × log D). Gaussian stripes are rendered only for points with true `signalMask`, finite positive D and positive I0. Requires `nmrData.dosy.D`, `dosy.I0`, `dosy.signalMask` and `nmrData.spec.ppm` |
| `exportFigure` | `outPath = nmr.visualization.exportFigure(figOrAx, outPath, ...)` | `'Format'` (`'png'`/`'pdf'`/`'csv'`), `'DPI'` (300) | Export to PNG/PDF/CSV |

---

## nmr.ml — Multivariate Analysis

`toTable`/`buildFeatureMatrix` are pure transform functions that do not modify `nmrData`.

| Function | Signature | Key Options | Description |
|---|---|---|---|
| `toTable` | `T = nmr.ml.toTable(nmrDataArray, ...)` | `'PpmRange'`, `'NPts'` (1024), `'UseReal'` (true), `'Normalize'`, `'IncludeMeta'` | Convert nmrData array → interpolated MATLAB table. Columns `f0001`–`fN` |
| `buildFeatureMatrix` | `T = nmr.ml.buildFeatureMatrix(nmrDataArray, ...)` | `'BinWidth'` (0.005), `'BinMethod'` (`'sum'`), `'Normalize'` (`'pqn'`), `'ExcludeRegions'`, `'PpmRange'`, `'UseReal'` (true), `'IncludeMeta'` (true) | Binned feature matrix + PQN normalization. Columns `b0001`–`bN` |
| `runPCA` | `result = nmr.ml.runPCA(T, ...)` | `'NumComponents'` (min(N-1, nFeatures)), `'Scale'` (`'center'`), `'Algorithm'` (`'svd'`) | Principal Component Analysis. Returns `result.score`/`coeff`/`explained` |
| `runPLSDA` | `result = nmr.ml.runPLSDA(T, labels, ...)` | `'NumComponents'` (min(N-1, nFeatures, 10)), `'CVFolds'` (0), `'Scale'` (`'center'`) | PLS-DA discriminant analysis with VIP scores; cross-validation is optional and runs for CVFolds ≥ 2 |
| `attachMl` | `nmrData = nmr.ml.attachMl(nmrData, mlData)` | | Store ML results in `nmrData.ml` |

---

## nmr.relax — Relaxation Analysis

| Function | Signature | Key Options | Description |
|---|---|---|---|
| `fitRelaxation` | `result = nmr.relax.fitRelaxation(delays, intensities, experiment, ...)` | experiment: `'T1_IR'`/`'T1_SR'`/`'T2_CPMG'`/`'T2_biexp'`, `'MaxIter'` (1000), `'TolFun'` (1e-9), `'TolX'` (1e-9), `'Robust'` (`'off'`) | T1/T2 relaxation fitting, including a biexponential model. Returns AIC/BIC for comparison |
| `plotRelaxation` | `fig = nmr.relax.plotRelaxation(result, ...)` | `'Parent'`, `'Visible'` | Visualize fitting curve. Supports T2_biexp component decomposition |
| `attachRelax` | `nmrData = nmr.relax.attachRelax(nmrData, relaxResult)` | | Store relaxation results in `nmrData.relax` |
| `computeDosyB` | `bValues = nmr.relax.computeDosyB(nmrData)` | | Compute Stejskal-Tanner b-factor. `b = (γδg)²(Δ-δ/3)`. Uses `raw.grad`/`params.dosy_delta`/`params.dosy_Delta`/`params.nucleus` |
| `fitDOSY` | `result = nmr.relax.fitDOSY(bValues, specMatrix, ...)` | `'MinSNR'` (3.0), `'MaxIter'` (1000), `'TolFun'` (1e-9), `'TolX'` (1e-9) | Mono-exponential DOSY fitting `I(b)=I₀·exp(-bD)`. Independent `fit()` per ppm point. Requires Curve Fitting Toolbox |
| `attachDosy` | `nmrData = nmr.relax.attachDosy(nmrData, result)` | | Store DOSY fit results in `nmrData.dosy` |

---

## nmr.util — Utilities

| Function / Class | Signature | Description |
|---|---|---|
| `calcAxes` | `nmrData = nmr.util.calcAxes(nmrData)` | Idempotent recalculation of ppm/Hz axes from `bf`/`sw_hz`/`npts`/`ref_ppm`. Also handles 2D `_f1` axes |
| `detectVendor` | `vendor = nmr.util.detectVendor(dataPath)` | Auto-detect Varian/Bruker/JEOL/JCAMP-DX/nmrML from file/folder structure |
| `isVerified2D` | `tf = nmr.util.isVerified2D(nmrData)` | Check whether a 2D experiment type is verified across all vendors. Returns `false` for `raw.dim ~= 2` / undefined/empty `info.experiment` (fail-safe). Returns `true` only for rows with all-vendor ✅ in the compatibility matrix. Used for App GUI gray-out logic |
| `nucleusTable` | `classdef nmr.util.nucleusTable` | Nucleus constants for 10 nuclei. Static methods: `get`/`isKnown`/`inferBf`/`isPpmInRange`/`list`. `get` returns `nucleus`, `gamma_rel`, `ppm_min`, `ppm_max` |
| `log` | `classdef nmr.util.log` | Logging utility. Static methods: `.info`/`.warn`/`.err`/`.debug`/`.print`/`.progress` |
| `printMeta` | `nmr.util.printMeta(nmrData)` | Print nmrData metadata summary to console. Shows vendor, nucleus, BF, SW, Npts, solvent, processing state, SNR. Includes F1 parameters for 2D data |

---

## nmr.pipeline — Orchestration

| Function | Signature | Key Options | Description |
|---|---|---|---|
| `makeRunDir` | `runDir = nmr.pipeline.makeRunDir(...)` | `'Prefix'`, `'BaseDir'` | Create a timestamped run directory (default `result/runs/<ts>/`; configurable with `BaseDir`); returns the existing path if it already exists |
| `runReproduction` | `report = nmr.pipeline.runReproduction(...)` | `'OutputDir'` (empty: run directory with reproduction suffix), `'Headless'` (false) | Reproduction validation: 1H and 13C for Varian, Bruker and JEOL; COSY and HSQC for Bruker and JEOL |

---

## Architecture Notes

- **Package invocation**: After `addpath('src')`, call as `nmr.io.loadVarian(path)`
- **nmrData-invariant functions**: `toTable`, `buildFeatureMatrix`, `runPCA`, `runPLSDA`, `fitRelaxation` do not modify `nmrData`
- **Attach pattern**: `attachMl`/`attachRelax`/`attachDosy` explicitly store sub-structs
- **Name-Value options**: All functions accept Name-Value pairs via MATLAB `inputParser`
- **Complex preservation**: `spec.data` is always complex. `real()` is applied only at plotting/export time
