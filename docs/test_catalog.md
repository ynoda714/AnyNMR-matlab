[← README](../README.md) | 🇯🇵 [日本語](ja/test_catalog.ja.md)

# Test Catalog — AnyNMR

> **69 test classes** and **1,679 tests** in `tests/unit/`:
> 1,664 unit tests plus 15 integration tests in `TestReproduction`.
> With the real data in `data/external/`, a full run gives **1,679 PASS / 0 FAIL / 0 Incomplete**.
> Tests that need a real data file are skipped (Incomplete) without it.
>
> How to run → [Test Execution](#test-execution)

---

## Test Execution

```matlab
addpath("tests");
run_tests           % "quick" (default): unit tests without TestReproduction (~5 min)
run_tests("full")   % all unit tests, including TestReproduction (~15 min)
```

`run_tests("smoke")` and `run_tests("regression")` run the other two groups, which need real data.

---

## Test Classes — nmr.io

| Class | Functions Under Test | Category | Notes |
|---|---|---|---|
| `TestLoadBruker` | `nmr.io.loadBruker` | Parser / 1D | Bruker 1D: params, FID structure, GRPDLY correction, nucleus detection |
| `TestLoadBruker2D` | `nmr.io.loadBruker` | Parser / 2D | Bruker 2D: ser, acqu2s, FnMODE detection, F1 params |
| `TestLoadBrukerDOSY` | `nmr.io.loadBruker` | Parser / DOSY | DOSY pseudo-2D: `raw.grad`, `params.dosy_delta/Delta` from difflist |
| `TestLoadVarian` | `nmr.io.loadVarian` | Parser / 1D | Varian 1D: procpar parsing, dtype detection, multi-block averaging; **³¹P nucleus normalization** (P31→'31P'), bf/sw_hz/npts value tests, int32 complex-type check (7 tests) |
| `TestLoadVarian2D` | `nmr.io.loadVarian` | Parser / 2D | Varian 2D: HSQC/COSY/¹⁵N-HSQC; F1 nucleus auto-detection |
| `TestLoadVarianDOSY` | `nmr.io.loadVarian` | Parser / DOSY | DOSY array: `gzlvl1`, DAC→T/m conversion, gt1/del |
| `TestLoadJeol` | `nmr.io.loadJeol` | Parser / 1D | JEOL JDF 1D: header parsing, endian detection, nucleus normalization |
| `TestLoadJeol2D` | `nmr.io.loadJeol` | Parser / 2D | JEOL JDF 2D: F1/F2 params, FnMODE |
| `TestLoadJeolArrayed` | `nmr.io.loadJeol` | Parser / Arrayed | Legacy Delta arrayed FID: multi-block complex matrix, dim=1 with nblocks |
| `TestLoadJcampDx` | `nmr.io.loadJcampDx` | Parser / JCAMP | AFFN, ASDF (SQZ/DIF/DUP), NTuples FID/Spectrum |
| `TestLoadNmrMl` | `nmr.io.loadNmrMl` | Parser / nmrML | Complex128/64 base64 decode, nmrCV mapping |
| `TestExportJson` | `nmr.io.exportJson` | Export | params/info/proc/peaks/quant; correlations; NaN sanitization |
| `TestExportJcampdx` | `nmr.io.exportJcampdx` | Export | JCAMP-DX 5.01 AFFN; round-trip FID/spectrum |
| `TestExportNmrMl` | `nmr.io.exportNmrMl` | Export | nmrML 1.0 XML; round-trip Complex128 base64 |
| `TestValidateNmrData` | `nmr.io.validateNmrData` | Validation | Required fields, types, DOSY/2D/spec-input exemptions, assignments validation |
| `TestLoadAuto` | `nmr.io.loadAuto` | Routing | Unknown-path errors, end-to-end JCAMP-DX routing |
| `TestLoadJeolAxis` | `nmr.io.loadJeol` | Parser / Positions | ppm positions of 1D and 2D signals; digital filter group delay; processed spectra, big-endian and short data blocks; a (complex, complex) plane is not read as arrayed. Real-data checks are skipped without the files |
| `TestBrokenParameters` | `loadBruker`, `loadVarian` | Parser / input limits | A missing parameter is reported by name |
| `TestNusRejected` | `loadBruker`, `loadVarian`, `loadJeol` | Parser / input limits | Non-uniformly sampled 2D data are refused |
| `TestExportRoundTrip` | `exportJcampdx`, `exportNmrMl` and their loaders | Export | The ppm reference and first-point settings survive a round trip |

---

## Test Classes — nmr.processing

| Class | Functions Under Test | Category | Notes |
|---|---|---|---|
| `TestProcessing` | `applyWindow`, `zeroFill`, `doFFT`, `autoPhase`, `correctPhase`, `correctBaseline`, `pickPeaks`, `setReference`, `estimateSNR`, `optimizeMatchedLbScale` | Processing / Core | Comprehensive single-function tests for core pipeline steps |
| `TestApplyPreset` | `nmr.processing.applyPreset` | Processing / Preset | All 7 presets: pipeline execution, SkipPreFFT/SkipPhase options |
| `TestAutoPhaseF1` | `nmr.processing.autoPhaseF1`, `correctPhaseF1` | Processing / Phase 2D | 2D F1 phase correction, `proc.phase_quality_f1` |
| `TestDoFFT2D` | `nmr.processing.doFFT2D` | Processing / FFT 2D | All FnMODE: States, TPPI, States-TPPI, Echo-AntiEcho, QF |
| `TestCalibrateReference` | `nmr.processing.calibrateReference` | Processing / Reference | Solvent residual peak detection and ppm calibration |
| `TestFitPeaks` | `nmr.processing.fitPeaks` | Processing / Fitting | Lorentzian/Voigt, overlapping peaks, T2* output |
| `TestDetectCorrelations` | `nmr.processing.detectCorrelations` | Processing / 2D | Cross-peak detection, 6 required fields, semantic_tag |
| `TestEstimateSNR` | `nmr.processing.estimateSNR` | Processing / SNR | ASTM E386-90, noise region, `proc.snr` and `proc.snr_noise_region` |
| `TestEstimateSNR2D` | `nmr.processing.estimateSNR2D` | Processing / SNR 2D | Corner-noise method, F1 fields in `proc.snr_noise_region` |
| `TestEstimateT2starFid` | `nmr.processing.estimateT2starFid` | Processing / T2* | FID log-linear regression, no Toolbox required |
| `TestProcessingGuards` | `correctBaseline`, `integrate`, `pickPeaks`, `estimateSNR`, `estimateT2starFid` | Processing / input limits | 2D refusal, one-point region, SNIP window wider than the spectrum |
| `TestIntegrate` | `nmr.processing.integrate` | Processing / qNMR | Simpson/trapz integration, region storage in `quant.regions` |
| `TestQuantify` | `nmr.processing.quantify`, `validateQuant` | Processing / qNMR | Internal-standard quantification, GUM uncertainty, validation thresholds |
| `TestClassifyDeptMultiplicity` | `nmr.processing.classifyDeptMultiplicity` | Processing / DEPT | CH/CH₂/CH₃ classification from DEPT-45/90/135, sin^n rule |
| `TestEditHsqcWithDept` | `nmr.processing.editHsqcWithDept` | Processing / DEPT | DEPT→HSQC multiplicity annotation, `correlations.multiplicity` |
| `TestAddAssignment` | `nmr.processing.addAssignment` | Processing / Assignment | Struct array accumulation, required fields |
| `TestProcessFid` | `processFid`, `transformFid`, `defaultLineBroadening`, `setPhase` | Processing / FID pipeline | 1D and 2D samples; default line broadening by nucleus |
| `TestPeakPositions2D` | `doFFT2D` | Processing / Positions | A 2D signal appears at its shift on both axes (Bruker, Varian) |

---

## Test Classes — nmr.visualization

| Class | Functions Under Test | Category | Notes |
|---|---|---|---|
| `TestVisualization` | `plotSpectrum1D`, `plotFid`, `overlaySpectra`, `plotQNMR`, `exportFigure`, `nmr.processing.interactivePhase` | Visualization | Handle return, XDir, normalization, export formats |
| `TestPlotContour2D` | `nmr.visualization.plotContour2D` | Visualization / 2D | Contour levels, projections, return handles |
| `TestPlotDOSY` | `nmr.visualization.plotDOSY` | Visualization / DOSY | Gaussian stripe map, DRange/nLogD/colormap options |

---

## Test Classes — nmr.ml

| Class | Functions Under Test | Category | Notes |
|---|---|---|---|
| `TestToTable` | `nmr.ml.toTable` | ML / Feature Extraction | Table columns, interpolation, normalization, meta columns |
| `TestBuildFeatureMatrix` | `nmr.ml.buildFeatureMatrix` | ML / Feature Extraction | Binning, PQN normalization, exclusion regions |
| `TestRunPCA` | `nmr.ml.runPCA` | ML / PCA | Scores, loadings, explained variance, orthogonality |
| `TestRunPLSDA` | `nmr.ml.runPLSDA` | ML / PLS-DA | VIP scores, cross-validation, classification accuracy |
| `TestAttachMl` | `nmr.ml.attachMl` | ML / Struct | `nmrData.ml` field integrity |

---

## Test Classes — nmr.relax

| Class | Functions Under Test | Category | Notes |
|---|---|---|---|
| `TestFitRelaxation` | `nmr.relax.fitRelaxation` | Relaxation | T1_IR/SR, T2_CPMG, T2_biexp, AIC/BIC model selection |
| `TestAttachRelax` | `nmr.relax.attachRelax` | Relaxation / Struct | `nmrData.relax` field integrity |
| `TestComputeDosyB` | `nmr.relax.computeDosyB` | DOSY | Stejskal-Tanner b-factor formula, nucleus γ, unit consistency |
| `TestFitDOSY` | `nmr.relax.fitDOSY` | DOSY | Single-exponential fit, MinSNR masking, convergence flags, CI bounds |
| `TestAttachDosy` | `nmr.relax.attachDosy` | DOSY / Struct | `nmrData.dosy` field integrity |

---

## Test Classes — nmr.util

| Class | Functions Under Test | Category | Notes |
|---|---|---|---|
| `TestCalcAxes` | `nmr.util.calcAxes` | Utility | Idempotent ppm/Hz recalculation, 1D/2D, ref_ppm shift |
| `TestDetectVendor` | `nmr.util.detectVendor` | Utility | Bruker/Varian/JEOL/JCAMP-DX detection from path/filename |
| `TestNucleusTable` | `nmr.util.nucleusTable` | Utility | 10 nuclei: gamma_rel, ppm_range, inferBf, isPpmInRange |
| `TestPrintMeta` | `nmr.util.printMeta` | Utility | Output format, 1D/2D fields, SNR display |
| `TestIsVerified2D` | `nmr.util.isVerified2D` | Utility | Which 2D experiments count as verified |

---

## Test Classes — nmr.pipeline

| Class | Functions Under Test | Category | Notes |
|---|---|---|---|
| `TestMakeRunDir` | `nmr.pipeline.makeRunDir` | Pipeline | Timestamp dir creation, Prefix/BaseDir options, idempotency |

---

## Test Classes — nmr.app

| Class | Functions Under Test | Category | Notes |
|---|---|---|---|
| `TestAppHelpers` | `formatMetadata`, `exportBaseName`, `downsampleForDisplay`, `plotFidRow` | App internals | No app window is created |
| `TestNmrAnalyzerApp` | `NmrAnalyzerApp`, `replayAnalysis` | App behaviour | Opens the app and drives its callbacks with the sample data |

---

## Test Classes — Cross-Cutting

| Class | Scope | Category | Notes |
|---|---|---|---|
| `TestNmrDataConvention` | Naming conventions, struct field rules | Convention | Forbidden-pattern grep; correlations fields/types/values; assignments; `info.sample_id` |
| `TestReproduction` | `nmr.pipeline.runReproduction` | Integration | **15 tests** — full pipeline reconstitution of 10 reference cases (Bruker / Varian / JEOL × 1H/13C/2D). ~10 min. Real data required. |
| `TestReleaseDrift` | Repository files | Consistency | Supported release and requirements agree across files |
| `TestSampleData` | `data/sample/` | Sample data | The bundled synthetic data loads and shows the designed peaks |
| `TestSmokeFailures` | tests/smoke/ | Test guard | A smoke test that catches a failure still ends in an error |
| `TestDocPairs` | English and Japanese documents | Documentation | Same headings, table lines, numbers and code |
| `TestDocLinks` | Public documents | Documentation | Links and anchors resolve; README link and language switch; reachable from the README |
| `TestDocConsistency` | Catalog, reference, test catalog | Documentation | Function names, counts, signatures, option names and test classes agree with the code |
| `TestDocExamples` | README and quick start | Documentation | The MATLAB code runs; the quick settings match `main_nmr.m` |
| `TestNetworkTags` | `tests/unit/` | Test guard | A test that uses the network carries the `Network` tag |

---

## Coverage Summary

| Package | Test Classes | Coverage Focus |
|---|:---:|---|
| `nmr.io` | 20 | All 5 parsers (1D/2D/DOSY) + loadAuto + 3 exporters + validateNmrData |
| `nmr.processing` | 18 | Full pipeline: FFT, phase (1D/2D), baseline, peaks, qNMR, DEPT, assignment |
| `nmr.visualization` | 3 | All 7 visualization functions |
| `nmr.ml` | 5 | Feature extraction + PCA/PLS-DA + attach |
| `nmr.relax` | 5 | T1/T2 fitting + DOSY + attach |
| `nmr.util` | 5 | Axes, vendor detection, nucleus table, printMeta, 2D verification list |
| `nmr.pipeline` | 1 | makeRunDir |
| `nmr.app` | 2 | App helpers and app behaviour |
| Cross-cutting | 10 | Conventions, release consistency, sample data, documents, test guards, integration (Reproduction) |
| **Total** | **69** | **1,679 tests (1,664 unit + 15 integration)** |

---

## Test Data Policy

Most unit tests build **synthetic data** and need no external NMR files. A few also read real data from
`data/external/` (in `TestDetectCorrelations`, `TestLoadBruker2D`, `TestLoadJeol2D`, `TestLoadJeolArrayed`
and `TestReproduction`); without the files those checks are skipped.
`data/external/` is not part of the repository. Smoke tests (`tests/smoke/`) require real data and are not
counted in the totals above.
