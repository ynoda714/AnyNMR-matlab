# CHANGELOG

Release history for AnyNMR. Each version lists a summary of changes.  
Detailed release notes → `docs/release_v*.md`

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
- **BUG-B fix**: Added `x_points_u32 > 0` condition to `loadJeol` `isOldFormat` check (enables loading of indanone_hsqc_std-1.jdf)
- **BUG-C**: Registered SDBS processed-spectrum JDFs (MRRC-J-001/002) as `status='skip'` in `dataset_registry.csv`
- **BUG-D**: Added `force_rerun` option to `run_batch_validation.m`; documented usage in `docs/quickstart.md`
- **Public repo preparation**: Refreshed `README.md`, `CONTRIBUTING.md`, `.github/ISSUE_TEMPLATE/`, `sync_to_public.ps1`; updated `docs/en/` English translations

### Test status
- 1,485 PASS / 0 FAIL (1,470 unit + 15 integration; + 17 Incomplete)

---

## [v0.15.0] — 2026-04-16

### App Designer GUI Complete (NmrAnalyzerApp.mlapp)
- **All 5 tab callbacks implemented**: Load / FID / Spectrum-Phase / Baseline / Peaks-Export. Development workflow established: validate UX and 2D behavior in `nmrAppProto.m` first, then port to `.mlapp`.
- **2D support complete (M6-8/8b)**: `doFFT2D` branching, contour plot rendering, display downsampling (up to 4096×256 pts). `app.nmrData` keeps full resolution.
- **4 bugs fixed**: 2D horizontal stripes (doFFT hardcoded), tab reverting to Baseline after Export, multi-second tab switch delay, ppm axis persisting on FID tab return.
- **2D gray-out / Tooltip (M6-9)**: `apply2DGrayOut` disables ph0/ph1 sliders, Auto Phase, Apply Baseline, Pick Peaks. Tooltip set on every `Enable='off'` control.
- **LbSlider live preview**: 1D only (2D skipped by `dim~=1` guard).
- **Convention compliance**: A-3 (AutoPhase → slider reflect), A-4 (no-data guards), A-5 (zoom preservation), A-6 (renderSpectrum dispatch), B-1 (load resets), C-1 (2D FID first-scan display), E-1 (Tooltip).
- **Unit tests**: 1,429 PASS / 0 FAIL (unchanged from v0.14.0; GUI callbacks verified manually).
- Details → [`docs/release_v0.15.0.md`](docs/release_v0.15.0.md)

---

## [v0.14.0] — 2026-04-07

### UX Validation, Compatibility Matrix, Documentation
- **Scenarios S-01–S-12 all phases complete**: numerical accuracy (Phase 1), real data execution (Phase 2), test quality (Phase 3), visualization review (Phase 4).
- **9 bugs fixed**: JEOL-FID-01 (FID sign flip), CAL-01x (x_offset unapplied), S03-T3b (decimation_rate=0 grpdly misconfig), S09-BUG-01 (readAcqusArray look-ahead), BUG-JDX-01–04 (ASDF decoder × 4), ISSUE-S08-01 (ref_ppm_f1 3ch misreference), Bug-P4-01 (F1 axis label invisible), runPCA explained truncation, overlaySpectra water-spike normalization.
- **New function `applyPreset`**: 7 presets (standard_1H / water_suppressed_1H / standard_13C / high_res_1H / standard_19F / 2D_homonuclear / 2D_heteronuclear) — processing pipeline in one line.
- **Phase 5 cross-cutting batch validation**: 365 entries executed, 0 ERROR.
- **English documentation**: 9 new files in `docs/en/` (algorithm_guide 1,571 lines, function_reference, quickstart, compatibility_matrix, function_catalog, test_catalog, etc.). 3 Japanese files in `docs/ja/`.
- **8 example scripts**: `scripts/examples/S04–S12.m`.
- **Tests**: Unit 1,299 (v0.13.0) → **1,407 PASS / 0 FAIL** (+108 excluding Reproduction).
- Details → [`docs/release_v0.14.0.md`](docs/release_v0.14.0.md)

---

## [v0.13.0] — 2026-04-04

### DOSY Analysis — Full Implementation (ADR-030)
- **`loadBruker` DOSY support**: Auto-detects `difflist`/`vdlist` → `raw.grad` (T/m), `params.dosy_delta/dosy_Delta`. Pseudo-2D setup + block accumulation disabled.
- **`loadVarian` DOSY support**: Detects `gzlvl1` array in `procpar` → `raw.grad` (DAC → G/cm → T/m). δ/Δ from `gt1`/`del`.
- **`loadJeol` DOSY support**: Identifies DOSY experiment type from 64-byte param block. Three-level fallback: companion file → `GRAD_AMP` linear ramp → unset. No interference with non-DOSY data.
- **`plotDOSY` (new)**: 2D DOSY map visualization with Gaussian stripe projection (log₁₀D axis). `DRange`/`nLogD`/`SigmaLogD`/`Colormap` options.
- **9 real datasets validated**: DOSY_B001–B008 (Bruker) + DOSY_V001 (Varian). Smoke tests PASS on B001+V001.
- 1 new function, 3 parser extensions. Unit tests: 1,179 → **1,299 PASS / 0 FAIL** (+120). ADR-030 complete.

---

## [v0.12.0] — 2026-04-03

### J-03: JEOL Arrayed Data (Legacy Delta Format)
- **Legacy Delta JDF auto-detection**: Detects `y_offset`/`y_freq`/`x_points` (arrayed FID metadata). Validated on `Bruker_Tir-1.jdf` (T1 Inversion Recovery, 8 FID × 12,029 pts).
- **`buildJeolArrayed` internal helper**: Returns nF1 × nF2 float64 blocks as `raw.fid = (nF2 × nF1)` complex matrix.
- **`validateNmrData` extended**: For `dim=1`, allows FID column count = 1 or nblocks (covers Varian averaged and JEOL arrayed).
- **`TestLoadJeolArrayed.m` (new)**: 12 tests — graceful skip if real data absent. Validates `raw.time` shape, `params.nblocks`/`raw.nblocks` consistency.

### JDX-7: JCAMP-DX NTUPLES Support
- **Smoke test JDX-I8 added**: TESTNTUP.DX (ISAS official test data) added to IUPAC test suite → 8/8 PASS.
- **6 new unit tests** (TestLoadJcampDx 25→31): NTuple FID basic, complex, FACTOR scaling, NTuple SPECTRUM complex spec.data + I-page omission fallback, R/I page order detection.
- **Documentation updated**: Corrected "2D NTUPLES ❌" to "NTUPLES FID/SPECTRUM ✅" in function_reference.md.

### DOSY Scaffold (ADR-030 Advance Work)
- **ADR-030 finalized**: Stejskal-Tanner single-exponential fit design confirmed. Interfaces for `fitDOSY`/`computeDosyB`/`attachDosy`/`plotDOSY` and `nmrData.dosy.*` fields defined.
- **Core logic implemented**: `fitDOSY`, `computeDosyB`, `attachDosy`. All 49 unit tests PASS.
- **Synthetic data generator**: `generateSyntheticDosyData.m` (2-component Stejskal-Tanner spectral matrix).

---

## [v0.11.0] — 2026-04-03

### NUC-3: ¹⁵N Real Data Validation
- **3 Bruker + 1 Varian — all PASS**: BMRB time-domain HSQC (600/600/900 MHz + 800 MHz).
- **`loadVarian` F1 nucleus detection fix**: Added ¹⁵N frequency ratio detection via `dn2`/`dfrq2`.
- **New smoke test** `test_load_15n_smoke.m` (4 tests). Added `test15NF1Detection` / `test15NNotFalsePositive` to `TestLoadVarian2D`.

### L3 Extensions: Multi-Exponential Relaxation + Bidirectional Export (ADR-028/029)
- **`fitRelaxation` extended** (ADR-028): `T2_biexp` experiment type, AIC/BIC all-model output, biexponential initial estimate.
- **`exportJcampdx` (new)** (ADR-029): JCAMP-DX 5.01 AFFN export (FID/Spectrum).
- **`exportNmrMl` (new)** (ADR-029): nmrML 1.0 XML export (Complex128 base64).
- Tests: `TestFitRelaxation` +30 / `TestExportJcampdx` +12 / `TestExportNmrMl` +14.

---

## [v0.10.0] — 2026-04-02

### ATTR-4: `correlations` → JSON Export
- **`exportJson` extended**: `nmrData.correlations` added to JSON output. Exported only if non-empty (ADR-023). `multiplicity` optional field also sanitized via `sanitiseForJson`.
- **`TestExportJson` extended** (+7, 26 → 33): correlations present/absent/empty/multiple entries/multiplicity set & unset/NaN sanitization.

### ATTR-5: `assignments` Manual Input UX / `validateNmrData` Extension
- **`addAssignment` (new)**: `peak_id` + `atom_label` required; `Source`/`Notes` name-value args. Accumulates ADR-027 minimal entries into `nmrData.assignments`.
- **`validateNmrData` extended**: Section 8 — validates all entries in `assignments` for required fields and char types when present.
- **`TestAddAssignment` (new)**: 16 tests — required fields, defaults, struct array accumulation, error cases, validateNmrData integration.

### Test Quality Improvements (ATTR-4/5 Supplement)
- **6 missing tests added**: `testCorrelationsNoMultiplicityWhenNotSet` / `testCorrelationsNanIntensitySanitised` / `testErrorNonCharPeakId` / `testErrorNonCharAtomLabel` / `testAssignmentsWrongFieldTypeErrors` / `testAssignmentsSecondEntryCorruptErrors`
- **ADR-023 rev.2**: `correlations(k).multiplicity` added as optional field (allowed: `'CH'`/`'CH2'`/`'CH3'`/`'quat'`/`''`)
- **`classifyDeptMultiplicity` (new)**: CH/CH₂/CH₃ classification from DEPT-45/90/135 by sin^n rule. MinHeight (default 0.02) and PpmTol (default 0.1 ppm) options.
- **`TestClassifyDeptMultiplicity` (new)**: 22 tests — precondition errors, classification accuracy, output fields, MinHeight option.
- **2D smoke test** (`test_detect_correlations_smoke.m`): `detectCorrelations` pipeline on Xu et al. Bruker 600 MHz (COSY/HSQC/HMBC). 3/3 PASS.
- **Test quality fix**: Strengthened `testMultiplicityIsValidValue`. Added ADR-023 rev.2 multiplicity tests to `TestNmrDataConvention`. Added `proc.history` append check to smoke tests.

### L2 Assignment Algorithms — Design + detectCorrelations
- **ADR-023 rev.1**: `correlations` required fields confirmed: `ppm_f2`/`ppm_f1`/`intensity`/`type`/`semantic_tag`/`confidence`.
- **ADR-027 (new)**: `assignments` minimal struct array definition (4 required fields: `peak_id`, `atom_label`, `source`, `notes`).
- **`detectCorrelations` (new)**: Pure-MATLAB local maxima (no Image Processing Toolbox). MinHeight/HalfWin/Type/UseAbs options. Auto semantic_tag mapping (COSY→`H-H_bond`, HSQC→`H-C_1bond`, etc.).
- **`classifyDeptMultiplicity` (new)**: CH/CH₂/CH₃ classification from DEPT-45/90/135 by sin^n rule.
- **`TestNmrDataConvention` (new)**: 37 tests — ADR convention grep checks.
- **`TestDetectCorrelations` (new)**: 36 tests.
- Unit tests: 930 → **1,055 PASS (+125)**. ADR: 26 → 27.

---

## [v0.9.0] — 2026-04-02

- **¹⁹F real data smoke test**: `test_load_19f_smoke.m` — Varian ZN_V002–006 (5 sets) + JEOL CCS_0038 (1 set) — all PASS.
- **³¹P real data smoke test**: `test_load_31p_smoke.m` — Bruker MRRC-B-TS32 PASS.
- **`loadJeol` nucleus normalization fix**: Added `normalizeJeolNucleus()` to convert JEOL long-form nucleus names (Fluorine/Proton/Carbon etc.) to standard notation (19F/1H/13C etc.).

---

## [v0.8.0] — 2026-04-01

- **Open Format Hub complete (M3.12 Phase A–D)**: JCAMP-DX vendor-dialect support + NMRShiftDB2 DB validation.
- **Bruker NTuple SPECTRUM support**: `assembleNtupleSpecMode` — assembles complex spectrum from R+I NTuple pages.
- **NMR PEAK TABLE support**: `assemblePeakTableMode` — NMRShiftDB2 `.jcamp` (peak table format) → synthetic Lorentzian spectrum + `nmrData.peaks`.
- Unit tests: 923 → 930 PASS (+7). ADR 26.

---

## [v0.7.0] — 2026-03-30

- **Open Format Hub core**: JCAMP-DX (AFFN + ASDF SQZ/DIF/DUP) / nmrML (Complex128/64 + CV mapping) / JSON Export.
- **2D F1 auto phase correction**: `autoPhaseF1` / `correctPhaseF1` (ADR-024). All FnMODE supported.
- ADR-024/025/026 finalized. Unit tests: 897 → 923 PASS.

---

## [v0.6.0] — 2026-03-29

- **First-User Experience (M3.9)**: uifigure migration, diagnostic guidance, `interactivePhase` complete migration.
- **Visualization & UX (M3.10)**: 3-tier UX (`quick_look.m` / `main_nmr.m` / API), peak annotation filtering, FID display, `printMeta` (new).
- **Public Release (M3.11)**: Published on GitHub (AnyNMR). MIT License, CONTRIBUTING.md, sync_to_public.ps1.
- All `src/**/*.m` non-ASCII-free achieved. Unit tests: 838 PASS.

---

## [v0.5.0] — 2026-03-27

- **Scientific Accuracy (M4.7 A–E-3b)**: ppm accuracy validation, quality metrics, ALS/SNIP baseline, Voigt peak fitting.
- **Advanced Analytics (M5)**: PCA / PLS-DA / T1·T2 relaxation fitting. ML pipeline.
- **Test quality review (M5.5)**. Unit tests: 805 PASS. ADR 22.

---

## [v0.4.0] — 2026-03-25

- **2D NMR (M4 Phase 1-2)**: Bruker/Varian/JEOL 2D parsers, `doFFT2D`, `plotContour2D`.
- **qNMR (M4 Phase 3)**: Integration (Simpson), quantification (internal standard), uncertainty (GUM).
- **Reproduction validation (M4.5)**: 10/10 literature reproductions PASS.
- **Parser fixes (M4.6)**. Unit tests: 379 PASS.

---

## [v0.3.0] — 2026-03-20

- **3-vendor parsers complete (M1)**: Varian / Bruker (incl. GRPDLY correction) / JEOL.
- **Processing engine (M2)**: FFT / windowing / zero-fill / phase correction / baseline / peak detection.
- **Visualization (M3)**: `plotSpectrum1D` / `plotFid` / PNG export.
- Unit tests: 153 PASS.
