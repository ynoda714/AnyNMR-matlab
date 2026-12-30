[← README](README.md) | 🇯🇵 [日本語](docs/ja/CHANGELOG.ja.md)

# CHANGELOG

Release history for AnyNMR. Each version lists a summary of changes.  

## [v2.0.0] — 2026-12-30

Supports MATLAB R2026b only. No public function was renamed or removed, but results for JEOL data change: **reprocess JEOL data that was processed with v1.0.0**.

### Breaking changes
- **MATLAB R2026b only.** The app is now in the plain-text format (`.m` + `.xml`). Older releases are not tested.
- **Toolboxes**: Signal Processing Toolbox, Curve Fitting Toolbox, and Statistics and Machine Learning Toolbox. Python is not required.
- **Data that gave wrong results without a message is now refused**: non-uniformly sampled 2D data, processed 1D JEOL spectra (axis in ppm or Hz), and 2D input to `correctBaseline`, `integrate`, `pickPeaks`, and `estimateSNR`.

### Fixed: JEOL reading (results change)
- **Sweep width**: the ppm axis of filtered data was 1/1.25 of its correct width.
- **2D and arrayed data layout**: the data block was read in the wrong order, which gave noise spectra.
- **ppm centres**: both 2D axes, and 1D data without the centre in its text block, are now referenced from the parameter table.
- **Group delay**: now computed from the digital filter parameters instead of estimated from the FID. Intensity, phase, and S/N change. A file without these parameters is not shifted, and a warning is raised.
- **First point**: 2D and arrayed data whose delay was removed no longer have the first direct-dimension point halved. Baselines and automatic phase of arrayed data change.
- **2D data read as arrayed**: a plane with (complex, complex) axes, such as an HSQC converted from Bruker data, is read as 2D.
- Big-endian data blocks, a last-point index of 0, and truncated data blocks are handled.

### Fixed: processing and analysis
- **Automatic phase** of JEOL data whose group delay was removed (except ¹⁹F) now fits `ph0` and `ph1` to the peak phases. Giving `order`, `ph0_init`, `ph1_init`, `method`, `nStart`, or `penalty` keeps the previous method.
- **Inversion recovery**: the last (recovered) column is now positive and the first is negative.
- **Matched-filter line broadening**: the search treats the first point as the final FFT does, so the selected factor can change for JEOL data.
- The F1 axis is calibrated from the F1 projection.
- One-point integration regions, wide SNIP windows, and an unpaired last Echo-AntiEcho column no longer cause an internal error.
- DQF-COSY is no longer counted as a verified 2D experiment.
- `main_nmr.m` skips the 1D-only steps for 2D data.

### Fixed: reading and export
- **JCAMP-DX / nmrML round trip**: the ppm reference, group delay, and first-point setting are now kept.
- **JCAMP-DX decoding**: DUP counts were decoded wrongly, which changed values in some files.
- nmrML export writes real nucleus terms. Reading nmrML with a group delay raises a warning.
- A missing Bruker or Varian parameter is named in the error message.

### Fixed: app
- The polynomial baseline method runs.
- A new FFT resets the phase controls and, for 1D data, locks the export tab. A phase change keeps the baseline correction and peaks.
- A failed load clears the previous data, and a title or axis style no longer carries over to the next view.

### Added and changed
- Synthetic 1D and COSY sample data in `data/sample/`.
- The app's processing moved into `src/+nmr/`: `processFid`, `transformFid`, `defaultLineBroadening`, and `setPhase` in `nmr.processing`. The prototype `scripts/nmrAppProto.m` was removed.
- Documentation rebuilt: English in `docs/`, Japanese in `docs/ja/`, checked against the code. Internal development files are no longer published.
- **`.mlapp` copy of the app**: `mlapp/NmrAnalyzerApp.mlapp` is the same app saved in the `.mlapp` format. Add `src` to the path first, then open the file from the `mlapp` folder.

### Known limitations
- See the [compatibility matrix](docs/compatibility_matrix.md). `.jdf` files converted from Bruker data can have a wrong ppm centre and can appear mirrored.

### Test status
- 1,679 tests (1,664 unit + 15 integration)

---

## [v1.0.0] — 2026-04-17

### 🎉 Initial Public Release

Stabilizes the feature set built incrementally across v0.3–v0.15 as v1.0.0 and
publishes it to the GitHub public repository https://github.com/ynoda714/AnyNMR-matlab.

- v0.16 skipped — consolidated into v1.0.0 to align with the first public release
- Public API (`nmr.io.*` / `nmr.processing.*` / `nmr.visualization.*` / `nmrData` struct) declared as SemVer stable
  - Breaking changes: v2.0.0 or later
  - New features: v1.x.0
  - Bug fixes: v1.0.x

### Key changes since v0.15.0
- **Fix**: Added `x_points_u32 > 0` condition to `loadJeol` `isOldFormat` check (enables loading of indanone_hsqc_std-1.jdf)
- **Batch validation**: SDBS processed-spectrum JDF files are now skipped
- **Batch validation**: Added `force_rerun` option to `run_batch_validation.m`; documented usage in `docs/quickstart.md`
- **Public repo preparation**: Refreshed `README.md`, `CONTRIBUTING.md`, `.github/ISSUE_TEMPLATE/`, `sync_to_public.ps1`; updated `docs/en/` English translations

### Test status
- 1,485 PASS / 0 FAIL (1,470 unit + 15 integration; + 17 Incomplete)

---

## [v0.15.0] — 2026-04-16

### App Designer GUI Complete (NmrAnalyzerApp.mlapp)
- **All 5 tab callbacks implemented**: Load / FID / Spectrum-Phase / Baseline / Peaks-Export. Development workflow established: validate UX and 2D behavior in `nmrAppProto.m` first, then port to `.mlapp`.
- **2D support complete**: `doFFT2D` branching, contour plot rendering, display downsampling (up to 4096×256 pts). `app.nmrData` keeps full resolution.
- **4 bugs fixed**: 2D horizontal stripes (doFFT hardcoded), tab reverting to Baseline after Export, multi-second tab switch delay, ppm axis persisting on FID tab return.
- **2D gray-out / Tooltip**: `apply2DGrayOut` disables ph0/ph1 sliders, Auto Phase, Apply Baseline, Pick Peaks. Tooltip set on every `Enable='off'` control.
- **LbSlider live preview**: 1D only (2D skipped by `dim~=1` guard).
- **Convention compliance**: AutoPhase → slider reflect, no-data guards, zoom preservation, renderSpectrum dispatch, load resets, 2D FID first-scan display, Tooltip.
- **Unit tests**: 1,429 PASS / 0 FAIL (unchanged from v0.14.0; GUI callbacks verified manually).

---

## [v0.14.0] — 2026-04-07

### UX Validation, Compatibility Matrix, Documentation
- **12 usage scenarios validated**: numerical accuracy, real data execution, test quality, visualization review.
- **Bugs fixed**: FID sign flip (JEOL), x_offset unapplied, decimation_rate=0 grpdly misconfig, readAcqusArray look-ahead, ASDF decoder (4 bugs), ref_ppm_f1 3ch misreference, F1 axis label invisible, runPCA explained truncation, overlaySpectra water-spike normalization.
- **New function `applyPreset`**: 7 presets (standard_1H / water_suppressed_1H / standard_13C / high_res_1H / standard_19F / 2D_homonuclear / 2D_heteronuclear) — processing pipeline in one line.
- **Cross-cutting batch validation**: 365 entries executed, 0 ERROR.
- **English documentation**: 9 new files in `docs/en/` (algorithm_guide 1,571 lines, function_reference, quickstart, compatibility_matrix, function_catalog, test_catalog, etc.). 3 Japanese files in `docs/ja/`.
- **8 example scripts**: `scripts/examples/S04–S12.m`.
- **Tests**: Unit 1,299 (v0.13.0) → **1,407 PASS / 0 FAIL** (+108 excluding Reproduction).

---

## [v0.13.0] — 2026-04-04

### DOSY Analysis — Full Implementation
- **`loadBruker` DOSY support**: Auto-detects `difflist`/`vdlist` → `raw.grad` (T/m), `params.dosy_delta/dosy_Delta`. Pseudo-2D setup + block accumulation disabled.
- **`loadVarian` DOSY support**: Detects `gzlvl1` array in `procpar` → `raw.grad` (DAC → G/cm → T/m). δ/Δ from `gt1`/`del`.
- **`loadJeol` DOSY support**: Identifies DOSY experiment type from 64-byte param block. Three-level fallback: companion file → `GRAD_AMP` linear ramp → unset. No interference with non-DOSY data.
- **`plotDOSY` (new)**: 2D DOSY map visualization with Gaussian stripe projection (log₁₀D axis). `DRange`/`nLogD`/`SigmaLogD`/`Colormap` options.
- **9 real datasets validated**: 8 Bruker + 1 Varian. Smoke tests PASS on one of each.
- 1 new function, 3 parser extensions. Unit tests: 1,179 → **1,299 PASS / 0 FAIL** (+120).

---

## [v0.12.0] — 2026-04-03

### JEOL Arrayed Data (Legacy Delta Format)
- **Legacy Delta JDF auto-detection**: Detects `y_offset`/`y_freq`/`x_points` (arrayed FID metadata). Validated on `Bruker_Tir-1.jdf` (T1 Inversion Recovery, 8 FID × 12,029 pts).
- **`buildJeolArrayed` internal helper**: Returns nF1 × nF2 float64 blocks as `raw.fid = (nF2 × nF1)` complex matrix.
- **`validateNmrData` extended**: For `dim=1`, allows FID column count = 1 or nblocks (covers Varian averaged and JEOL arrayed).
- **`TestLoadJeolArrayed.m` (new)**: 12 tests — graceful skip if real data absent. Validates `raw.time` shape, `params.nblocks`/`raw.nblocks` consistency.

### JCAMP-DX NTUPLES Support
- **Smoke test added**: TESTNTUP.DX (ISAS official test data) added to IUPAC test suite → 8/8 PASS.
- **6 new unit tests** (TestLoadJcampDx 25→31): NTuple FID basic, complex, FACTOR scaling, NTuple SPECTRUM complex spec.data + I-page omission fallback, R/I page order detection.
- **Documentation updated**: Corrected "2D NTUPLES ❌" to "NTUPLES FID/SPECTRUM ✅" in function_reference.md.

### DOSY Scaffold (Advance Work)
- **Design finalized**: Stejskal-Tanner single-exponential fit design confirmed. Interfaces for `fitDOSY`/`computeDosyB`/`attachDosy`/`plotDOSY` and `nmrData.dosy.*` fields defined.
- **Core logic implemented**: `fitDOSY`, `computeDosyB`, `attachDosy`. All 49 unit tests PASS.
- **Synthetic data generator**: `generateSyntheticDosyData.m` (2-component Stejskal-Tanner spectral matrix).

---

## [v0.11.0] — 2026-04-03

### ¹⁵N Real Data Validation
- **3 Bruker + 1 Varian — all PASS**: BMRB time-domain HSQC (600/600/900 MHz + 800 MHz).
- **`loadVarian` F1 nucleus detection fix**: Added ¹⁵N frequency ratio detection via `dn2`/`dfrq2`.
- **New smoke test** `test_load_15n_smoke.m` (4 tests). Added `test15NF1Detection` / `test15NNotFalsePositive` to `TestLoadVarian2D`.

### Extensions: Multi-Exponential Relaxation + Bidirectional Export
- **`fitRelaxation` extended**: `T2_biexp` experiment type, AIC/BIC all-model output, biexponential initial estimate.
- **`exportJcampdx` (new)**: JCAMP-DX 5.01 AFFN export (FID/Spectrum).
- **`exportNmrMl` (new)**: nmrML 1.0 XML export (Complex128 base64).
- Tests: `TestFitRelaxation` +30 / `TestExportJcampdx` +12 / `TestExportNmrMl` +14.

---

## [v0.10.0] — 2026-04-02

### `correlations` → JSON Export
- **`exportJson` extended**: `nmrData.correlations` added to JSON output. Exported only if non-empty. `multiplicity` optional field also sanitized via `sanitiseForJson`.
- **`TestExportJson` extended** (+7, 26 → 33): correlations present/absent/empty/multiple entries/multiplicity set & unset/NaN sanitization.

### `assignments` Manual Input UX / `validateNmrData` Extension
- **`addAssignment` (new)**: `peak_id` + `atom_label` required; `Source`/`Notes` name-value args. Accumulates minimal entries into `nmrData.assignments`.
- **`validateNmrData` extended**: Section 8 — validates all entries in `assignments` for required fields and char types when present.
- **`TestAddAssignment` (new)**: 16 tests — required fields, defaults, struct array accumulation, error cases, validateNmrData integration.
- Unit tests: **1028 → 1049 PASS (+21)**

### Test Quality Improvements (Supplement)
- **6 missing tests added**: `testCorrelationsNoMultiplicityWhenNotSet` / `testCorrelationsNanIntensitySanitised` / `testErrorNonCharPeakId` / `testErrorNonCharAtomLabel` / `testAssignmentsWrongFieldTypeErrors` / `testAssignmentsSecondEntryCorruptErrors`
- Unit tests: **1049 → 1055 PASS (+6)**
- **New field**: `correlations(k).multiplicity` added as optional field (allowed: `'CH'`/`'CH2'`/`'CH3'`/`'quat'`/`''`)
- **`classifyDeptMultiplicity` (new)**: CH/CH₂/CH₃ classification from DEPT-45/90/135 by sin^n rule. MinHeight (default 0.02) and PpmTol (default 0.1 ppm) options.
- **`TestClassifyDeptMultiplicity` (new)**: 22 tests — precondition errors, classification accuracy, output fields, MinHeight option.
- **2D smoke test** (`test_detect_correlations_smoke.m`): `detectCorrelations` pipeline on Xu et al. Bruker 600 MHz (COSY/HSQC/HMBC). 3/3 PASS.
- **Test quality fix**: Strengthened `testMultiplicityIsValidValue`. Added multiplicity tests to `TestNmrDataConvention`. Added `proc.history` append check to smoke tests.
- Unit tests: **1004 → 1028 PASS (+24)**

### Assignment Algorithms — Design + detectCorrelations
- **`correlations`**: required fields confirmed: `ppm_f2`/`ppm_f1`/`intensity`/`type`/`semantic_tag`/`confidence`.
- **`assignments` (new)**: minimal struct array definition (4 required fields: `peak_id`, `atom_label`, `source`, `notes`).
- **`detectCorrelations` (new)**: Pure-MATLAB local maxima (no Image Processing Toolbox). MinHeight/HalfWin/Type/UseAbs options. Auto semantic_tag mapping (COSY→`H-H_bond`, HSQC→`H-C_1bond`, etc.).
- **`TestNmrDataConvention` (new)**: 37 tests — banned-pattern grep, correlations fields, types and ranges, assignments and the `info.sample_id` rule.
- **`TestDetectCorrelations` (new)**: 36 tests.
- Unit tests: **930 → 1004 PASS (+74)**.

---

## [v0.9.0] — 2026-04-02

- **¹⁹F real data smoke test**: `test_load_19f_smoke.m` — Varian (5 sets) + JEOL (1 set) — all PASS.
- **³¹P real data smoke test**: `test_load_31p_smoke.m` — Bruker (1 set) PASS.
- **`loadJeol` nucleus normalization fix**: Added `normalizeJeolNucleus()` to convert JEOL long-form nucleus names (Fluorine/Proton/Carbon etc.) to standard notation (19F/1H/13C etc.).

---

## [v0.8.0] — 2026-04-01

- **Open Format Hub complete**: JCAMP-DX vendor-dialect support + NMRShiftDB2 DB validation.
- **Bruker NTuple SPECTRUM support**: `assembleNtupleSpecMode` — assembles complex spectrum from R+I NTuple pages.
- **NMR PEAK TABLE support**: `assemblePeakTableMode` — NMRShiftDB2 `.jcamp` (peak table format) → synthetic Lorentzian spectrum + `nmrData.peaks`.
- Unit tests: 923 → 930 PASS (+7).

---

## [v0.7.0] — 2026-03-30

- **Open Format Hub core**: JCAMP-DX (AFFN + ASDF SQZ/DIF/DUP) / nmrML (Complex128/64 + CV mapping) / JSON Export.
- **2D F1 auto phase correction**: `autoPhaseF1` / `correctPhaseF1`. All FnMODE supported.
- Unit tests: 897 → 923 PASS.

---

## [v0.6.0] — 2026-03-29

- **First-User Experience**: uifigure migration, diagnostic guidance, `interactivePhase` complete migration.
- **Visualization & UX**: 3-tier UX (`quick_look.m` / `main_nmr.m` / API), peak annotation filtering, FID display, `printMeta` (new).
- **Public Release**: Published on GitHub (AnyNMR). MIT License, CONTRIBUTING.md, sync_to_public.ps1.
- All `src/**/*.m` non-ASCII-free achieved. Unit tests: 838 PASS.

---

## [v0.5.0] — 2026-03-27

- **Scientific Accuracy**: ppm accuracy validation, quality metrics, ALS/SNIP baseline, Voigt peak fitting.
- **Advanced Analytics**: PCA / PLS-DA / T1·T2 relaxation fitting. ML pipeline.
- **Test quality review**. Unit tests: 805 PASS.

---

## [v0.4.0] — 2026-03-25

- **2D NMR**: Bruker/Varian/JEOL 2D parsers, `doFFT2D`, `plotContour2D`.
- **qNMR**: Integration (Simpson), quantification (internal standard), uncertainty (GUM).
- **Reproduction validation**: 10/10 literature reproductions PASS.
- **Parser fixes**. Unit tests: 379 PASS.

---

## [v0.3.0] — 2026-03-20

- **3-vendor parsers complete**: Varian / Bruker (incl. GRPDLY correction) / JEOL.
- **Processing engine**: FFT / windowing / zero-fill / phase correction / baseline / peak detection.
- **Visualization**: `plotSpectrum1D` / `plotFid` / PNG export.
- Unit tests: 153 PASS.
