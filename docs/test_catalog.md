# Test Catalog — AnyNMR

> 🇯🇵 [日本語](ja/test_catalog.ja.md)

> **50 test classes** in `tests/unit/`.  
> Total: **1,420 PASS / 0 FAIL** (excluding `TestReproduction`).  
> `TestReproduction`: **15 tests** (full-pipeline integration tests with real data).  
> Grand total: **1,435 tests**.
>
> Run commands → [quickstart.md](quickstart.md)

---

## Test Execution

```matlab
% Quick check (~5 min) — daily use after unit-level changes
addpath(genpath("src"));
suite  = testsuite("tests/unit");
suite  = suite(~contains({suite.Name}, "Reproduction"));
runner = matlab.unittest.TestRunner.withNoPlugins;
results = runner.run(suite);
fprintf("RESULT: %d PASS / %d FAIL / %d Total\n", ...
    sum([results.Passed]), sum([results.Failed]), numel(results));

% Full check (~15 min) — after parser/processing changes
addpath(genpath("src"));
results = run(testsuite("tests/unit"));
fprintf("RESULT: %d PASS / %d FAIL / %d Total\n", ...
    sum([results.Passed]), sum([results.Failed]), numel(results));
```

---

## Test Classes — nmr.io

| Class | Functions Under Test | Category | Notes |
|---|---|---|---|
| `TestLoadBruker` | `nmr.io.loadBruker` | Parser / 1D | Bruker 1D: params, FID structure, GRPDLY correction, nucleus detection |
| `TestLoadBruker2D` | `nmr.io.loadBruker` | Parser / 2D | Bruker 2D: ser, acqu2s, FnMODE detection, F1 params |
| `TestLoadBrukerDOSY` | `nmr.io.loadBruker` | Parser / DOSY | DOSY pseudo-2D: `raw.grad`, `params.dosy_delta/Delta` from difflist/vdlist |
| `TestLoadVarian` | `nmr.io.loadVarian` | Parser / 1D | Varian 1D: procpar parsing, dtype detection, multi-block averaging; **³¹P nucleus normalization** (P31→'31P'), bf/sw_hz/npts value tests, int32 complex-type check (NUC-A5, 7 tests) |
| `TestLoadVarian2D` | `nmr.io.loadVarian` | Parser / 2D | Varian 2D: HSQC/COSY/¹⁵N-HSQC; F1 nucleus auto-detection |
| `TestLoadVarianDOSY` | `nmr.io.loadVarian` | Parser / DOSY | DOSY array: `gzlvl1`, DAC→T/m conversion, gt1/del |
| `TestLoadJeol` | `nmr.io.loadJeol` | Parser / 1D | JEOL JDF 1D: header parsing, endian detection, nucleus normalization |
| `TestLoadJeol2D` | `nmr.io.loadJeol` | Parser / 2D | JEOL JDF 2D: F1/F2 params, FnMODE |
| `TestLoadJeolArrayed` | `nmr.io.loadJeol` | Parser / Arrayed | Legacy Delta arrayed FID: multi-block complex matrix, dim=1 with nblocks |
| `TestLoadJcampDx` | `nmr.io.loadJcampDx` | Parser / JCAMP | AFFN, ASDF (SQZ/DIF/DUP), NTuples FID/Spectrum (JDX-7) |
| `TestLoadNmrMl` | `nmr.io.loadNmrMl` | Parser / nmrML | Complex128/64 base64 decode, nmrCV mapping |
| `TestExportJson` | `nmr.io.exportJson` | Export | params/info/proc/peaks/quant; correlations; NaN sanitization |
| `TestExportJcampdx` | `nmr.io.exportJcampdx` | Export | JCAMP-DX 5.01 AFFN; round-trip FID/spectrum |
| `TestExportNmrMl` | `nmr.io.exportNmrMl` | Export | nmrML 1.0 XML; round-trip Complex128 base64 |
| `TestValidateNmrData` | `nmr.io.validateNmrData` | Validation | Required fields, types, DOSY/2D/spec-input exemptions, assignments validation |

---

## Test Classes — nmr.processing

| Class | Functions Under Test | Category | Notes |
|---|---|---|---|
| `TestProcessing` | `doFFT`, `autoPhase`, `correctPhase`, `correctBaseline`, `pickPeaks`, `zeroFill`, `setReference`, `estimateSNR`, `integrate` | Processing / Core | Comprehensive single-function tests for core pipeline steps |
| `TestApplyPreset` | `nmr.processing.applyPreset` | Processing / Preset | All 7 presets: pipeline execution, SkipPreFFT/SkipPhase options |
| `TestAutoPhaseF1` | `nmr.processing.autoPhaseF1`, `correctPhaseF1` | Processing / Phase 2D | 2D F1 phase correction, `proc.phase_quality_f1`, ADR-024 |
| `TestDoFFT2D` | `nmr.processing.doFFT2D` | Processing / FFT 2D | All FnMODE: States, TPPI, States-TPPI, Echo-AntiEcho, QF |
| `TestCalibrateReference` | `nmr.processing.calibrateReference` | Processing / Reference | Solvent residual peak detection and ppm calibration |
| `TestFitPeaks` | `nmr.processing.fitPeaks` | Processing / Fitting | Lorentzian/Voigt, overlapping peaks, T2* output, ADR-022 |
| `TestDetectCorrelations` | `nmr.processing.detectCorrelations` | Processing / 2D | Cross-peak detection, 6 required fields, semantic_tag, ADR-023 |
| `TestEstimateSNR` | `nmr.processing.estimateSNR` | Processing / SNR | ASTM E386-90, noise region, `proc.snr` and `proc.snr_noise_region` |
| `TestEstimateSNR2D` | `nmr.processing.estimateSNR2D` | Processing / SNR 2D | Corner-noise method, F1 fields in `proc.snr_noise_region` |
| `TestEstimateT2starFid` | `nmr.processing.estimateT2starFid` | Processing / T2* | FID log-linear regression, no Toolbox required |
| `TestIntegrate` | `nmr.processing.integrate` | Processing / qNMR | Simpson/trapz integration, region storage in `quant.regions` |
| `TestQuantify` | `nmr.processing.quantify`, `validateQuant` | Processing / qNMR | Internal-standard quantification, GUM uncertainty, ICH Q2, ADR-014/015 |
| `TestClassifyDeptMultiplicity` | `nmr.processing.classifyDeptMultiplicity` | Processing / DEPT | CH/CH₂/CH₃ classification from DEPT-45/90/135, sin^n rule |
| `TestEditHsqcWithDept` | `nmr.processing.editHsqcWithDept` | Processing / DEPT | DEPT→HSQC multiplicity annotation, `correlations.multiplicity` |
| `TestAddAssignment` | `nmr.processing.addAssignment` | Processing / Assignment | Struct array accumulation, required fields, ADR-027 |

---

## Test Classes — nmr.visualization

| Class | Functions Under Test | Category | Notes |
|---|---|---|---|
| `TestVisualization` | `plotSpectrum1D`, `plotFid`, `overlaySpectra`, `plotQNMR`, `exportFigure` | Visualization | Handle return, XDir, normalization, export formats |
| `TestPlotContour2D` | `nmr.visualization.plotContour2D` | Visualization / 2D | Contour levels, projections, return handles |
| `TestPlotDOSY` | `nmr.visualization.plotDOSY` | Visualization / DOSY | Gaussian stripe map, DRange/nLogD/colormap options, ADR-030 |

---

## Test Classes — nmr.ml

| Class | Functions Under Test | Category | Notes |
|---|---|---|---|
| `TestToTable` | `nmr.ml.toTable` | ML / Feature Extraction | Table columns, interpolation, normalization, meta columns |
| `TestBuildFeatureMatrix` | `nmr.ml.buildFeatureMatrix` | ML / Feature Extraction | Binning, PQN normalization, exclusion regions, ADR-017 |
| `TestRunPCA` | `nmr.ml.runPCA` | ML / PCA | Scores, loadings, explained variance, orthogonality (ADR-018) |
| `TestRunPLSDA` | `nmr.ml.runPLSDA` | ML / PLS-DA | VIP scores, cross-validation, classification accuracy (ADR-018) |
| `TestAttachMl` | `nmr.ml.attachMl` | ML / Struct | `nmrData.ml` field integrity (ADR-020) |

---

## Test Classes — nmr.relax

| Class | Functions Under Test | Category | Notes |
|---|---|---|---|
| `TestFitRelaxation` | `nmr.relax.fitRelaxation` | Relaxation | T1_IR/SR, T2_SE/CPMG, T2_biexp, AIC/BIC model selection (ADR-019/028) |
| `TestAttachRelax` | `nmr.relax.attachRelax` | Relaxation / Struct | `nmrData.relax` field integrity (ADR-020) |
| `TestComputeDosyB` | `nmr.relax.computeDosyB` | DOSY | Stejskal-Tanner b-factor formula, nucleus γ, unit consistency (ADR-030) |
| `TestFitDOSY` | `nmr.relax.fitDOSY` | DOSY | Single-exponential fit, MinSNR masking, convergence flags, CI bounds (ADR-030) |
| `TestAttachDosy` | `nmr.relax.attachDosy` | DOSY / Struct | `nmrData.dosy` field integrity (ADR-030) |

---

## Test Classes — nmr.util

| Class | Functions Under Test | Category | Notes |
|---|---|---|---|
| `TestCalcAxes` | `nmr.util.calcAxes` | Utility | Idempotent ppm/Hz recalculation, 1D/2D, ref_ppm shift, ADR-001 |
| `TestDetectVendor` | `nmr.util.detectVendor` | Utility | Bruker/Varian/JEOL/JCAMP-DX detection from path/filename |
| `TestNucleusTable` | `nmr.util.nucleusTable` | Utility | 10 nuclei: gamma_rel, ppm_range, inferBf, isPpmInRange |
| `TestPrintMeta` | `nmr.util.printMeta` | Utility | Output format, 1D/2D fields, SNR display |

---

## Test Classes — nmr.pipeline

| Class | Functions Under Test | Category | Notes |
|---|---|---|---|
| `TestMakeRunDir` | `nmr.pipeline.makeRunDir` | Pipeline | Timestamp dir creation, Prefix/BaseDir options, idempotency |

---

## Test Classes — Cross-Cutting

| Class | Scope | Category | Notes |
|---|---|---|---|
| `TestNmrDataConvention` | ADR naming conventions, struct field rules | Convention | ADR-005 forbidden patterns grep; ADR-023 correlations fields/types/values; ADR-027 assignments; `info.sample_id` |
| `TestReproduction` | `nmr.pipeline.runReproduction` | Integration | **15 tests** — full pipeline reconstitution of 10 reference cases (5 vendors × 1H/13C/2D). ~10 min. Real data required. |

---

## Coverage Summary

| Package | Test Classes | Coverage Focus |
|---|:---:|---|
| `nmr.io` | 15 | All 5 parsers (1D/2D/DOSY) + 3 exporters + validateNmrData |
| `nmr.processing` | 15 | Full pipeline: FFT, phase (1D/2D), baseline, peaks, qNMR, DEPT, assignment |
| `nmr.visualization` | 3 | All 7 visualization functions |
| `nmr.ml` | 5 | Feature extraction + PCA/PLS-DA + attach |
| `nmr.relax` | 5 | T1/T2 fitting + DOSY + attach |
| `nmr.util` | 4 | Axes, vendor detection, nucleus table, printMeta |
| `nmr.pipeline` | 1 | makeRunDir |
| Cross-cutting | 2 | Convention checks + integration (Reproduction) |
| **Total** | **50** | **1,435 tests (1,420 unit + 15 integration)** |

---

## Test Data Policy

Unit tests use **synthetic data only** and run without any external NMR files.
`TestReproduction` requires real NMR data in `data/` and is excluded from quick-check mode.
Smoke tests (`tests/smoke/`) require real data and are not counted in the totals above.
