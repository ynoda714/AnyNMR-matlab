[← README](../README.md) | 🇯🇵 [日本語](ja/algorithm_guide.ja.md)

# Algorithm Guide — AnyNMR

> Algorithm rationale, mathematical definitions, and test validation strategies for the functions.
> Function signatures and option lists → [function_reference.md](function_reference.md)

**Purpose of this document**: Describes *why* the source code behaves the way it does.
The scientific rationale for what synthetic data, thresholds, and assertions each test function uses is also consolidated here.
For *how to use* the functions, see `function_reference.md`.

---

## Table of Contents

1. [Processing Pipeline Overview](#1-processing-pipeline-overview)
2. [nmr.io — Data Loading & Export](#2-nmrio--data-loading--export)
3. [nmr.processing — Spectral Processing](#3-nmrprocessing--spectral-processing)
4. [nmr.visualization — Visualization](#4-nmrvisualization--visualization)
5. [nmr.ml — Multivariate Analysis](#5-nmrml--multivariate-analysis)
6. [nmr.relax — Relaxation Analysis](#6-nmrrelax--relaxation-analysis)
7. [nmr.util — Utilities](#7-nmrutil--utilities)
8. [nmr.pipeline — Orchestration](#8-nmrpipeline--orchestration)
9. [Appendix: Tolerance Table & Synthetic Data Templates](#9-appendix)

---
## 1. Processing Pipeline Overview

```
            ┌────────────────────────────────────────────────┐
            │           nmr.io (input normalization)          │
  vendor    │  loadBruker / loadVarian / loadJeol             │
  data ────→│  loadJcampDx / loadNmrMl                        │───→ nmrData
            │  validateNmrData (required-field validation)    │
            └────────────────────────────────────────────────┘
                                    │
                     ┌──────────────┼──────────────┐
                     ▼              ▼              ▼
              applyWindow       zeroFill     calibrateReference
              (window fn)     (zero-fill)    (ppm calibration)
                     │              │              │
                     └──────┬───────┘              │
                            ▼                      │
                     doFFT / doFFT2D               │
                     (Fourier transform)            │
                            │                      │
                     ┌──────┴──────┐               │
                     ▼             ▼               │
               autoPhase     correctPhase          │
              (auto phase)  (manual phase)         │
                     │             │               │
                     └──────┬──────┘               │
                            ▼                      │
                    correctBaseline  ◄─────────────┘
                    (baseline correction)
                            │
              ┌─────────────┼─────────────┐
              ▼             ▼             ▼
         pickPeaks    estimateSNR    integrate
        (peak pick)  (SNR estimate)  (integration)
              │                          │
              ▼                          ▼
          fitPeaks                   quantify
        (peak fitting)            (qNMR quantitation)
              │                          │
              ▼                          ▼
       estimateT2starFid          validateQuant
         (T2* estimate)         (quant. validation)
```

**Design Principles**:
- Every function accepts `nmrData` and returns `nmrData` (pipeline-composable)
- `raw.fid` is immutable throughout all processing stages (non-destructive)
- `spec.data` always retains complex numbers. `real()` is applied only at rendering/export time
- Every operation is appended to `proc.history` (fields: `operation`, `params`, `timestamp`)

---

## 2. nmr.io — Data Loading & Export

### 2.1 loadBruker

**Purpose**: Build `nmrData` from a Bruker TopSpin experiment folder (`acqus` + `fid`/`ser`).

**Algorithm**:
1. Parse `acqus` text file line-by-line, extracting parameters in `##$KEY= value` format
2. Read `fid` (1D) or `ser` (2D) binary; determine byte order from `BYTORDA`
3. **Digital filter correction (GRPDLY)**: Bruker DSP inserts a group delay at the beginning of the FID. Shift left by `round(GRPDLY)` points and zero the wrapped tail:
   ```
   fid_corrected = circshift(fid_raw, -round(GRPDLY))
   fid_corrected(end-round(GRPDLY)+1:end) = 0
   ```
   If the rounded shift is at least the FID length, correction is skipped. Missing, NaN, or nonpositive `GRPDLY` defaults to zero.
4. For 2D: read F1 parameters from `acqu2s`; record the modulation mode via `FnMODE`
5. **DOSY gradient array loading**: During 2D loading, `difflist` is read if present, one numeric per line. An empty list leaves `raw.grad` unset:
   - Units: `difflist` is in G/cm → converted to T/m (`× 0.01`) and stored in `raw.grad`
   - Pulse-width parameter from `acqus` → `params.dosy_delta` (small δ)
   - Delay parameter from `acqus` → `params.dosy_Delta` (big Δ)
   - `raw.dim = 2` (pseudo-2D); `raw.fid` is an `[nF2 × nGrad]` complex matrix

**Parser contract**: The output `raw.fid` is a "clean FID ready for direct FFT input". GRPDLY correction is fully self-contained within the parser.

**Test validation (TestLoadBruker, TestLoadBrukerDOSY, TestReproduction)**:
- Structure tests: required fields present, type checks
- Value tests: `params.bf`, `params.sw_hz` and `params.npts` match the values written into synthetic data
- GRPDLY correction test: after the left shift, the FID matches the unshifted reference (AbsTol = $10^{-10}$)
- Reproduction tests: Real datasets pass the full pipeline (peak ppm position validation)
- **DOSY tests (TestLoadBrukerDOSY)**:
  - `raw.grad` set, type (double), nGrad match, monotonic order preserved
  - `params.dosy_delta`/`params.dosy_Delta` set; physical constraint `dosy_Delta > dosy_delta`
  - `params.bf > 0`; `info.experiment` value (e.g. `'ledbpgp2s'`)
  - Input values match synthetic data (`generateSyntheticBrukerDOSY`)

### 2.2 loadVarian

**Purpose**: Build `nmrData` from a Varian/Agilent `.fid` folder (`procpar` + `fid`).

**Algorithm**:
1. Parse `procpar` text file using Varian's 3-line format (parameter name / value type / value)
2. Read `fid` binary: file header (32B) → block header (28B) → data; determine data type from header status flags (float32/int16/int32; float64 when the floating-point flag is set and `ebytes == 8`)
3. For 2D: number of blocks = `nblocks` (= F1 points), each block placed as a column
4. **2D F1 nucleus detection**: To correctly handle ¹⁵N heteronuclear experiments, F1 nucleus and base frequency are determined in two steps:
   - First check whether `dn2`/`dfrq2` exists and whether `dfrq2/sfrq` falls within the ¹⁵N gyromagnetic ratio range (0.096–0.107). The ¹⁵N gyromagnetic ratio is approximately 10.13% of ¹H ($\gamma_{15N}/\gamma_{1H} \approx -2.712/26.752 \approx 0.1013$). The ±5% tolerance gives the range 0.096–0.107.
   - If `is15N_f1 = true`: `nucleus_f1 = normalizeNucleus(dn2)`, `bf_f1 = dfrq2` (for ¹H-¹⁵N HSQC)
   - If `is15N_f1 = false`: use `dn`/`dfrq` as in existing logic (homonuclear or ¹³C heteronuclear experiments)
   - Rationale: in ¹H-¹⁵N HSQC the broadband decoupler channel references ¹³C, so the primary decoupler field alone does not unambiguously identify the F1 nucleus; the secondary decoupler field is checked first
5. Set `d1` and `pw` in `params` when present; when `pw` and positive `pw90` are present, set `params.flip_angle = pw / pw90 * 90`
6. **DOSY gradient array loading**: If `procpar.array` contains `"gzlvl1"` (`isVarianDOSY` helper), the dataset is recognized as DOSY; normal 2D classification and block-summing are suppressed.
   - Gradient DAC values from `procpar` × hardware calibration factor → `raw.grad` (T/m)
   - `procpar.gt1` (s) → `params.dosy_delta` (small δ)
   - `procpar.del` (s) → `params.dosy_Delta` (big Δ)
   - `raw.dim = 2` (pseudo-2D); `raw.nblocks` comes from the file header. If its count differs from the number of `gzlvl1` values, warn and use those values
   - `validateNmrData`: when `raw.grad` exists, F1 parameter requirements are skipped (`isDosyPseudo2D` exception)

**Test validation (TestLoadVarian, TestLoadVarian2D, TestLoadVarianDOSY, TestReproduction)**:
- Structure tests: all required fields present, type validation
- Value tests: bf, sw_hz and nucleus match the values written into synthetic data
- ¹⁵N detection test (`TestLoadVarian2D.test15NF1Detection`): synthetic Varian 2D with `dn2=N15`, `dfrq2=81.05` (`dfrq2/sfrq=0.1013`) → `nucleus_f1='15N'`, `bf_f1=81.05`
- False-positive test (`TestLoadVarian2D.test15NNotFalsePositive`): `dn=C13`, `dfrq=150.9` (`dfrq/sfrq=0.25`, ¹³C range) → `is15N_f1=false`, `nucleus_f1='13C'`
- Smoke tests: Varian 1H/13C/19F real data + BMRB ¹⁵N-HSQC (TD005, 800 MHz) pipeline pass and peak detection
- **DOSY tests (TestLoadVarianDOSY)**:
  - `raw.grad` set (T/m), type (double), nGrad match, monotonic order preserved
  - `params.dosy_delta`/`params.dosy_Delta` set; physical constraint `dosy_Delta > dosy_delta`
  - `params.bf == sfrq`, `params.nucleus == '1H'`, `params.sw_hz > 0` (non-destructiveness with DOSY attach)
  - `info.source_path` present; `raw.nblocks == nGrad` consistency
  - Parameterized tests with nGrad 8/16/32 via synthetic data (`generateSyntheticVarianDOSY`)
- **³¹P nucleus tests (TestLoadVarian)**:
  - `testP31NucleusNormalized`: procpar `tn=P31` is normalized to `params.nucleus='31P'` (regex token swap `^([A-Za-z]+)(\d+)$`)
  - `testP31BfMatchesSfrq`: bf = sfrq (AbsTol=1e-6 MHz, as in the ¹H `testObservationFrequency`)
  - `testP31SwHz`: sw_hz = procpar sw (AbsTol=1e-6 Hz)
  - `testP31Npts`: npts = npComplex (integer match)
  - `testP31Int32FidIsComplex`: returns complex double even with nucleus='P31' and dtype='int32'
  - `testP31Int32FidNoNan`: no NaN/Inf in an int32 ³¹P FID (MTBLS123 regression)
  - `testP31PpmAxisRange`: ppm axis width after FFT = sw_hz/bf (RelTol=1e-4); expected range ≈62 ppm (15 kHz at 242.87 MHz)

### 2.3 loadJeol

**Purpose**: Build `nmrData` from a JEOL Delta `.jdf` binary file.

**Algorithm**:
1. Verify the file signature (`JEOL.NMR`)
2. Determine byte order from the file header (byte 8: 1 = little-endian, 0 = big-endian). The fixed header is big-endian; the parameter table and the data block follow this byte
3. Read the parameter table (position given in the fixed header) by name: carrier frequency `X_FREQ`, nucleus `X_DOMAIN` and spectral width `X_SWEEP`. `X_SWEEP` is the sampled width; `X_SWEEP_CLIPPED` is the narrower display width (1/1.25 with the digital filter) and is not the sampling rate. Files without the table fall back to the named-block scan
4. Normalize nucleus string: JEOL-specific notation (`proton`, `carbon`, etc.) → standard notation (`1H`, `13C`)
5. **Digital filter group delay** (1D, 2D and arrayed data): computed from the parameter table as $D = \sum_i (o_i - 1) / \prod_{j \ge i} f_j / 2$ points, where `orders` = n o₁ … oₙ and `factors` = f₁ … fₙ. The FID is shifted left by `round(D)` points, the tail is set to zero, and `params.grpdly` keeps D with its fraction.
   - `digital_filter` other than `TRUE`: D = 0
   - Parameter table or items missing or unreadable: D = 0 and the warning `nmr:io:loadJeol:filterUnknown`
   - The fraction left by rounding is a linear phase of 360°·|D − round(D)| over the spectral width (about 122° for D = 19.66); first-order phase correction (`ph1`) removes it
   - `proc.first_point_corr_skip` is true only when the FID was shifted (1D, 2D and arrayed data). The first point left after the shift is then not halved along the direct dimension (section 3.3)
   - The pulse program text and the shape of the FID are not used
6. ppm axis: `X_OFFSET` (ppm) in the parameter table is the spectrum centre and sets `ref_ppm`; the `x_offset` line of the pulse program text is the fallback. Without either, the axis is relative to the carrier and solvent residual peak calibration may be required
7. **Legacy Delta format auto-detection**: Detect older Delta format when `bf_hz < 1e7`, `bf2_hz > 1`, `npts == 0`, `sw2_hz > 0`, and `x_points_u32 > 0` all hold simultaneously. Carrier frequency field (MHz) → bf; sweep width field (kHz) → sw_hz (unit conversion). nF1 is derived from the x-points field in the file header. A 2D file whose header axes are (complex, complex) is excluded and read as a plane: the named-block scan can pair a name with the value of the next item and meet these conditions for a converted HSQC
8. **Arrayed FID reading**: For legacy format, `buildJeolArrayed` reads nF1 × nF2 float64 blocks and returns `raw.fid = (nF2 × nF1)` complex matrix. `raw.dim = 1`, `raw.nblocks = nF1`
9. **DOSY detection and gradient assignment**: For arrayed experiments, `attachJeolDosyParams` local function is called.
   - Scans named parameter blocks for experiment type tags (`t1ir`, `dosy`, `pfg`, etc.)
   - Detects DOSY-related parameter blocks (diffusion delay, big delta, gradient amplitude, etc.)
   - **Companion file priority**: searches the JDF directory for standard gradient table files (`*.gdt`, `*.gtb`, `*.txt` variants) and reads each line as a numeric value. G/cm → T/m conversion (×0.01)
   - Fallback: if no companion file is found, generates a linear ramp from the gradient amplitude value in the file header
   - If neither companion file nor header info is found, `raw.grad` is not set (non-DOSY arrayed experiments such as T1/T2 are unaffected)
   - Sets `params.dosy_delta`/`params.dosy_Delta` when the corresponding diffusion-delay blocks exist

**Legacy Delta format detection conditions** (all must hold):

| Condition | Reason |
|---|---|
| `bf_hz < 1e7` (< 10 MHz) | carrier frequency header field stores value in MHz (e.g. 500.1324) |
| `bf2_hz > 1` | carrier frequency field holds a valid value |
| `npts == 0` | modern-format data-points field absent |
| `sw2_hz > 0` | sweep width field stores value in kHz |
| `x_points_u32 > 0` | array increment field is present and positive |

**Test validation (TestLoadJeol, TestLoadJeolArrayed, TestReproduction)**:
- Structure tests: required fields, vendor information (`info.vendor == 'JEOL'`)
- Value tests: bf, sw_hz and npts verified against synthetic JDF files
- Nucleus normalization tests: `proton` → `1H`, `CARBON` → `13C`, `FLUORINE` → `19F`, etc.
- ppm axis calibration accuracy
- **Group delay tests** (`TestLoadJeolAxis`): `2 54 73` and `8 2` give 19.66 and a shift of 20 points; inactive filter gives 0; missing or unreadable parameters give 0 with a warning; pulse program text and a late FID maximum do not change the value. The rule was compared with 2179 local FIDs and their spectra processed by JEOL Delta: after allowing for the instrument's own first-order phase, which the spectrum files record, the delay agreed within 0.02 points (median) for ¹H, ¹³C, ¹⁹F and ³¹P
- **Arrayed tests** (`TestLoadJeolArrayed`): real data (`Bruker_Tir-1.jdf`, T1 IR legacy Delta) — dim/fid shape/nblocks/bf/sw/nucleus/vendor/isFT/npts/raw.time shape/params.nblocks match. DOSY tests: `raw.grad` not set for T1 IR; `raw.grad` set when companion file present; G/cm → T/m conversion (×0.01); warning-only (no error) on gradient count mismatch. All cases use `assumeTrue` skip when real data is absent

#### 2D JEOL JDF loading (`buildJeol2D`)

JEOL Delta 2D JDF files are detected via `is2D=true` (distinct from legacy Delta arrayed dim=1) and processed by `buildJeol2D`.

**2D JDF layout** (also used for arrayed data):
- The fixed header gives the number of dimensions, the data format, the axis types, the stored points per dimension and the last valid point (`data_offset_stop`, 0-based, so 0 means one valid point).
- The data block holds one nF2 × nF1 matrix per section, each stored as square submatrices (tiles): edge 32 for `Two_D`, 4 for `Small_Two_D`. Inside a tile and between tiles, F2 runs fastest.
- Sections: (complex, complex) axes have 4 — echo real, echo imaginary, anti-echo real, anti-echo imaginary. (real_complex, real_complex) and (complex, real) have 2 — real, imaginary. Other layouts raise `nmr:io:loadJeol:unsupportedLayout` (processed spectra, 3D data).
- Processed 1D spectra: the first axis is in ppm or Hz (the unit code in header byte 33 is `1a` or `0d`; an FID has seconds, `1c`). They raise `nmr:io:loadJeol:unsupportedProcessed`; load the measured FID instead.
- Data type: float32 or float64, from the header.
- When the sections need more bytes than the data length in the header, loading stops with `nmr:io:loadJeol:truncatedData2D`.

| Item | Description |
|---|---|
| **4 sections** (HSQC, HMQC) | Columns are interleaved echo / anti-echo and `fnmode_f1 = 'Echo-AntiEcho'`. Checked with real HSQC / HMQC data. Phase-sensitive NOESY / TOCSY data have not been available |
| **2 sections** (COSY, HMBC, HMQC in magnitude mode) | N-type: `fnmode_f1 = 'QF-N'`, so `doFFT2D` reverses the F1 frequency sign |
| **Imaginary sign (2D)** | Imaginary sign inversion identical to 1D, corrected with `conj(fidMatrix)` |
| **Group delay** | As for 1D data (step 5 above), applied along F2. `doFFT2D` does not halve the F2 first point of shifted data; F1 is halved as usual |
| **ppm centres** | `X_OFFSET` and `Y_OFFSET` (ppm) from the parameter table set `ref_ppm` and `ref_ppm_f1` |
| **F1 base frequency** | `Y_FREQ` in the parameter table. When absent, F2 BF is used for homonuclear data (WARN); heteronuclear data raise an error |

**Test validation (TestLoadJeol, TestLoadJeolArrayed, TestLoadJeol2D, TestReproduction)**:
- Structure tests: required fields, vendor tag (`info.vendor == 'JEOL'`)
- **2D tests** (`TestLoadJeol2D`): synthetic data (dim=2, FID shape, RMS plausibility, F2/F1 params, time axis, fnmode_f1='QF-N', dtype_2d field); float64 dtype regression (no NaN, dtype recorded); imaginary sign correction effect test; F1 base frequency homonuclear fallback test; real-data smoke tests (JEOL COSY/HSQC Rutin 400 MHz; skipped with `assumeFail` when absent)
- **Position tests** (`TestLoadJeolAxis`): tiled synthetic data with 2 and 4 sections place a signal at known (F2, F1) frequencies within 25 Hz; unsupported layout; group delay 19.66; real COSY data have their strongest signals on the diagonal; real arrayed data give an inversion-recovery amplitude curve; a (complex, complex) plane that meets the legacy conditions stays 2D, while a (real_complex, real_complex) one is still read as arrayed

### 2.4 loadJcampDx

**Purpose**: Build `nmrData` from a JCAMP-DX 5.01 text file (.jdx / .dx).

**Algorithm**:
1. Extract LDRs (Labelled Data Records: `##KEY= value`) line by line
2. Branch on `DATA TYPE`: `NMR FID` → `raw.fid` / `NMR SPECTRUM` → `spec.data` + `proc.isFT=true`
3. `XYDATA` decoding:
   - **AFFN**: direct parse of space/comma-delimited numerics
   - **ASDF** (SQZ/DIF/DUP compression): decode using the implemented character tables
     - SQZ: `@`=0, `A-I`=1–9 (positive), `a-i`=1–9 (negative)
     - DIF: `J-R`=1–9 (positive difference), `j-r`=1–9 (negative difference)
     - DUP: `S`=1, `T`=2, `U`=3, `V`=4, `W`=5, `X`=6, `Y`=7, `Z`=8, `s`=9, with further digits allowed. The count is the total number of occurrences, including the preceding value or difference
4. **NTUPLES**: Start at the `NTUPLES` LDR and identify pages from variable symbols in `DATA TABLE`; `DATA CLASS` is informational. Recombine pages into complex data
   - R page (`DATA TABLE` symbol R) → real vector
   - I page (`DATA TABLE` symbol I) → imaginary vector (optional)
   - Apply per-variable `##FACTOR=` scaling independently to each page
   - Axis parameters derived from `##FIRST=`, `##LAST=`, `##FACTOR=` INDEPENDENT variable columns
   - FID mode: `complex(reVec, imVec)` → `raw.fid`
   - Spectrum mode: `complex(reVec, imVec)` → `spec.data`
   - Descending-ppm guarantee: if X axis is ascending, `flip` to keep the axis descending (spectrum only)

**References**: Davies, A. N. & Lampen, P. (1993). *Appl. Spectrosc.* 47, 1093–1099.

**Test validation (TestLoadJcampDx)**:
- Synthetic data tests: AFFN FID/Spectrum, ASDF SQZ/DIF/DUP, XUNITS=HZ, nucleus extraction, error handling
  - NTuple FID: basic read, complex number validation, FACTOR scaling
  - NTuple SPECTRUM: basic read, complex spec.data
- Smoke tests: 8 IUPAC official test files
  - TESTFID.DX — ISAS ¹³C NTuple FID (R+I 2 pages, ASDF)
  - BRUKNTUP.DX — Bruker ¹³C NTuple SPECTRUM (R+I 2 pages)
  - TESTNTUP.DX — ISAS ¹³C NTuple SPECTRUM (R+I 2 pages)
- NMRShiftDB2 real data: spectrum input mode validation with `.jcamp` peak-table format

### 2.5 loadNmrMl

**Purpose**: Build `nmrData` from an nmrML XML file.

**Algorithm**:
1. Build a DOM tree with `xmlread`
2. Detect `<fidData>` (FID) or `<spectrumData>` (spectrum) elements
3. Base64 decode → IEEE 754 binary conversion:
   - Complex128: 16 bytes/point (double real + double imag)
   - Complex64: 8 bytes/point (single real + single imag)
4. Nucleus: from the ChEBI accession of `acquisitionNucleus` (`CHEBI_36928` → `13C`; `NMR:100071x` written by earlier AnyNMR versions is also read), else from its `name`. An FID with a group delay that is not corrected raises the warning `nmr:io:loadNmrMl:groupDelayNotCorrected`; AnyNMR does not correct it for nmrML

**Test validation (TestLoadNmrMl)**:
- Synthetic data tests: Complex128/64 FID, CV nucleus mapping, raw.time validation, error handling
- Smoke tests: nmrML examples use Varian or Bruker raw data with their respective parsers; a separate synthetic nmrML file uses `loadNmrMl`

### 2.6 validateNmrData

**Purpose**: Verify that an `nmrData` struct conforms to the specification of the [nmrData structure](function_reference.md#the-nmrdata-structure).

**Algorithm**: Hierarchical field validation
1. Check required fields in `raw`, `params`, `proc`, and `info`; `spec.data` and `spec.ppm` are required in spectrum input mode
2. Check selected types, including FID double and processing flags logical
3. Check ppm axis direction when present; in spectrum input mode compare `numel(spec.data)` with `params.npts`
4. When `proc.isFT == true`, `raw.fid = []` is allowed (spectrum-input mode)
5. Allowlist for `info.vendor` (`'Bruker'`, `'Varian'`, `'JEOL'`, `'JCAMP-DX'`, `'nmrML'`)
6. Combined validation of vendor list, type checks, and field existence
7. When `assignments` exists: validate required fields (char or string)
8. **DOSY pseudo-2D exception**: when `raw.dim == 2` and `raw.grad` exists and is non-empty (`isDosyPseudo2D = true`), skip F1 parameter requirements (`bf_f1`, `sw_hz_f1`, `npts_f1`, `nucleus_f1`, `fnmode_f1`, `ref_ppm_f1`). DOSY is pseudo-2D; the F1 axis corresponds to gradient strength, not ppm.

**Test validation (TestValidateNmrData)**:
- Valid Bruker data with several nuclei; JCAMP-DX and nmrML vendors accepted
- Spectrum input: valid data, missing fields and point-count mismatch
- Unknown vendor and invalid `orig_vendor` type rejected
- Assignments: valid entries, missing fields, and invalid types

### 2.7 exportJson

**Purpose**: Export `nmrData` metadata as a JSON file.

**Design rationale**: Large binary arrays (`raw.fid`, `spec.data`, `info.orig_header`) are excluded by default, producing human-readable metadata-centric JSON. The `'IncludeData'` option writes real parts as arrays under `spec.data` and `raw_fid_real` (from `raw.fid`).

**Test validation (TestExportJson)**:
- Normal output: params/info/proc fields present in JSON
- IncludeData: real parts serialized as `spec.data` and `raw_fid_real` arrays
- correlations: present/absent/empty struct/multiple entries/optional multiplicity field
- File write: real write to temp directory with read-back verification

### 2.8 exportJcampdx

**Purpose**: Export `nmrData` in JCAMP-DX 5.01 format.

**Design rationale**: Distributes NMR data in a vendor-neutral open text format. Outputs either the FID (time domain) or spectrum (frequency domain).

**Output format**:
- JCAMP-DX 5.01 compliant, AFFN (ASCII Free Format Numeric) encoding
- FID mode: `##DATA TYPE= NMR FID`; real/imaginary interleaved. `NPOINTS = numel(raw.fid)` (complex points)
- Spectrum mode: `##DATA TYPE= NMR SPECTRUM`; real part only. `NPOINTS = npts`
- `XFACTOR = 1.0`, `YFACTOR = 1.0` (no scaling)
- UTF-8 text output

**Test validation (TestExportJcampdx)**:
- FID/Spectrum: file created, LDR fields checked (DATA TYPE / ORIGIN / OBSERVE FREQUENCY)
- Round-trip: exportJcampdx → loadJcampDx; spectrum params (bf/nucleus/npts) match
- Errors: 2D data rejected; invalid directory; non-struct input

### 2.9 exportNmrMl

**Purpose**: Export `nmrData` as nmrML 1.0 XML format.

**Design rationale**: Standard XML format required for submission to repositories such as COSMOS/MetaboLights. Preserves complete binary representation of FID/spectrum via Complex128 base64 encoding.

**Output format**:
- A subset of the nmrML 1.0 schema; not validated against the XSD
- FID mode: Complex128 (little-endian IEEE 754) base64-encoded inside `<fidData>`
- Spectrum mode: same encoding inside `<spectrumList>` > `<spectrum1D>` > `<spectrumData>`
- Nucleus → ChEBI term: `1H` → `CHEBI_49637` (as in the official nmrML examples), `13C` → `CHEBI_36928`, `15N` → `CHEBI_36934`, `19F` → `CHEBI_36940`, `31P` → `CHEBI_37971`, `2H` → `CHEBI_29237`, `11B` → `CHEBI_52451`, `29Si` → `CHEBI_37974`; other nuclei are written by name only
- A spectrum also stores its first and last ppm, so a cropped range is read back unchanged
- Base64 conversion via `matlab.net.base64encode`

**Test validation (TestExportNmrMl)**:
- FID/Spectrum: file created, XML header, fidData/spectrumData elements present, acquisition parameters, nucleus accession
- Round-trip: exportNmrMl → loadNmrMl; params (bf/sw_hz/nucleus/npts) + data (real/imag AbsTol 1e-10) match
- Errors: 2D data rejected; invalid directory; non-struct input

### 2.10 loadAuto

**Purpose**: Automatically detect vendor from path and delegate to the corresponding parser. Standard entry point of the app.

**Algorithm**:
1. Call `nmr.util.detectVendor(dataPath)` to obtain vendor string.
2. `switch lower(vendor)` delegates to the appropriate parser:
   - `'bruker'` → `nmr.io.loadBruker`
   - `'varian'` → `nmr.io.loadVarian`
   - `'jeol'` → `nmr.io.loadJeol`
   - `'jcamp-dx'` → `nmr.io.loadJcampDx`
   - `'nmrml'` → `nmr.io.loadNmrMl`
3. On detection failure (`vendor == ''`) → `nmr:io:loadAuto:unknownVendor` error.

**Design rationale**: The GUI calls only `loadAuto` without needing to know the vendor. All vendor-specific pre-processing is self-contained within each `load<Vendor>` function; this function is a simple dispatch switch.

**Test validation (TestLoadAuto)**:
- Error: empty folder (`detectedVendor == ''`) → `nmr:io:loadAuto:unknownVendor`
- Error: non-existent path → same error
- Error: unknown extension (`.xyz`) → same error
- Routing JCAMP-DX (`.jdx`): synthetic AFFN spectrum; `info.vendor == 'JCAMP-DX'`, `proc.isFT == true`
- Routing JCAMP-DX (`.dx`): same (alternate extension)

---

## 3. nmr.processing — Spectral Processing

### 3.0 applyPreset

**Purpose**: One-line orchestration function that applies an experiment-type-specific processing pipeline. Holds no algorithm of its own; instead delegates to individual processing functions with experiment-specific parameters.

**Pipeline composition**:
- 1D: `applyWindow('em')` → `zeroFill` → `doFFT` → `autoPhase` → `correctBaseline` → `pickPeaks`
- 2D: `applyWindow('em')` → `zeroFill` → `doFFT2D` (phase/baseline/peak detection skipped)

**Presets**: `standard_1H`, `water_suppressed_1H`, `standard_13C`, `high_res_1H`, `standard_19F`, `2D_homonuclear`, `2D_heteronuclear`. Parameter details → [preset_catalog.md](preset_catalog.md)

**Auto-skip**: If `proc.isFT=true`, pre-FFT steps (applyWindow/zeroFill/doFFT) are auto-skipped. If `proc.isPhased=true`, autoPhase is auto-skipped. `SkipPreFFT`/`SkipPhase` options allow manual control.

**Test validation (TestApplyPreset)**:
- 1D presets: `isFT` is checked for standard ¹H, water-suppressed ¹H, ¹³C and ¹⁹F; `isPhased` is checked for standard ¹H, water-suppressed ¹H and ¹³C. The high-resolution ¹H test checks the output size.
- 2D presets: `isFT` is checked; phase correction is skipped.
- Unknown preset name → `nmr:processing:applyPreset:unknownPreset` error
- `SkipPhase=true` and automatic skipping for already transformed or phased data

### 3.1 applyWindow

**Purpose**: Apply an apodization window function to the FID to control spectral linewidth and resolution.

**Algorithm**:

| Window | Formula | Effect |
|---|---|---|
| Exponential (`em`) | $w(t) = \exp(-\pi \cdot \text{lb} \cdot t)$ | `lb > 0`: broadens lines (improves SNR). `lb < 0`: narrows lines (resolution-focused) |
| Gaussian-Lorentzian (`gm`) | $w(t) = \exp(-\pi \cdot \text{lb} \cdot t) \cdot \exp(-(\pi \cdot \text{gf} \cdot t)^2)$ | Lorentzian→Gaussian conversion. Used in 2D NMR |
| Sine bell (`sine`) | $w(n) = \sin\!\left(\frac{\pi n}{N-1}\right)$ | Forces both ends to zero. Standard in 2D NMR |
| Matched filter (`matched`) | $w(t) = \exp\!\left(-\frac{t}{\tau_{\text{eff}}}\right)$ where $\tau_{\text{eff}} = T_2^* / \text{lbScale}$ | Optimal filter matched to FID decay. Maximizes SNR (Claridge 2016, §4.2) |

**T2* acquisition order for matched filter**:
1. Explicit parameter `'t2star'`
2. Median (default) or mean (`stat='mean'`) of finite positive `peaks.fit_t2star` values
3. If neither is available, raise `nmr:processing:applyWindow:noT2star`

**Rationale for parameter defaults**:
- `em`: `lb` defaults to 0.5 Hz
- `gm`: `lb` defaults to 0 Hz and `gf` to 5 Hz

**Test validation (TestProcessing)**:
- Synthetic data: single-peak Lorentzian FID (`bf=400, sw=4000, N=1024, T2=0.1 s, f₀=200 Hz`)
- Window effect test: positive `lb` leaves the first FID point unchanged and attenuates the last
- Matched filter test: optimal linewidth applied based on input T2*
- Non-destructive test: `raw.fid` unchanged before and after processing
- History test: `proc.history` records operation='applyWindow', params.type

### 3.2 zeroFill

**Purpose**: Append zeros to the end of the FID to improve digital resolution after FFT.

**Algorithm**:
$$N_{\text{out}} = 2^{\operatorname{nextpow2}(\operatorname{round}(N \cdot \text{factor}))}$$

A positive `npts` overrides this size. If the requested size is at most N, the operation returns without padding.

Zero-filling reduces the frequency-domain point spacing to $\Delta f = \text{sw} / N_{\text{out}}$, improving peak position estimation accuracy. True resolution ($1/\text{AQ}$) is unchanged.

**Test validation (TestProcessing)**:
- Size tests: the default output is larger than N; `factor=4` gives 4096 points for N=1024
- Explicit size test: exact size with `'npts'` specification
- History test: operation='zeroFill' + params.factor_actual recorded

### 3.3 doFFT

**Purpose**: Discrete Fourier transform from FID (time domain) to spectrum (frequency domain).

**Algorithm**:

**Forward transform**:
1. First-point correction: $\text{fid}(1) \leftarrow \text{fid}(1) / 2$. This is disabled by `firstPointCorr=false`, or by `proc.first_point_corr_skip` when the option is left at its default.
   - Prevents DC baseline offset. Standard NMR practice
   - The JEOL loader sets the flag when it removes the digital filter delay. The first point left after the shift is not a t = 0 sample to be halved: the weight that empties the filter stop band (|f| > 0.45 of the sampled width) was 0.99 (median of 193 local 2D FIDs) and 0.83 (7 arrayed FIDs), both closer to 1 than to 0.5
2. FFT + NMR axis reordering:
   $$\text{spec} = \text{flip}(\text{fftshift}(\text{fft}(\text{fid})))$$
   Result: index 1 = high ppm (downfield)
3. Axis construction:
   $$\text{hz} = \text{linspace}(\text{sw}/2,\; -\text{sw}/2,\; N)$$
   $$\text{ppm} = \text{hz} / \text{bf} + \text{ref\_ppm}$$

**Inverse transform** (`'inverse', true`):
$$\text{fid} = \text{ifft}(\text{ifftshift}(\text{flip}(\text{spec})))$$

The inverse does not double the first point; a forward/inverse round trip retains any first-point halving.

**Test validation (TestProcessing)**:
- Synthetic data: single-peak FID with known frequency $f_0$ → peak ppm after FFT matches $f_0/\text{bf}$
- Tolerance: AbsTol = 0.05 ppm
- Round-trip test: with first-point correction disabled, the real FID matches after FFT → iFFT (AbsTol = $10^{-9}$)
- First-point correction test: checks output size with correction enabled
- isFT flag: confirms `proc.isFT = true`

### 3.4 doFFT2D

**Purpose**: Two-dimensional Fourier transform for a 2D FID matrix. Handles quadrature detection according to FnMODE.

**Algorithm**:

**First-point correction**: the first point is halved in F2 (before the F2 FFT) and in F1 (after pairing, before the F1 FFT). When `firstPointCorr` is left at its default and `proc.first_point_corr_skip` is true, F2 is not halved; F1, which does not pass the digital filter, is still halved. An explicit `firstPointCorr` applies to both dimensions. The history entry records `firstPointCorr` (F2) and `firstPointCorrF1`.

**Step 1 — F2 FFT** (acquisition dimension):
$$\text{specF2} = \text{flip}(\text{fftshift}(\text{fft}(\text{fid}, [], 1), 1), 1)$$

**Step 2 — F1 combination** (FnMODE-dependent):

| FnMODE | Modulation | Combination |
|---|---|---|
| States / States-TPPI | $\cos(\Omega_1 t_1)$ + $i\sin(\Omega_1 t_1)$ | $S = \text{cos-col} + i \cdot \text{sin-col}$ |
| Echo-AntiEcho (EA) | $e^{-i\Omega_1 t_1}$ + $e^{+i\Omega_1 t_1}$ | $S = E + \text{conj}(AE)$ |
| TPPI | $(-1)^n$ phase cycling | Full FFT after phase correction |
| QF | No pairing | Direct F1 FFT; complex values retained |
| QF-N | No pairing, N-type ($e^{-i\Omega_1 t_1}$) | F1 FFT with the frequency sign reversed |

> **QF note**: QF is not magnitude mode. It is used when each t1 increment is already a complex FID. The output remains complex; the user chooses whether to display `abs()`. QF-N is the same with the opposite F1 sign, used for JEOL COSY / HMBC data.

- **States**: odd columns (cos) + $i$ × even columns (sin) → hypercomplex → F1 FFT
- **Echo-AntiEcho**: Echo ($e^{-i\Omega t}$) + conj(AntiEcho) → constructive addition → F1 FFT. With an odd number of columns (for example a measurement stopped partway), the unpaired last column is ignored with a warning
- **States-TPPI**: States + $(-1)^n$ phase cycling (TPPI shift)

**Step 3 — F1 FFT**:
$$\text{spec2D} = \text{flip}(\text{fftshift}(\text{fft}(S, [], 2), 2), 2)$$

**F1 axis**:
$$\text{ppm\_f1} = \text{hz\_f1} / \text{bf\_f1} + \text{ref\_ppm\_f1}$$

**Test validation (TestDoFFT2D)**:
- Synthetic data: States-encoded 2D FID (`nF2=128, nF1=32, swF1=500, swF2=1000`)
  - F2: $\exp(2\pi i f_2 t_{\text{F2}}) \cdot \exp(-t_{\text{F2}} \cdot \text{decay})$
  - F1: odd columns $\cos(2\pi f_1 t_1)$, even columns $\sin(2\pi f_1 t_1)$
- Peak position tests: peak positions match input frequencies along both F2 and F1
- First-point flag (all FnMODE): with `first_point_corr_skip` the spectrum equals that of the same FID with its first row doubled; an explicit `firstPointCorr` overrides the flag
  - Tolerance: $1.5 \times \text{bin\_size}$ (allows for bin scatter)
- Size preservation test: States/EA halves the column count ($N_{\text{F1}} / 2$); TPPI retains full count
- Full FnMODE coverage: States, States-TPPI, EA, QF, TPPI

### 3.5 autoPhase

**Purpose**: Automatic phase correction by entropy minimization.

**Algorithm** (Chen et al., 2002):

Phase correction:
$$S_{\text{phased}}(n) = S(n) \exp\!\left(i[\phi_0+\phi_1(n/N-0.5)]\pi/180\right),\quad n=0,\ldots,N-1$$

Cost function:
$$C(\phi_0, \phi_1) = H(s) + \lambda \cdot P(s)$$

- **Entropy term** (method='deriv'):
  $$H = -\sum_n p_n \ln p_n, \quad p_n = \frac{|ds_n|}{\sum |ds_n|}$$
  where $ds = \operatorname{diff}(\operatorname{Re}(s))$
- **Entropy term** (method='abs'):
  $$p_n = \frac{|\text{Re}(s_n)|}{\sum |\text{Re}(s)|}$$
- **Negative penalty term**:
  $$P = \frac{1}{N}\sum_n [\min(\text{Re}(s_n), 0)]^2$$
  When `proc.first_point_corr_skip` is true, use $|\sum_n \min(\operatorname{Re}(s_n),0)| / \sum_n |\operatorname{Re}(s_n)|$ instead (zero if the denominator is at most `eps`).

**JEOL data without its group delay (peak-phase fit)**: applies when `proc.first_point_corr_skip` is true, `raw.dim` is not 2, the nucleus is not ¹⁹F, and none of `order`, `ph0_init`, `ph1_init`, `method`, `nStart`, `penalty` is given. These data need a large first-order phase, and the entropy cost prefers wrong phases there. Instead of the search below, a straight line is fitted to the peak phases:

- Peaks of $A=|S|$: height at least $\max(8\,\mathrm{median}(A), 0.02\max A)$, at least 8 points apart, the 30 highest (the maximum point if none)
- $q_k = (n_k-1)/N - 0.5$ and $F(\phi_1) = \sum_k A_k \exp(i(\arg S_k + q_k\phi_1\pi/180))$, with $\phi_1$ from 0° to 1080° in 2° steps
- Start at the smallest $\phi_1$ with $|F| \ge 0.98\max|F|$, climb to the local maximum, and take $\phi_0 = -\arg F$. `history.params.method` is `'peak'`

Basis: on 2179 JEOL (JNM-ECZ) measurements compared with the Delta-processed spectra of the same data (1 Hz exponential window, zero filling ×2), the number with a real-part correlation above 0.9 rose from 1570 to 2036 (¹H 1277→1402 of 1411, ¹³C 269→531 of 561, ³¹P 6→85 of 186). 19 spectra that were above 0.9 fell below it, 15 of them ¹³C. The range and the exclusion of ¹⁹F (16 of 21 against 18 with the entropy search) were chosen on these same data, so they are not an independent validation. Without window and zero filling the gain is smaller (391 against 344 of 545).

Limitations: a single peak leaves $\phi_1$ undetermined (it stays near 0); with few peaks the result can depend on the window and zero filling; data needing a negative $\phi_1$ are not handled; very narrow lines (about one point wide) are read less accurately, which zero filling or a window reduces; water-suppressed spectra were not evaluated. To use the entropy search, give one of the options above, for example `'method','deriv'`.

**Series (arrayed data)**: when `spec.data` has more than one column, one $(\phi_0,\phi_1)$ pair found on column 1 is applied to every column. In inversion recovery column 1 is negative, so such a series is turned by 180° to make the last column positive. It applies when `raw.dim` is not 2 and both of the following hold, with $x_k$ the FID of column $k$, $K$ the last column, and $w$ the mean power envelope of all columns (9-point moving average) minus the median of its last quarter, clipped at zero:

1. $\operatorname{Re}(\sum w\,\bar{x}_1 x_K) / \sqrt{\sum w|x_1|^2 \sum w|x_K|^2} < -0.3$
2. $p_k = \operatorname{Re}(\sum w\,\bar{x}_K x_k) / \sum w|x_K|^2$ rises monotonically: it never falls more than 0.2 below its running maximum

Condition 2 excludes pulse-width (nutation) series, which also change sign but go up and down. `phase_quality` is then computed on the last column, and `history.params.series_inverted` records the decision. Limitations: the delays must be in ascending order (delays are not read from the file); a series that never crosses zero is not recognised; a pulse-width sweep limited to 90–270° cannot be told apart from inversion recovery.

**Optimization**: Nelder-Mead (`fminsearch`) + multi-start (multiple initial values to avoid local minima)
- `nStart` ≥ 4 recommended to cover large phase errors (> 90°)
- Initial value: when not supplied, $\phi_0 = -\operatorname{angle}(fid(1))\cdot 180/\pi$. It falls back to zero when FID initialization is disabled, the FID is absent, or its first-point amplitude is less than 5% of its nonzero maximum.

**Reference**: Chen, L. et al. (2002). *J. Magn. Reson.* 158, 164–168.

**Quality metrics `proc.phase_quality`**: `negative_integral_ratio` is computed after autoPhase completes.

**Nucleus-dependent warning thresholds**:

| Nucleus | `neg_integral_ratio` warning threshold | Rationale |
|---|---|---|
| `'1H'` | 0.10 | Dense spectrum; baseline integral is small and the metric is reliable |
| `'13C'` and other sparse | 0.60 | Short d1 / low flip angle produces low-SNR spectra. Noise symmetry yields pos≈neg integrals (measured: 0.495). Phase correction itself is accurate |

Spaces are removed from nucleus and the result is lowercased before comparison with '1h'. Multi-column spectra with nonempty raw.grad use threshold 0.50 regardless of nucleus.

**Test validation (TestProcessing)**:
- Synthetic data: single-peak Lorentzian FID with injected known phase error ($\phi_0 = 45°$)
- Validation metric: `proc.phase_quality.negative_integral_ratio < 0.05`
- Multi-start test: `nStart=4` runs without warning on a phase error
- Multi-peak test: abs with nStart=4 reduces squared negative signal
- Large-misphase test: a 400° initial misphase completes without a warning
- `history.params` test: verifies `method`, `nStart`, `penalty` are all recorded
- Water-suppression preset integration test: `method='abs', nStart=4, penalty=0.5` → `isPhased=true` and negative component reduced
- 13C threshold test: nucleus='13C' + noise-dominant synthetic data → `phase_quality` fields exist and values are in [0, 1]
- Series tests: inversion recovery (one T1, and two peaks with different T1) ends positive; a same-sign series with `raw.grad`, a noise-only last column, a pulse-width series and 2D data are not turned
- Peak-fit tests (synthetic lines with a known phase error): a 700° first-order error is recovered within 15°; `ph1` is never negative; a single peak keeps `ph1` near 0; ¹⁹F, data without the flag and calls with a search option use the entropy search; `applyPreset` with default phase settings uses the peak fit

### 3.6 autoPhaseF1

**Purpose**: Automatic phase correction in the F1 direction of a 2D spectrum.

**Algorithm**:
1. **F2 projection integral**: $\text{proj} = \sum_{\text{F2}} \text{spec}(:,k)$ → 1D vector (improves SNR; standard in TopSpin / MestReNova)
2. Apply entropy minimization to the projection. Unlike `autoPhase`, F1 always uses the squared negative penalty, including when `first_point_corr_skip` is true
3. Apply the resulting $(\phi_0^{F1}, \phi_1^{F1})$ to all F2 rows simultaneously via `correctPhaseF1`

**Pivot**: 0.5 (the F2 convention, applied to F1)

**Test validation (TestAutoPhaseF1)**:
- Synthetic data: 2D spectrum (`nF2=32, nF1=128`) with Lorentzian center at index 64, half-width γ=3
- Phase error injection: $\exp(i(\phi_0 + \phi_1(k/N - \text{pivot})) \pi/180)$, range 30°–150°
- order=0 test: 150° error → `negative_fraction_f1` improves after correction
- Deterministic tests: inverse of a 120° error gives zero negative projection fraction; a separate +45°/−45° test restores the real spectrum (AbsTol = $10^{-10}$)
- Accumulation test: cumulative `ph1_f1` values are correctly summed
- raw.fid invariance test: the input is not modified

### 3.7 correctPhase

**Purpose**: Manual zero-order and first-order phase correction.

**Algorithm**:
$$S_{\text{corrected}}(n) = S(n)\exp\!\left(i[\phi_0+\phi_1(n/N-\text{pivot})]\pi/180\right),\quad n=0,\ldots,N-1$$

- $\phi_0$, $\phi_1$ in degrees
- pivot default: 0.5 (spectral center)
- `proc.ph0`, `proc.ph1` stored as cumulative values

**Test validation (TestProcessing)**:
- Magnitude preservation and 90° rotation tests
- Accumulation test: two calls → `proc.ph0` equals summed value
- The rotation test checks the resulting real component against the original imaginary component

### 3.8 correctPhaseF1

**Purpose**: Manual phase correction in the F1 direction of a 2D spectrum.

**Algorithm**:
$$S(:, k)_{\text{corrected}} = S(:, k)\exp\!\left(i[\phi_0^{F1}+\phi_1^{F1}(k/N-\text{pivot})]\pi/180\right),\quad k=0,\ldots,N-1$$

Broadcast: `(nF2 × nF1) .* (1 × nF1)` applies to all F2 rows simultaneously. Lazy initialization (checks `isfield` before setting to 0).

**Test validation (TestAutoPhaseF1)**:
- Linear ramp verification: phase of each column changes linearly after $\phi_1$ application
- Accumulation test: addition of `proc.ph1_f1`

### 3.9 correctBaseline

**Purpose**: Remove baseline distortion from the spectrum. Three methods under a unified interface.

#### 3.9.1 Polynomial method (default)

**Algorithm**:
1. Auto-detect baseline candidate points: $|\text{Re}(s_n)| < \text{threshold} \times \max|\operatorname{Re}(s)|$ (default threshold = 0.05)
2. Compute polynomial coefficients: `polyfit(ppm_baseline, spec_baseline, degree)`
3. Evaluate baseline: `polyval(coeffs, ppm_all)` at all ppm points
4. `spec_corrected = spec - baseline` (subtracted from real part only; imaginary part preserved)

- `degree` default = 2: sufficient for gradual baseline distortion; higher orders risk overfitting
- `regions` option: restrict fitting to user-specified ppm ranges (avoids peak regions)

#### 3.9.2 ALS (Asymmetric Least Squares)

**Reference**: Eilers, P. H. C. & Boelens, H. F. M. (2005). *Baseline Estimation by Asymmetric Least Squares Smoothing*.

**Algorithm**: Minimization problem
$$\min_z \left[\sum_i w_i (y_i - z_i)^2 + \lambda \|D^2 z\|^2\right]$$

- $D^2$: second-difference matrix ($(N-2) \times N$)
- $w_i$: asymmetric weights. $w_i = p$ if $y_i > z_i$; else $w_i = 1-p$
- Iterative update: $z \leftarrow (W + \lambda D^T D)^{-1} W y$, $W \leftarrow \text{diag}(w)$
- Convergence: $\|z_{\text{new}} - z\| < 10^{-6} \times (\|z_{\text{new}}\| + \varepsilon)$

**Parameters**:
- `lambda`: smoothness control. Larger → smoother. Default $10^6$
- `p_asym`: asymmetry parameter $(0, 1)$. Smaller → follows lower envelope. Default 0.01
- `niter`: iteration count. Default 10

**Scale normalization (v0.14 implementation)**:

Both terms of the stated objective scale quadratically when y and z are scaled together. The implementation normalizes inside `computeALS_`:

$$y_n = y \,/\, s, \quad s = \max|y|$$
$$z_n = \text{ALS}(y_n, \lambda, p, \text{niter})$$
$$z = z_n \cdot s$$

The implementation rescales the result to the original amplitude. When $s=0$ (all-zero spectrum), it returns $z=0$.

**Applicability notes**:
- `p_asym=0.01` is tuned for spectra where all real-part peaks are positive. For spectra **with phase-inverted peaks** (DEPT, difference spectra, edited HSQC, etc.), negative peaks are misclassified as "baseline candidates" and `'als'` is inappropriate. Use `'poly'` or `'snip'` in these cases.
- For large point counts ($N > 32768$), each iteration solves a banded system $O(N)$. Not normally a concern, but note that increasing `niter` scales computation linearly.

#### 3.9.3 SNIP (Statistics-sensitive Non-linear Iterative Peak-clipping)

**Reference**: Ryan, C. G. et al. (1988). *Nucl. Instr. Meth. B* 34, 396–402.

**Algorithm**:
$$v_i^{(m)} = \min\!\left(v_i^{(m-1)},\; \frac{v_{i-m}^{(m-1)} + v_{i+m}^{(m-1)}}{2}\right), \quad m = 1, 2, \ldots, \text{niter}$$

- Boundary: padded with edge values (more stable than zero-padding)
- `niter`: maximum window half-width (in points). Must exceed the peak FWHM
- **Scale invariance**: only min/midpoint comparisons — algorithm is scale-invariant under positive amplitude scaling

**Applicability notes**: Dense spectra (e.g. ¹H with signals distributed across the full range) may suffer from over-clipping if `niter` is too small. In such cases, `'als'` or `'poly'+'regions'` is recommended.

#### 3.9.4 'auto' method (v0.14+)

**Purpose**: Automatically select the optimal method based on nucleus information, allowing users to skip explicit parameter specification.

**Selection logic**:
```
nucleus = nmrData.params.nucleus  (falls back to snip if absent)
if lower(remove_spaces(nucleus)) == '1h'  →  method = 'als'
else                        →  method = 'snip'
```

**Rationale**:
- ¹H spectra: signals distributed across the full spectral range; ALS avoids the need to specify signal-free regions
- ¹³C, ¹⁵N, etc.: sparse density with many signal-free regions; SNIP iterative clipping is effective
- snip fallback when nucleus field absent: conservative non-destructive choice for unknown nuclei

**Limitations**: Nucleus routing is general purpose; 'auto' may select an inappropriate method for some data. For ¹H DEPT spectra (phase-inverted peaks), `'poly'` should be explicitly specified even though 'auto' would choose 'als'.

**Tests**:
- `testBaselAuto_1H_picksAls`: nucleus='1H' → history records method='als'
- `testBaselAuto_13C_picksSnip`: nucleus='13C' → method='snip'
- `testBaselAuto_noNucleus_picksSnip`: nucleus field absent → 'snip' fallback
- `testBaselAuto_specSizeUnchanged`: output size matches input (output contract)

**Common**: `proc.baseline_quality` is computed after correction. If poly has fewer than degree + 1 candidate points, it returns early without correction or quality computation:
- `residual_mean`: mean residual in baseline regions
- `residual_std`: standard deviation of residuals
- `offset_ratio`: absolute residual mean divided by positive `proc.snr_sigma`, otherwise positive residual standard deviation, otherwise 1

**Nucleus-dependent `offset_ratio` warning thresholds**:

| Nucleus | `offset_ratio` warning threshold | Rationale |
|---|---|---|
| `'1H'` | 1.0 | Many baseline candidate points; noise estimation is reliable |
| `'13C'` and other sparse | 3.0 | Fewer baseline points reduce estimation accuracy, and broad baseline characteristics physically increase residuals (measured: 2.13). Not a correction failure |

**Test validation (TestProcessing)**:
- Synthetic data: single-peak Lorentzian + known quadratic baseline (20% of peak amplitude)
- ALS test: after correction, RMS in off-peak region ($|ppm - 0.5| > 3.5$) decreases
- ALS tests:
  - basic: size invariant, history recorded, method='als', lambda recorded, imaginary unchanged, quality fields, broad baseline reduction (O(1) scale)
  - scale invariance: normalized shapes of O(1) and O(1e9) agree within AbsTol=0.05
  - large-amplitude direct regression: verifies edge RMS actually reduces for O(1e9) spectrum (regression test for v0.14 scale normalization fix)
  - zero spectrum: all-zero input returns all-zero without error (`scale==0` branch)
  - convergence: flat signal niter=1/20 identity; convergence condition accuracy
- SNIP tests: same structure (method='snip', niter recorded)
- 'auto' tests: see above
- Error/backward-compat: unknownMethod error; explicit method='poly' gives identical result

### 3.10 pickPeaks

**Purpose**: Detect peaks in a 1D NMR spectrum.

**Algorithm**: NMR wrapper around Signal Processing Toolbox `findpeaks`
- **Prominence threshold**: $\text{minProm} \times \text{maxVal}$
  - $\text{maxVal}$: default is global maximum of spectrum $\max(\text{Re}(s))$
  - Prominence = peak rise above its local baseline. Suppresses noise false-positives
- **excludeRegions**: ppm regions excluded from `maxVal` computation (Nx2 matrix)
  - In water-suppressed experiments (noesypr1d / presat / zgpr), the residual water peak (~4.7 ppm) dominates `maxVal`, causing metabolite peak prominences to fall below threshold
  - Points in the excluded region are masked before computing `maxVal`. The actual peak detection (`findpeaks`) still operates on the full spectrum, so detection of the water peak itself is unaffected
  - Fallback: if positive signal vanishes after exclusion, use the global maximum
- **minHeight**: absolute height threshold (optional)
- **maxWidth**: upper limit on peak width ($\text{maxWidth} / \Delta\text{ppm}$ samples)

**Recommended settings (water-suppressed experiments)**:
```matlab
nmr.processing.pickPeaks(nmrData, 'excludeRegions', [4.2 5.2])
% Keep minProm at default 0.02; exclude water region to properly detect metabolite peaks
% (the water_suppressed_1H preset also lowers minProm to 0.001)
```

**Output**: `peaks.ppm`, `peaks.hz`, `peaks.height`, `peaks.width` (FWHM in ppm)

**Test validation (TestProcessing)**:
- Synthetic data: peaks at known positions with known FWHM → detected position within AbsTol = 0.05 ppm
- minProm test: threshold change suppresses noise peaks
- Empty spectrum test: 0 peaks detected without error
- excludeRegions test: in a 10:1 bimodal spectrum, small peak detected only when `excludeRegions=[3.5 4.5]`
- excludeRegions=[] test: empty excludeRegions produces same result as default
- multiRow test: Nx2 matrix specification produces no error

### 3.11 fitPeaks

**Purpose**: Fit Lorentzian / pseudo-Voigt profiles to detected peaks; quantify linewidth, T2*, and area.

**Model definitions**:

**Lorentzian**:
$$L(x) = A \cdot \frac{(\gamma/2)^2}{(x - x_0)^2 + (\gamma/2)^2}$$

**Pseudo-Voigt**:
$$\text{PV}(x) = A \left[\eta \cdot L_{\text{norm}}(x) + (1 - \eta) \cdot G_{\text{norm}}(x)\right]$$
$\eta \in [0, 1]$: Lorentzian fraction

**Fitting window**:
- Default halfWin: $\max(5 \times \text{peak.width},\; 0.05)$ ppm
- **Overlap grouping**: peaks with overlapping windows are fit simultaneously; fallback to individual fits on failure
- Data sorted ascending before passing to `fit` (ppm axis is descending)
- Required points: max(4, shape coefficients + baseline coefficients + 1). If fewer points are available, expand the window; if still insufficient, use the `pickPeaks` estimate.

**T2* estimation**:
$$T_2^* = \frac{1}{\pi \cdot \text{FWHM}_{\text{Hz}}}$$
(Friebolin (2011), §4.3.1)

**Analytical area**:
- Lorentzian: $A_{\text{int}} = A \cdot \pi \cdot \gamma / 2$
- Voigt: $A_{\text{int}} = A \cdot \gamma/2 \cdot (\eta \pi + (1-\eta)\sqrt{\pi/\ln 2})$

**Test validation (TestFitPeaks)**:
- Synthetic data: single peak (`T2=0.05 s, bf=400, FWHM_ppm≈0.016`)
- Lorentzian accuracy: center AbsTol 0.02 ppm, FWHM RelTol 10%, T2* RelTol 10%, $R^2 > 0.99$, area vs. analytical formula
- 2-peak: simultaneous $K=2$ fit success, residuals cell size
- Voigt: center, $\eta \in [0,1]$, Lorentzian input → $\eta > 0.5$, $R^2 > 0.99$
- Overlap grouping: overlap grouping, auto vs. individual $R^2$ comparison, center/height/FWHM/area accuracy under overlap, robustness under linear baseline, fallback test
- Threshold rationale: AbsTol 0.02 ppm ≈ 2 FFT bins; RelTol 10% is the standard tolerance for discretization error

### 3.12 estimateSNR

**Purpose**: Estimate the Signal-to-Noise Ratio of a 1D NMR spectrum.

**Algorithm**:
$$\text{SNR} = \frac{\max(\text{height})}{\sigma_{\text{noise}}}$$

**Noise region selection**:
1. Automatic: candidate from both ends of spectrum (`noiseFrac`, default 5%)
2. Solvent residual peak exclusion: auto-exclude known ppm ranges for DMSO-d6, CDCl₃, etc.
3. **MAD-based outlier removal**:
   $$\sigma_{\text{MAD}} = \frac{\text{median}(|x - \text{median}(x)|)}{0.6745}$$
   Points where $|x - \text{med}| > 3\sigma_{\text{MAD}}$ are excluded

**Nucleus-dependent thresholds**: ¹H: SNR ≥ 10, ¹³C: SNR ≥ 5, other: SNR ≥ 3

**Test validation (TestEstimateSNR, TestProcessing)**:
- Synthetic data: Gaussian peak with known SNR + Gaussian noise (`rng(42)` fixed seed)
- SNR accuracy: within 50–150% of expected (limited by finite-sample statistics of noise region)
- Noise region recording: `proc.snr_noise_region` contains ppm_min/ppm_max/n_points
- `proc.snr` assignment

### 3.13 estimateSNR2D

**Purpose**: Estimate the Signal-to-Noise Ratio of a 2D NMR spectrum.

**Algorithm**:
$$\text{SNR} = \frac{\max(\text{real}(\text{spec.data}))}{\sigma_{\text{noise}}}$$

**Noise region selection (corner method)**:
- `spec.data` is a `[nF2, nF1]` complex matrix (rows = F2, columns = F1)
- F2 direction: rows at both ends of spectrum (both `noiseFrac` fractions, default 5%) as noise candidates
- F1 direction: columns at both ends of spectrum (both `noiseFrac` fractions) as noise candidates
- Noise elements = real values at the 4 corners (intersection of F2 noise rows and F1 noise columns)
- Explicit override: `noiseRegion` (F2 ppm range), `noiseRegion_f1` (F1 ppm range)

**MAD-based outlier removal** (same method as estimateSNR):
$$\sigma_{\text{MAD}} = \frac{\text{median}(|x - \text{median}(x)|)}{0.6745}, \quad \text{exclude } |x - \text{med}| > 3\sigma_{\text{MAD}}$$

**Nucleus-dependent thresholds**: based on F2 nucleus. ¹H: SNR ≥ 10, ¹³C: SNR ≥ 5, other: SNR ≥ 3

**Output fields**:
- `proc.snr`, `proc.snr_sigma`, `proc.snr_threshold` — same as 1D
- `proc.snr_noise_region.ppm_min_f1`, `ppm_max_f1` — F1 ppm range (2D extension)

**Test validation (TestEstimateSNR2D)**:
- Synthetic data: `[nF2, nF1]` random Gaussian noise (fixed seed) + central Gaussian peak
- SNR accuracy test: known ratio A/σ = 100 → result within ±50%
- Scale ratio test: doubling peak amplitude → SNR approximately doubles (ratio 1.2–2.8)
- All 5 fields of `snr_noise_region` validated
- ppm range within-axis consistency validated
- Error cases: not2D, notFT, bad noiseRegion, bad noiseRegion_f1
- Threshold ±50% rationale: finite-sample statistics of corner elements + probabilistic variation from MAD outlier removal

### 3.14 estimateT2starFid

**Purpose**: Estimate T2* directly from the FID time domain, avoiding spectral FWHM bias.

The fit uses the magnitude of the whole FID. Demodulation in step 2 does not change that magnitude, so `peakPpm` has no effect on the result, and with several components the result is a mixture of their decays rather than the T2* of one peak.

**Algorithm**:
1. Detect dominant peak frequency $f_0$ from FFT amplitude
2. Demodulate: $\text{fid\_demod} = \text{fid} \cdot \exp(-i 2\pi f_0 t)$
3. Envelope: $|\text{fid\_demod}| \approx A \exp(-t/T_2^*)$
4. Noise floor: estimated from FID tail (`noiseFrac`)
5. Fitting region: from the first point through the first point below `snrThreshold` (inclusive); use all points if no such point exists or its index is less than 16
6. Subtract the noise floor from the envelope, clamp to a positive minimum, and fit its logarithm linearly against time; $T_2^* = -1/\text{slope}$

**Advantage**: Avoids FWHM biases from shimming, eddy currents, and baseline artifacts

**Test validation (TestEstimateT2starFid)**:
- Synthetic data: single-peak FIDs with known T2* (20–500 ms)
- Accuracy: the 20 ms single-peak estimate is 70–130% of the true value; the multi-peak dominant and long-T2* cases are 50–200% of their true values
- Threshold rationale: systematic error from finite fitting interval + noise contribution

### 3.15 integrate

**Purpose**: Numerical integration over specified ppm ranges (precursor to qNMR quantitation).

**Algorithm**:

| Method | Error order | Formula |
|---|---|---|
| Trapezoidal | $O(h^2)$ | $I = \sum_i \frac{y_i + y_{i+1}}{2} \Delta x_i$ |
| Simpson 1/3 | $O(h^4)$ | $I = \frac{h}{3}[y_0 + 4y_1 + 2y_2 + 4y_3 + \cdots + y_{2n}]$ |

- **Trapezoidal rule by default** (`method='trapz'`); Simpson's rule can be selected with `method='simpson'`
- **Baseline correction** (optional): subtract the line connecting the integration region endpoints
- **Sensitivity analysis** (optional): vary integration limits by ±0.01 ppm and compute relative variation
- **nH**: store the proton count with each region; the integral is not divided by `nH`

**Test validation (TestIntegrate)**:
- Simpson vs Trapz: difference < 1% for smooth peaks
- Order independence test: permuting region specification order gives identical results (AbsTol = $10^{-20}$)
- struct input test: the 3H region retains nH=3
- Empty region test: out-of-range specification produces no error

### 3.16 quantify

**Purpose**: qNMR quantitation by the internal standard method.

**Quantitation formula** (internal standard method):
$$P_x = \frac{I_x}{I_{\text{std}}} \cdot \frac{N_{\text{std}}}{N_x} \cdot \frac{M_x}{M_{\text{std}}} \cdot \frac{m_{\text{std}}}{m_x} \cdot P_{\text{std}}$$

- $I$: integral, $N$: proton count, $M$: molecular weight, $m$: mass weighed, $P$: purity

**Uncertainty propagation** (GUM 2008, logarithmic derivative method):
$$u_{c,\text{rel}} = \sqrt{u_{\text{rel}}(I_x)^2 + u_{\text{rel}}(I_{\text{std}})^2 + u_{\text{rel}}(m_x)^2 + u_{\text{rel}}(m_{\text{std}})^2 + u_{\text{rel}}(M_x)^2 + u_{\text{rel}}(M_{\text{std}})^2 + u_{\text{rel}}(P_{\text{std}})^2}$$

$$U = k \cdot u_c, \quad k = 2 \text{ (95% CI)}$$

**Default uncertainty sources**:
- Weighing: $u_m = 0.1$ mg (analytical balance resolution)
- Reference purity: $u_P = P_{\text{std}} \times 0.001$ (0.1% relative)
- Integration: $u_{I,\text{rel}} = 1/\text{SNR}$ or 0.02 (2%)

**References**: JCGM 100:2008 (GUM)

**Test validation (TestQuantify)**:
- Synthetic data: 2 regions with known integral ratio → quantitation result matches theoretical value
- Uncertainty test: validates GUM propagation formula output
- Precondition test: error if `integrate` hasn't been called

### 3.17 validateQuant

**Purpose**: Assess the validity of qNMR measurement conditions against quantitative criteria.

**Criteria** (this tool's guideline values, not a regulatory requirement):

| Item | Safe | Warning | Critical |
|---|---|---|---|
| $d_1 / T_{1,\max}$ | ≥ 7 | 5–7 | < 5 |
| S/N | ≥ 200 | 50–200 | < 50 |
| RSD | < 1% | 1–5% | ≥ 5% |
| Temperature | 200–360 K | out of range | — |

- $d_1$: recycle delay. $d_1 / T_1 \geq 7$ gives saturation-related quantitation error < 0.1% (Ernst et al. 1987)
- S/N ≥ 200 (below 50: critical): this tool's guideline values. For comparison, S/N of 250:1 has been proposed for ¹H to reach a precision better than 1% (Diehl et al. 2007)
- RSD < 1% (5% or more: critical): this tool's guideline values for repeatability

**Test validation (TestQuantify)**:
- Boundary value tests for each threshold: safe/warning/critical transitions
- Unknown parameter test: 'unchecked' verdict when d1 or T1 is NaN

### 3.18 setReference

**Purpose**: Set the chemical shift reference for the ppm axis (non-destructive axis management).

**Algorithm**:
$$\text{ref\_ppm}_{\text{new}} = \text{ref\_ppm}_{\text{old}} + (\text{refPpm} - \text{peakPpm})$$

When `peakPpm` is specified, the current ppm value `peakPpm` is moved to target value `refPpm`. Only the axis vector is recomputed (calls `calcAxes`); data arrays are not shifted.

**Test validation (TestProcessing)**:
- Known peak movement test: TMS peak set to 0.0 ppm → position within AbsTol
- Non-destructive test: `raw.fid`, `spec.data` unchanged

### 3.19 calibrateReference

**Purpose**: Auto-detect the solvent residual peak and perform ppm calibration.

**Algorithm**:
1. Look up expected ppm from solvent reference table:
   - DMSO-d6: 2.50 ppm (¹H), 39.52 ppm (¹³C)
   - CDCl₃: 7.26 ppm (¹H), 77.16 ppm (¹³C)
   - D₂O: 4.79 ppm (¹H), etc.
2. Search window: ±`defaultWindow(nucleus)` (¹H: ±1.5 ppm, ¹³C: ±4.0 ppm)
3. Current ppm of window maximum → calibrate to target ppm via `setReference`
4. 2D `axis='F1'` / `'both'`: the F1 search uses the projection onto F1. F1 referencing of JEOL 2D data has not been verified on real data; check the result against the F2 axis

**Test validation (TestCalibrateReference)**:
- Synthetic data: the DMSO-d6 and CDCl₃ residual peaks are calibrated to the table values
- Unknown solvent test: a warning is issued and the data is returned

### 3.20 interactivePhase

**Purpose**: Interactive phase correction UI based on uifigure.

**Design rationale**: Uses the `uifigure`/`uislider` API. Real-time ph0/ph1 slider manipulation; commit/discard via Apply/Cancel.

**Test validation (TestVisualization)**: the interactive UI is not tested; only the error for non-Fourier-transformed input is checked.

### 3.21 optimizeMatchedLbScale

**Purpose**: Automatically optimize the `lbScale` parameter of the matched filter using an objective function score.

**Algorithm**: Grid search
- For each candidate `lbScale`: applyWindow(matched) → optional zeroFill → doFFT → optional autoPhase (default false) → estimateSNR and linewidth estimation
- `firstPointCorr` is passed to `doFFT` only when the caller gives it. When it is omitted, the scan follows the same first-point rule as the final FFT (section 3.3), so data with `proc.first_point_corr_skip` is not halved
- Objective function: maximize SNR or SNR with a linewidth penalty (default)

**Test validation (TestProcessing)**:
- Synthetic data: the returned `lbScale` is one of the candidates, and the best score equals the maximum of the scanned scores
- Output structure test: result fields present
- First-point flag: with `proc.first_point_corr_skip` and no `firstPointCorr`, the SNR values equal those of `firstPointCorr=false` and differ from `true`; without the flag they equal those of `true`

### 3.22 detectCorrelations

**Purpose**: Auto-detect cross-peaks in a 2D NMR spectrum and store them in the `correlations` struct.

**Algorithm**: Pure MATLAB 2D local-maximum detection (no Image Processing Toolbox required)

```
localMax2D(spec, halfWin):
  for each shift in [-halfWin..+halfWin] × [-halfWin..+halfWin]:
    if spec(i,j) >= spec(i+di, j+dj) for all shifts:
      mark (i,j) as local maximum
  exclude the halfWin-wide boundary
```

- `MinHeight` threshold: candidates below `MinHeight` times the maximum of the real spectrum are removed; with `UseAbs`, the maximum complex magnitude is used instead
- Intensity normalization: normalized to $[0, 1]$
- Output: `ppm_f2`, `ppm_f1`, `intensity`, `type`, `semantic_tag`, `confidence`
- `semantic_tag` mapping: COSY→`H-H_bond`, HSQC→`H-C_1bond`, HMBC→`H-C_longrange`, NOESY→`H-H_spatial`

**Test validation (TestDetectCorrelations)**:
- Synthetic data: 2D spectrum with peaks at known positions and amplitudes
- MinHeight test: detection count varies with threshold
- UseAbs test: presence/absence of negative peak detection
- Type tests: `info.experiment` → COSY/HSQC/HMBC/NOESY; explicit `Type` → TOCSY
- Required field validation
- `intensity ∈ [0, 1]` range test
- History append test on all-zero spectrum (bug regression)

### 3.23 classifyDeptMultiplicity

**Purpose**: Classify CH/CH₂/CH₃ from three DEPT-45/90/135 measurements.

**Algorithm** (sin^n rule):

Signal intensity in the DEPT pulse sequence depends on the number of attached protons $n$:
$$I(\theta) \propto \sin\theta \cdot \cos^{n-1}\theta$$

| DEPT | θ | CH ($n=1$) | CH₂ ($n=2$) | CH₃ ($n=3$) |
|---|---|---|---|---|
| DEPT-45 | 45° | $+$ | $+$ | $+$ |
| DEPT-90 | 90° | $\max$ | $0$ | $0$ |
| DEPT-135 | 135° | $+$ | $-$ | $+$ |

**Classification rules**:
- **CH**: $d_{90} \geq \text{MinHeight}$ (signal present in DEPT-90)
- **CH₂**: $d_{90} < \text{MinHeight}$ and $d_{135} \leq -\text{MinHeight}$ (negative in DEPT-135)
- **CH₃**: $d_{90} < \text{MinHeight}$ and $d_{135} \geq \text{MinHeight}$ (positive in DEPT-135)
- **unknown**: none of the above
- **quat** (quaternary carbon): no signal in DEPT → not detectable by this function

**Limitation**: the DEPT-90 test is applied first. A CH₂ or CH₃ peak that leaks into DEPT-90 at or above `MinHeight` (for example from a pulse-angle or J-coupling mismatch) is classified as CH, even if it is negative in DEPT-135. Check the DEPT-135 sign of the peaks reported as CH. On real data, only CH and CH₃ have been verified (one sample); CH₂ has not.

**Preprocessing**: Linearly interpolate DEPT-90 and DEPT-135 onto the DEPT-45 ppm axis. At each DEPT-45 local maximum, read the interpolated DEPT-90 and DEPT-135 values; `PpmTol` sets the neighborhood used to find the DEPT-45 intensity.

**Test validation (TestClassifyDeptMultiplicity)**:
- Synthetic data: DEPT-45/90/135 generated with theoretical intensity ratios from the sin^n rule
  - CH: amp × [sin45°, sin90°, sin135°] = [0.707, 1.0, 0.707]
  - CH₂: amp × [sin45°cos45°, 0, sin135°cos135°] = [0.5, 0, -0.5]
  - CH₃: amp × [sin45°cos²45°, 0, sin135°cos²135°] = [0.354, 0, 0.354]
- Single-peak classification tests: correct CH/CH₂/CH₃ classification
- Mixed spectrum tests: simultaneous multi-peak classification
- MinHeight tests: detection count varies with threshold
- Precondition errors: dimension mismatch, non-FT, empty spectrum, etc.

### 3.24 editHsqcWithDept

**Purpose**: Attach `multiplicity` fields from DEPT classification results to HSQC `correlations` entries.

**Algorithm**:
1. Iterate over each entry in `nmrData.correlations`
2. **`type` filter**: if `isfield(entry,'type') && type ~= 'HSQC'` → `continue` (entry left entirely unchanged)
3. Retrieve `ppm_f1` (¹³C ppm) of HSQC entry
4. Compare distance with each `.ppm` in `deptResult`: $\Delta = |\text{ppmF1}_k - \text{deptPpm}_j|$
5. If $\min_j(\Delta) \leq \text{PpmTol}$ → `correlations(k).multiplicity = deptResult(j).multiplicity`
6. No match → `correlations(k).multiplicity = ''`
7. Append match count (nMatched/nCorr) to `proc.history`

**Design rationale**:
- DEPT results are produced independently by `classifyDeptMultiplicity`
- HSQC F1 axis is ¹³C (ppm_f1 is carbon ppm)
- `multiplicity` is an optional field and is not checked by `validateNmrData`
- Quaternary carbons do not appear in HSQC, so they do not interfere with DEPT-HSQC matching

**Test validation (TestEditHsqcWithDept)**:
- Single match: CH / CH₂ / CH₃ / unknown × 1 each
- Multi-peak: 3 full matches / partial match / no match
- `PpmTol` boundary: in-tolerance match (0.09 < 0.10) / over-tolerance (0.15 > 0.10) / relaxed (0.25)
- Nearest-neighbor selection: 2 DEPT peaks both within tolerance → closer one selected
- Empty `deptResult ([])`: all correlations set to `''`
- History recording: nMatched/nCorr validated
- **Non-HSQC preservation**: entries of `type != 'HSQC'` (e.g. COSY) have `multiplicity` left entirely unchanged (`testNonHsqcCorrelationsUntouched`)

### 3.25 addAssignment

**Purpose**: Append entries to `nmrData.assignments`.

**Design rationale**: Manual assignment input helper. `peak_id` / `atom_label` required; `Source` / `Notes` as named arguments. Cumulative append to struct array.

**Test validation (TestAddAssignment)**:
- Required fields test: output contains `peak_id`, `atom_label`, `source`, `notes`
- Default value test: Source='manual', Notes=''
- Accumulation test: 2 calls → `numel(assignments) == 2`
- Error test: empty string / non-char argument
- validateNmrData integration test: output passes validation

### 3.26 transformFid

**Purpose**: Fourier-transform by dimension: `doFFT2D` (3.4) when `raw.dim == 2`, otherwise `doFFT` (3.3).

**Test validation (TestProcessFid)**: `spec` equals that of the dimension-specific function for the 1D and 2D sample data.

### 3.27 processFid

**Purpose**: The app's FID pipeline: `applyWindow` (3.1) → `zeroFill` (3.2) → `transformFid`. The input should be the unprocessed data.

**Test validation (TestProcessFid)**: `spec` and the sequence of `proc.history` operations equal the step-by-step calls (1D and 2D samples).

### 3.28 defaultLineBroadening

**Definition**: `lb` (Hz) = 2.0 (13C), 1.0 (19F), 5.0 (31P), 0.5 (1H and any other nucleus). Case and surrounding spaces are ignored.

**Rationale**: The defaults of the app, moved unchanged. They are empirical starting values for exponential apodization, not derived from a specific reference: nuclei measured with lower sensitivity or broader lines get a larger value. Preset pipelines have their own values (`applyPreset`, 3.0).

**Test validation (TestProcessFid)**: each nucleus above, a padded lower-case name, and an empty name.

### 3.29 setPhase

**Definition**: `correctPhase(phaseRef, ph0 - phaseRef.proc.ph0, ph1 - phaseRef.proc.ph1)` (3.7), so that the resulting `proc.ph0` / `proc.ph1` are `ph0` / `ph1` (degrees).

**Rationale**: `correctPhase` is incremental, while the app's sliders give absolute angles.

**Test validation (TestProcessFid)**: resulting angles match within 1e-9 degrees and data equals the incremental call.

---

## 4. nmr.visualization — Visualization

### 4.1 plotSpectrum1D

**Purpose**: Render a 1D NMR spectrum with peak annotations.

**Design rationale**:
- ppm axis reversed (high→low: standard NMR convention)
- Peak annotation filtering: `PeakAnnotMaxN` (maximum displayed) and `PeakAnnotMinSpacing` (minimum spacing in ppm) for readability
- `'Parent'` option: draw into an existing axes object (App Designer compatible)
- `'Visible', 'off'`: headless mode for file-only output

**Test validation (TestVisualization)**:
- Output type test: axes handle returned
- Visible off test: no exception in headless environment
- Peak annotation test: annotation objects placed when `peaks` data is present

### 4.2 plotFid

**Purpose**: Render FID time-domain signal.

**Design rationale**: `'Part'` option (`'real'`/`'imag'`/`'both'`/`'abs'`) selects display component. Time axis in seconds.

**Test validation (TestVisualization)**:
- Output type test: axes handle returned
- Part option test: no exception for each mode

### 4.3 plotContour2D

**Purpose**: Contour plot with F2/F1 projections for a 2D NMR spectrum; supports drawing into App Designer UIAxes.

**Design rationale**:
- Contour levels: `Base * Factor^k`; the automatic base is eight times the median finite nonzero absolute value divided by 0.6745, with an eps fallback
- F2/F1 projections: 1D maximum projections shown on top and left edges
- Color schemes: `standard` (blue/red), `cbf` (Okabe-Ito), `publication` (black/gray)
- UIAxes fallback: clear and draw contours directly, omitting projections and interaction; labels and title follow the usual logic, and the ancestor figure is returned as the second output.

**Test validation (TestPlotContour2D)**:
- 2D synthetic data rendering test: no exception; axes returned
- Projection display test: projection axes present in figure

### 4.4 overlaySpectra

**Purpose**: Overlay multiple 1D spectra in a single plot.

**Design rationale**: Accepts an `nmrDataArray` (cell array of nmrData structs) and renders each spectrum in a distinct color. Used for inter-sample comparison.

**Test validation (TestVisualization)**:
- Multi-spectra rendering test: 2+ samples without exception

### 4.5 plotQNMR

**Purpose**: Render qNMR integration verification figure.

**Design rationale**: Highlights integration regions on the spectrum and displays reference/target integral areas. Requires `quant.regions`.

**Test validation (TestVisualization)**:
- Precondition test: error if `quant.regions` not set
- Normal render test: figure returned for integrated `nmrData`

### 4.6 exportFigure

**Purpose**: Export a figure/axes to a file (PNG/PDF/CSV).

**Design rationale**:
- `'Format'` option: `'png'`, `'pdf'`, `'csv'`; inferred from the extension by default, falling back to PNG
- `'DPI'` option: default 300 (publication quality)
- Uses `exportgraphics` for PNG and PDF

**Test validation (TestVisualization)**:
- PNG output test: temp file written, size > 0
- PDF output test: same

### 4.7 plotDOSY

**Purpose**: Render a 2D DOSY map from fitting results.

**Algorithm**:
For each ppm point $j$, draw a Gaussian stripe at position $D_j$:
$$\text{img}[i, j] = I_{0,j} \cdot \text{signalMask}_j \cdot \exp\!\left(-\frac{(\log_{10} D_i - \log_{10} D_j)^2}{2\sigma^2}\right)$$
where $i$ is the $\log_{10} D$ axis index and $\sigma$ = `SigmaLogD` (default `0.05` decades). Only masked points with finite positive D and positive I0 contribute. The map is divided by the 98th percentile of its positive pixels and clipped at 1. The final image is rendered with `imagesc`, with the X axis (`ppm`) reversed (`XDir='reverse'`) per NMR convention.

**Input**: `nmrData.dosy` (result of `fitDOSY` stored via `attachDosy`), `nmrData.spec.ppm`

**Name-Value options**:
| Option | Default | Description |
|---|---|---|
| `DRange` | auto | Positive D range `[lo, hi]` (m²/s), converted to $\log_{10} D$ internally |
| `nLogD` | 256 | Number of $\log_{10} D$ axis divisions |
| `SigmaLogD` | 0.05 | Gaussian width (decades) |
| `Parent` | — | Existing Axes handle |
| `Visible` | `'on'` | Figure visibility control |
| `Title` | auto | Plot title |
| `Colormap` | `'hot'` | Colormap name |

**Returns**: `[fig, ax]`

**Design rationale**: Pure visualization function. Reads `nmrData.dosy` set by `attachDosy`; makes no data modifications.

**Test validation (TestPlotDOSY)**:
- Return type: fig (Figure), ax (Axes, 2-output)
- `XDir == 'reverse'` (NMR convention)
- XLabel contains `'ppm'` (actual: `'\delta (ppm)'`); YLabel contains `'D'` (actual: `'D (m^2 s^{-1})'`)
- XLim reaches within 0.5 ppm of each end of the ppm range
- Custom title reflected
- `Parent` draws into existing Axes
- `DRange` custom range applied
- `nLogD` option: image height changes with different nLogD
- Error handling (6 types): non-struct; missing `dosy` field; missing `nmrData.dosy.D` subfield; all D values NaN; missing `spec.ppm`; size mismatch

---

## 5. nmr.ml — Multivariate Analysis

### 5.1 toTable

**Purpose**: Convert an nmrData array to an ML-compatible MATLAB table.

**Algorithm**:
1. Generate a common ppm grid: intersection of the ppm ranges across all samples by default, or the specified `PpmRange`
2. Linear interpolation: resample each spectrum onto the common grid via `interp1` (preserves resolution)
3. Construct table: rows = samples, feature columns = ppm grid points (`f0001`, `f0002`, …); `Vendor`, `Nucleus`, and `Source` metadata columns are added by default (`IncludeMeta=false` omits them)

**Difference from `buildFeatureMatrix`**: `toTable` preserves high resolution (for Classification Learner); `buildFeatureMatrix` performs low-dimensional binning (for PCA/PLS-DA).

**Test validation (TestToTable)**:
- Table structure test: row count = sample count; column name pattern
- ppm range test: values fall within the common range

### 5.2 buildFeatureMatrix

**Purpose**: Build a low-dimensional feature matrix via uniform binning + PQN normalization.

**Algorithm**:

**Binning**:
$$n_{\text{bins}} = \max(1, \text{round}(\text{ppm\_range} / \text{BinWidth}))$$
- Default BinWidth = 0.005 ppm; actual width = ppm range / number of bins
- BinMethod: `'sum'` (default), `'mean'`, `'max'`

**PQN normalization** (Dieterle et al., 2006):
1. Reference spectrum: column-wise median across all samples
2. For each sample $k$: compute $q_{kj} = X_{kj} / \text{ref}_j$ only where the reference exceeds 5% of its maximum; retain finite positive quotients
3. Normalization coefficient: $f_k = \text{median}(q_{k,:})$
4. $X_{\text{PQN}}(k,:) = X(k,:) / f_k$; leave a single sample or a row with no valid quotients unchanged

**Advantage**: Robust to dilution factors (more outlier-resistant than TSA)

**Alternative normalization**: `'tsa'` (total spectral area), `'max'` (maximum value), `'none'`

**Reference**: Dieterle, F. et al. (2006). *Anal. Chem.* 78, 4281–4290.

**Test validation (TestBuildFeatureMatrix, TestRunPCA)**:
- Bin count test: (ppm_hi - ppm_lo) / BinWidth = expected bin count
- PQN test: for two scaled samples, conditionally checks the mean of finite positive ratios in significant bins against 1 (AbsTol = 0.2)
- Exclusion region test: columns zero in specified ExcludeRegions

### 5.3 runPCA

**Purpose**: Apply Principal Component Analysis to an NMR feature table.

**Algorithm**:

**Scaling**:
| Option | Preprocessing | Use case |
|---|---|---|
| `'center'` (default) | $X_c = X - \bar{X}$ | Mean centering only. Dominated by large peaks |
| `'auto'` | $X_s = (X - \bar{X}) / \sigma$ | Unit variance scaling. Equal weight for all variables |
| `'none'` | none | For pre-processed data |

**Explained variance**:
$$\text{explained}_k = \frac{\lambda_k}{\sum \lambda} \times 100\%$$

- SVD-based (numerical stability). `'Algorithm', 'eig'` selects covariance-matrix eigendecomposition

**Test validation (TestRunPCA)**:
- Synthetic data: 2 groups (N=8, nFeat=100) separated by PC1
- Explained variance test: sum > 0 and ≤ 100 + $10^{-9}$
- Eigenvalue ordering test: non-increasing within tolerance (diff ≤ $10^{-10}$)
- Group separation test: PC1 scores flip sign between groups

### 5.4 runPLSDA

**Purpose**: PLS Discriminant Analysis (standard method in NMR metabolomics).

**Algorithm**:

**Dummy variable expansion**: labels → one-hot matrix $Y$ ($N \times C$)

**PLS regression**: `plsregress(X_scaled, Y, nComp)`
$$X = T P^T + E, \quad Y = U Q^T + F$$

**VIP scores** (Variable Importance in Projection):
$$\text{VIP}_j = \sqrt{p \cdot \frac{\sum_h \hat{w}_{jh}^2 S_h}{\sum_h S_h}}, \quad S_h=\sum_i YS_{ih}^2, \quad \hat{w}_{jh}=w_{jh}/\lVert W_{:h}\rVert_2$$
Here $YS$ denotes the Y scores and each column of $W$ is normalized.
$\text{VIP} > 1.0$: empirical threshold for discriminating variables (Wold, 1993)

**Cross-validation** (stratified k-fold):
- Maintains class proportions in each fold
- Confusion matrix: true labels (rows) × predicted (columns)
- Accuracy = $\text{tr}(\text{conf}) / N$

**Reference**: Barker, M. & Rayens, W. (2003). *J. Chemometrics* 17, 166–173.

**Test validation (TestRunPLSDA)**:
- Synthetic data: 2–3 classes (N=8–9, nFeat=100)
- VIP test: all VIP ≥ 0; the discriminating bins have a higher mean VIP than the background bins
- Explained variance test: each component > 0
- Cross-validation test: accuracy lies in [0, 1], and is at least 0.75 for well-separated data

### 5.5 attachMl

**Purpose**: Store ML analysis results in `nmrData.ml`.

**Design rationale**: `toTable` / `buildFeatureMatrix` / `runPCA` / `runPLSDA` are designed as pure functions. Only an explicit `attachMl` call stores results in `nmrData` (side-effect isolation). Supported fields (`label`, `features`, `pca_score`, `plsda_score`, `pred_class`) are overwrite-merged; other input fields are ignored. `ml.timestamp` is always updated.

**Test validation (TestAttachMl)**:
- Field assignment test: specified fields exist in `nmrData.ml`
- Timestamp test: timestamp updated on second call
- Merge test: existing fields are preserved

---

## 6. nmr.relax — Relaxation Analysis

### 6.1 fitRelaxation

**Purpose**: T1/T2 relaxation fitting (uses Curve Fitting Toolbox).

**Model equations**:

| Experiment type | Model | Parameters |
|---|---|---|
| T1_IR (Inversion Recovery) | $M(\tau) = M_0 (1 - c \cdot e^{-\tau/T_1})$ | $M_0$, $T_1$, $c$ (ideal: $c=2$) |
| T1_SR (Saturation Recovery) | $M(\tau) = M_0 (1 - e^{-\tau/T_1})$ | $M_0$, $T_1$ |
| T2_CPMG | $M(t) = M_0 \cdot e^{-t/T_2}$ | $M_0$, $T_2$ |
| T2_biexp (biexponential) | $M(t) = A_1 e^{-t/T_{2a}} + A_2 e^{-t/T_{2b}}$ | $A_1$, $A_2$, $T_{2a}$, $T_{2b}$ |

**Fitting implementation**:
- Nonlinear least squares via `fittype` + `fit` (Curve Fitting Toolbox)
- Automatic starting point estimation: model-appropriate initial values for $M_0$ and $T$
- 95% confidence intervals from `confint()`
- Robust weights: LAR / Bisquare selectable
- Multi-region: $M \times N$ matrix → independent fit per row

**Model selection (AIC/BIC)**:
- $\text{AIC} = N \ln(\text{RSS}/N) + 2K$
- $\text{BIC} = N \ln(\text{RSS}/N) + K \ln(N)$
- $K$: number of free parameters (T1_IR=3, T2_CPMG=2, T2_biexp=4)
- AIC/BIC are computed for all experiment types when fitting succeeds and RSS > 0; otherwise they are NaN. They support mono vs. biexp comparison
- BIC has a larger per-parameter penalty than AIC when $N > e^2$, equal when $N = e^2$, and smaller when $N < e^2$

**T2_biexp initial value strategy**:
1. Estimate $T_{2,\text{mono}}$ via log-linear regression
2. $T_{2a} = T_{2,\text{mono}} / 3$, $T_{2b} = T_{2,\text{mono}} \times 3$
3. $A_1 = A_2 = M_0 / 2$ (start from equal split)
4. Enforce $T_{2a} \leq T_{2b}$ in output (swap + amplitude exchange)

**Reference**: Levitt, M. H. (2008). *Spin Dynamics*, Ch. 11.

**Test validation (TestFitRelaxation)**:
- **Synthetic data generation**:
  - T1_IR: $M_0=100$, $T_1=1.2$ s, $c=2$, delays = [0.01, 0.05, 0.1, 0.2, 0.5, 1, 2, 5] s
  - T1_SR: $M_0=50$, $T_1=2.0$ s
  - T2_CPMG: $M_0=200$, $T_2=0.3$ s
  - T2_biexp: $A_1=60$, $A_2=40$, $T_{2a}=0.1$ s, $T_{2b}=1.5$ s, 10 delays from 0.01 to 10 s
- **Noise-free accuracy**: RelTol = 0.01 (1%), $R^2 > 0.999$ (mono), RelTol = 0.05 (5%) (biexp)
- **Noisy accuracy** (fixed seeds): RelTol = 0.05 (5%) (mono), RelTol = 0.15 (15%) with 2% noise (biexp)
- **Confidence interval test**: CI brackets the true value
- **Multi-region test**: 2 independent region fits
- **Input error tests**: size mismatch and unknown experiment name
- **T2_biexp-specific tests**: $T_{2a} < T_{2b}$ order guarantee; fractions sum to 1; new fields present
- **AIC/BIC tests**: aic/bic/nParams fields present for all experiment types; nParams value validation; model selection correctness (mono data → mono BIC lower; biexp data → biexp BIC lower)
- **Backward compatibility**: T2b/A2/fractions = NaN for mono models
- **Threshold rationale**: typical statistical error for nonlinear fit with 6–8 log-spaced points; relaxed to 15% for biexp due to 4 parameters

### 6.2 attachRelax

**Purpose**: Store `fitRelaxation` results in `nmrData.relax`.

**Design rationale**: `fitRelaxation` is a pure function. Only an explicit `attachRelax` call writes to `nmrData`. Different experiment types (T1_IR + T2_CPMG, etc.) can be accumulated as struct arrays.

**Test validation (TestAttachRelax)**:
- Storage test: `nmrData.relax` field present
- Accumulation test: 2 results stored sequentially → `numel == 2`

### 6.3 plotRelaxation

**Purpose**: Render relaxation fitting results.

**Design rationale**: Measured data (points) and fitted curve (line). For successful single-component fits, the title shows $T$ and its 95% CI. For T2_biexp, shows component decomposition (component a: dashed green, component b: dashed orange, sum: solid red). Title shows $T_{2a}$/$T_{2b}$ and fraction (%) for each component.

**Test validation (TestFitRelaxation)**:
- Output type test: figure handle returned
- Content test: data points + curve inside axes
- T2_biexp: 4 or more lines (observed + component a + component b + sum)

---

### 6.4 computeDosyB

**Purpose**: Compute the Stejskal-Tanner b-factor from DOSY parameters in `nmrData`.

**Algorithm**:
$$b(k) = (\gamma \delta g_k)^2 \left(\Delta - \frac{\delta}{3}\right)$$

| Variable | Source | Unit |
|---|---|---|
| $\gamma$ | `params.nucleus` → `nmr.util.nucleusTable.get()` `gamma_rel × 2.6752218744e8` | rad/s/T |
| $\delta$ | `params.dosy_delta` | s |
| $\Delta$ | `params.dosy_Delta` | s |
| $g_k$ | `raw.grad(k)` | T/m |

If the nucleus is not in `nucleusTable`, falls back to ¹H $\gamma$ with a warning.

**Numerical precision**: Typical b values are $10^8$–$10^{11}$ s/m². Inside `fitDOSY`, scaling $b_s = b \times 10^{-10}$ normalizes the numerical range ($D_s = D \times 10^{10}$ so $D_s \approx O(1)$).

**Test validation (TestComputeDosyB)**:
- Missing required fields (raw.grad, dosy_delta, dosy_Delta) raise errors
- Output shape: `[nGrad × 1]`; non-decreasing for the tested ascending positive gradients
- Numerical accuracy: theoretical value matches for known parameters ($\gamma=2.6752e8$, $\delta=0.002$, $\Delta=0.1$, $g=[0.3]$)
- $\delta$ scaling ratio: exact verification of $b_2/b = 4(\Delta - 2\delta/3)/(\Delta - \delta/3)$ when $\delta_2 = 2\delta$
- `inputParser` with `CaseSensitive = true` treats `dosy_delta` and `dosy_Delta` as distinct arguments

---

### 6.5 fitDOSY

**Purpose**: Estimate diffusion coefficient D per ppm point using a Stejskal-Tanner monoexponential model.

**Algorithm**:
For each ppm point $i$:
$$I_i(b) = I_{0,i} \cdot e^{-b D_i}$$

Fit via nonlinear least squares (Curve Fitting Toolbox `fit()`). b scaling ($b_s = b \times 10^{-10}$) normalizes the numerical range to $O(1)$.

**SNR filtering**:
- Compute `peakAmp = abs(specMatrix(i,1))`
- `peakAmp == 0` → unconditional skip (signal absent)
- `noiseLevel > 0 && SNR < MinSNR` → skip (low SNR)
- Skipped points: `D(i) = NaN`, `converged(i) = false`, `signalMask(i) = false`

**Output (`result` struct)**:

| Field | Type | Contents |
|---|---|---|
| `.D` | `[nPts × 1]` double | Diffusion coefficient (m²/s); NaN for skipped points |
| `.D_ci` | `[nPts × 2]` double | 95% confidence interval; NaN for skipped points |
| `.I0` | `[nPts × 1]` double | Extrapolated intensity at b=0 |
| `.r_squared` | `[nPts × 1]` double | Coefficient of determination R² |
| `.converged` | `[nPts × 1]` logical | `fit` and `confint` completed without an exception |
| `.signalMask` | `[nPts × 1]` logical | SNR ≥ MinSNR and signal ≠ 0 |
| `.method` | char | `'mono_exp'` |
| `.bValues` | `[nGrad × 1]` double | Input b-factors |

**Curve Fitting Toolbox required**: raises `nmr:relax:fitDOSY:noToolbox` when license is absent.

**Test validation (TestFitDOSY)**:
- Input validation (b < 0, column count mismatch, complex specMatrix)
- Output field structure (all fields present, sizes, types, values)
- Noise-free accuracy: true D recovered within 5% (SNR = ∞)
- Noisy accuracy: 1% noise, within 10%; a separate 0.5% noise test checks that the 95% CI brackets the true value
- SNR filter: all-zero spectrum → signalMask all false; MinSNR=0 → non-zero points fit
- Multiple peaks: D=1e-9 and 5e-10 separated (using `generateSyntheticDosyData`)
- Options: MinSNR/MaxIter stored in fitOptions, verified

---

### 6.6 attachDosy

**Purpose**: Store `fitDOSY` results in `nmrData.dosy`.

**Design rationale**: `fitDOSY` itself is a pure function (does not modify `nmrData`). Only `attachDosy` writes to `nmrData`. Appends operation/params/timestamp to `proc.history`.

**Test validation (TestAttachDosy)**:
- Input validation: non-struct nmrData; result missing `.D` field; non-struct result
- `nmrData.dosy` field assignment and value match (D, bValues, method)
- `proc.history` append (operation = `'attachDosy'`); timestamp and params.method verified
- `proc.history.params.nFitted` equals `sum(signalMask)`
- `proc.history.params.nConverged` equals `sum(converged)`
- Append to existing history (not overwrite)
- Immutability of input nmrData (function returns a copy)

---

## 7. nmr.util — Utilities

### 7.1 calcAxes

**Purpose**: (Re-)compute ppm/Hz axes from params. Idempotent.

**Algorithm**:
$$\text{hz} = \text{linspace}(\text{sw}/2, -\text{sw}/2, N)$$
$$\text{ppm} = \text{hz} / \text{bf} + \text{ref\_ppm}$$

Called internally by `setReference` after a `ref_ppm` change. Idempotency guaranteed (repeated calls produce the same result).

**Test validation (TestCalcAxes)**:
- Idempotency test: calling twice yields identical result
- Post-ref_ppm change test: axis shifts correctly

### 7.2 detectVendor

**Purpose**: Automatically determine the vendor from file/folder structure.

**Detection logic**:
| Condition | Vendor |
|---|---|
| Folder containing `procpar` + `fid` (extension optional) | Varian |
| Folder containing `acqus` (after Varian check) | Bruker |
| `.jdf` file | JEOL |
| `.jdx` / `.dx` / `.jcamp` file | JCAMP-DX |
| `.nmrML` extension | nmrML |
| None of the above | `''` (unknown) |

**Test validation (TestDetectVendor)**:
- Per-vendor detection tests
- Extension tests: `.jdx`, `.dx`, `.jcamp`, `.nmrML`
- Unknown path test: returns empty string

### 7.3 isVerified2D

**Purpose**: Utility for the App GUI to match a 2D experiment type against a fixed list. Used for gray-out control in the App Designer GUI.

**Signature**: `tf = nmr.util.isVerified2D(nmrData)`

**Decision logic**:

1. `nmrData.raw.dim ~= 2` → `false` (1D data always excluded)
2. `nmrData.info.experiment` field undefined or empty → `false` (fail-safe principle)
3. Normalize `info.experiment` via `lower()` + `strtrim()`, then match against the fixed list:

| Pattern (normalized) | Experiments | Result |
|---|---|---|
| `cosy`, `cosyqf`, `gcosy` | COSY family | `true` |
| `hsqc`, `hsqcetgp`, `ghsqc`, `dept-hsqc` | HSQC family | `true` |
| `hmbc`, `hmbcgplpndqf`, `ghmbc` | HMBC family | `true` |
| `noesy`, `noesyphsw`, `roesy`, `roesyphpr`, etc. | Unverified/unknown | `false` |

**Interpretation**: The fixed list does not establish validation across all vendors. Consult `compatibility_matrix.md` for vendor-specific status.

**Design rationale**: 
- Placed in `src/+nmr/+util/` as an independently testable function, called by the app
- Extracting inline conditions into a function keeps App callbacks thin
- Fail-safe principle (unknown → conservative `false`) prevents unverified features from being enabled on data with missing fields

**Test validation (TestIsVerified2D)**:
- 1D data always returns `false`
- Missing field → `false` (dim missing / info missing / experiment missing / empty string)
- COSY family all patterns (`cosy`, `cosyqf`, `gcosy`) → `true`; `dqfcosy` → `false`
- HSQC family all patterns (`hsqc`, `hsqcetgp`, `ghsqc`, `dept-hsqc`) → `true`
- HMBC family all patterns (`hmbc`, `hmbcgplpndqf`, `ghmbc`) → `true`
- Case normalization (`COSY` / `HSQCETGP` / `HMBC` → `true`)
- Whitespace normalization (`'  cosy  '` → `true`)
- Unverified types (`noesy`, `noesyphsw`, `roesy`, `roesyphpr`, `tocsy`, `dosy`, `unknown_exp`) → `false`
- MATLAB `string` type input accepted
- Non-struct input (defensive) → `false`

### 7.4 log

**Purpose**: Unified logging output for the entire pipeline (static class).

**Design rationale**: Implements the convention that direct `fprintf` calls are forbidden. Timestamped messages with `sprintf`-style format support.

| Method | Example output |
|---|---|
| `log.info(msg, ...)` | `[14:30:05][INFO] Processing completed` |
| `log.warn(msg, ...)` | `[14:30:05][WARN] Missing value` |
| `log.err(msg, ...)` | `[14:30:05][ERROR] API call failed` |
| `log.debug(msg, ...)` | `[14:30:05][DEBUG] acqus parsed` (only when `NMR_LOG_VERBOSE=1`) |
| `log.print(msg, ...)` | No timestamp (for tables/summaries) |
| `log.progress(i,n,label)` | `[####------] 36% ( 4/11) items` |

**Test validation**: `TestPrintMeta` checks output from `printMeta`, which uses `log.print`.

### 7.5 printMeta

**Purpose**: Print `nmrData` metadata summary to the console.

**Design rationale**: Equivalent to `nmrglue.print_header()`. Used immediately after `loadXxx` to view vendor, nucleus, frequency, solvent, point count, dimension, and processing status at a glance.

**Test validation (TestPrintMeta)**:
- Output test: completes without exception
- Required info test: vendor, nucleus, bf present in output

### 7.6 nucleusTable

**Purpose**: Nucleus constants table (static class).

**Provided data (IUPAC 2001)**:
- Relative gyromagnetic ratio to ¹H (for bf estimation)
- ppm range (for sanity checks)

| Method | Purpose |
|---|---|
| `get(nuc)` | Retrieve nucleus info struct |
| `inferBf(nuc, bf1H)` | Estimate bf for nucleus from ¹H frequency |
| `isKnown(nuc)` | Check if nucleus is in table |

**Test validation (TestNucleusTable)**:
- Registered nucleus test: ¹H, ¹³C, ¹⁹F, ³¹P, etc. are `isKnown`
- bf estimation test: `inferBf('13C', 600)` is between 140 and 160 MHz
- ppm range test: plausible and excessive ¹H ranges

---

## 8. nmr.pipeline — Orchestration

### 8.1 makeRunDir

**Purpose**: Create a timestamped run directory.

**Algorithm**:
```
runDir = result/runs/<YYYYMMDD_HHMMSS>[_<Prefix>]/
```

`'BaseDir'` option redirects to `result/batch/` or another directory. Implements the convention that direct `mkdir` calls are forbidden.

**Test validation (TestMakeRunDir)**:
- Directory creation test: returned path exists on disk
- Prefix test: suffix is appended correctly
- BaseDir test: alternative base directory is used

### 8.2 runReproduction

**Purpose**: Full-pipeline automated validation of the reproduction matrix (Bruker/Varian/JEOL × ¹H/¹³C/2D).

**Algorithm**:
1. Use the 10 datasets defined in the function; skip missing or unsuitable data.
2. For 1D: load → window → zero-fill → FFT → phase → baseline → SNR → peak picking. For 2D: load → window → 2D FFT. JEOL carrier-relative data may also be calibrated.
3. Check 1D SNR minimum, ppm coverage, peak count and conditional Rutin anchors; check 2D signal, axis coverage and COSY diagonal or HSQC regions.

**Test validation (TestReproduction)**:
- Checks report structure, statuses and headless output; individual real-data tests skip when their data is missing or unsuitable.

---

## 9. Appendix

### 9.1 Tolerance Reference Table

| Domain | Item | Tolerance | Rationale |
|---|---|---|---|
| FFT | Peak center (ppm) | AbsTol 0.05 | Approximately 5 FFT bins in the test |
| FFT | Round-trip (FFT→iFFT), real part | AbsTol $10^{-9}$ | Floating-point rounding |
| Phase | Deterministic inverse phase | AbsTol $10^{-10}$ | Floating-point rounding |
| Phase | negative_fraction | < 0.05 | Quality criterion |
| Baseline | Baseline RMS reduction | before > after | Qualitative improvement |
| Peak fit | Center (ppm) | AbsTol 0.02 | FFT bin constraint |
| Peak fit | FWHM | RelTol 10% | Discretization error |
| Peak fit | T2* | RelTol 10% | Propagated from FWHM |
| Peak fit | R² | > 0.99 | Clean data |
| Peak fit | Overlapping peaks | RelTol 15–20% | Peak coupling effects |
| Integration | Simpson vs Trapz | < 1% difference | Smooth peaks |
| Integration | Parabola analytical value | Simpson error ≤ trapz error + $10^{-10}$ | Comparison against 1/12 |
| SNR | Synthetic peak estimation | ±50% | Finite-sample noise statistics |
| T2* (FID) | Clean synthetic | ±20% | Log-fit systematic error |
| T2* (FID) | Multi-peak | > 0.5 and < 2 times dominant T2* | Dominant-peak approximation |
| Relaxation | T-value (noise-free) | RelTol 1% | Nonlinear fit |
| Relaxation | T-value (1% noise) | RelTol 5% | Statistical error |
| Relaxation | R² | > 0.999 | Noise-free |
| PCA | Eigenvalue ordering | diff ≤ $10^{-10}$ | Descending within tolerance |
| PCA | Explained variance total | ≤ 100 + $10^{-9}$ | Floating point |
| 2D FFT | Peak position | 1.5 × bin_size | Bin scatter |
| qNMR | d1/T1 safe | ≥ 7 | Saturation < 0.1% (Ernst) |
| qNMR | S/N safe | ≥ 200 | Tool guideline |

### 9.2 Synthetic Data Templates

**1D single-peak FID** (TestHelpers.makeSyntheticSpectrum):
```matlab
bf = 400;  sw = 4000;  N = 1024;
dt = 1 / sw;  t = (0:N-1)' * dt;
f0 = 200;  T2 = 0.1;  amp = 1.0;
fid = amp * exp(2i * pi * f0 * t) .* exp(-t / T2);
```

**1D multi-peak FID** (TestFitPeaks):
```matlab
freqs = [100, 112];  T2s = [0.03, 0.03];  amps = [1.0, 0.8];
fid = zeros(size(t));
for k = 1:numel(freqs)
    fid = fid + amps(k) * exp(2i*pi*freqs(k)*t) .* exp(-t/T2s(k));
end
```

**2D States-encoded FID** (TestDoFFT2D):
```matlab
nF2 = 128;  nF1 = 32;  swF1 = 500;  swF2 = 1000;
% F2: exp(2πi·f2·tF2) · exp(-tF2·decay)
% F1: odd cols = cos(2π·f1·t1), even cols = sin(2π·f1·t1)
```

**Relaxation data** (TestFitRelaxation):
```matlab
% T1_IR: M0*(1 - c*exp(-tau/T1)), c=2, delays=[0.01 0.05 0.1 0.2 0.5 1 2 5]s
% T2_CPMG: M0*exp(-t/T2), delays=[0.01..1]s
% Noise: sigma = 0.01*M0, rng(42) fixed seed
```

**Noise model**:
```matlab
rng(42);  % fixed seed for reproducibility
noise = sigma * (randn(N, 1) + 1i * randn(N, 1));
```

### 9.3 References

| Key | Full citation |
|---|---|
| Chen 2002 | Chen, L. et al. *J. Magn. Reson.* **158**, 164–168 (2002). Entropy-based phase correction. |
| Eilers 2005 | Eilers, P. H. C. & Boelens, H. F. M. *Baseline Estimation by Asymmetric Least Squares Smoothing* (2005). |
| Ryan 1988 | Ryan, C. G. et al. *Nucl. Instr. Meth. B* **34**, 396–402 (1988). SNIP algorithm. |
| Dieterle 2006 | Dieterle, F. et al. *Anal. Chem.* **78**, 4281–4290 (2006). PQN normalization. |
| Barker 2003 | Barker, M. & Rayens, W. *J. Chemometrics* **17**, 166–173 (2003). PLS-DA classification. |
| Wold 1993 | Wold, S. *Chemometr. Intell. Lab. Syst.* **20**, 195–201 (1993). VIP scores. |
| Friebolin 2011 | Friebolin, H. *Basic One- and Two-Dimensional NMR Spectroscopy*, 5th ed. (2011). |
| Claridge 2016 | Claridge, T. D. W. *High-Resolution NMR Techniques in Organic Chemistry*, 3rd ed. (2016). |
| Ernst 1987 | Ernst, R. R. et al. *Principles of Nuclear Magnetic Resonance in One and Two Dimensions* (1987). |
| Levitt 2008 | Levitt, M. H. *Spin Dynamics*, 2nd ed. (2008). |
| Diehl 2007 | Diehl, B. W. K., Malz, F. & Holzgrabe, U. *Spectroscopy Europe* **19**(5) (2007). Quantitative NMR spectroscopy in the quality evaluation of active pharmaceutical ingredients and excipients. |
| GUM 2008 | JCGM 100:2008 *Evaluation of measurement data — Guide to the expression of uncertainty in measurement*. |
| Davies 1993 | Davies, A. N. & Lampen, P. *Appl. Spectrosc.* **47**, 1093–1099 (1993). JCAMP-DX NMR extension. |
| IUPAC 2001 | Harris, R. K. et al. *Pure Appl. Chem.* **73**, 1795–1818 (2001). NMR nomenclature. |
