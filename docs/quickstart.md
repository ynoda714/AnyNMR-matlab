# Quick Start Guide — AnyNMR

> Version: v1.0.0 / Updated: 2026-04-17

---

## Prerequisites

| Item | Details |
|---|---|
| MATLAB | R2025b or later |
| Toolboxes | Signal Processing Toolbox, Curve Fitting Toolbox |
| `config/settings.json` | Optional. Can be overridden in Section 1 of `main_nmr.m`; not required on first run |
| NMR data | JEOL (.jdf) / Bruker (fid+acqus) / Varian (.fid folder) |

### Using with MATLAB Online

Click the "Open in MATLAB Online" badge in the README to clone the repository to MATLAB Drive.
Upload your NMR data to MATLAB Drive, then run the analysis.

---

## Execution Modes

```
main_nmr.m
  ├─ Section 1: Setup         ← Quick Settings for immediate use; overrides config
  ├─ Section 2: Load Data     ← Vendor auto-detection → nmrData (dialog-box support)
  ├─ Section 3: Processing    ← Window function, FFT, phase correction (interactive UI), baseline
  ├─ Section 4: Visualization ← Spectrum plot + diagnostic messages + peak table
  └─ Section 5: Export        ← Save artifacts
```

> Reproduction validation is in `scripts/run_reproduction.m` (separate from `main_nmr.m`).

> ⚠️ Use **Run Section (Ctrl+Enter)**, not "Run" (F5).  
> Pressing F5 evaluates all sections at once.

---

## Steps

**Step 1. Edit Section 1 "Quick Settings" in `main_nmr.m`**

You do not need to edit `config/settings.json`. Change the parameter lines directly in Section 1:

```matlab
%% Section 1: Setup
% =========================================================
%  Quick Settings — Edit here then Run Section (Ctrl+Enter)
% =========================================================
NMR_DATA_PATH         = 'path/to/your/data';  % '' = folder-select dialog
NMR_WINDOW            = 'em';    % 'em' | 'gm' | 'sine' | 'matched' | 'none'
NMR_LINE_BROAD        = 0.3;     % LB (Hz)
NMR_AUTO_PHASE        = true;    % Auto phase correction
NMR_INTERACTIVE_PHASE = false;   % true = opens slider UI (R2025a+)
NMR_BASELINE          = 'none';  % 'none' | 'snip' | 'als' | 'poly'
NMR_PEAK_PICKING      = true;    % Peak detection
```

| Variable | Description | Default |
|---|---|---|
| `NMR_DATA_PATH` | Path to data folder. `''` opens a folder dialog | `''` |
| `NMR_WINDOW` | Window function type | `'em'` |
| `NMR_LINE_BROAD` | EM / GM line broadening (Hz) | `0.3` |
| `NMR_AUTO_PHASE` | Auto phase correction | `true` |
| `NMR_INTERACTIVE_PHASE` | `true` opens slider UI (R2025a+) | `false` |
| `NMR_BASELINE` | Baseline correction method | `'none'` |
| `NMR_PEAK_PICKING` | Enable peak detection | `true` |

> Advanced settings (matched filter parameters, etc.) are in `config/settings.json`.
> Copy `config/settings.example.json` and edit as needed.

**Step 2. Run each section of main_nmr.m with Run Section**

Place your cursor inside each section in the MATLAB Editor and press Ctrl+Enter.

**Step 3. Check artifacts**

```
result/runs/<YYYYMMDD_HHMMSS>/
  ├─ spectrum_1d.png       ← 1D spectrum image
  ├─ fid_plot.png          ← FID plot
  ├─ nmrData.mat           ← Processed struct
  └─ run_meta.json         ← Run metadata
```

---

## Direct Parser Use

```matlab
addpath(genpath("src"));

% Varian
nmrData = nmr.io.loadVarian("path/to/sample.fid");

% Bruker
nmrData = nmr.io.loadBruker("path/to/bruker/1");

% JEOL
nmrData = nmr.io.loadJeol("path/to/sample.jdf");
```

---

## Using Individual Processing Functions

```matlab
addpath(genpath("src"));
nmrData = nmr.io.loadVarian("path/to/sample.fid");

% Window → zero-fill → FFT
nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.5);
nmrData = nmr.processing.zeroFill(nmrData, 'factor', 2);
nmrData = nmr.processing.doFFT(nmrData);

% Auto phase → baseline correction
nmrData = nmr.processing.autoPhase(nmrData);
nmrData = nmr.processing.correctBaseline(nmrData, 'degree', 3);

% Peak detection
nmrData = nmr.processing.pickPeaks(nmrData);
disp(nmrData.peaks.ppm);

% Chemical shift reference
nmrData = nmr.processing.setReference(nmrData, 0.0, 'peakPpm', 0.12);

% SNR estimation (diagnostic)
nmrData = nmr.processing.estimateSNR(nmrData);
fprintf('SNR = %.1f\n', nmrData.proc.snr);
```

---

## 2D Processing

```matlab
addpath(genpath("src"));

% Load 2D data
nmrData = nmr.io.loadBruker("path/to/bruker/2d_exp");

% 2D FFT (States/TPPI/QF/Echo-AntiEcho auto-detected)
nmrData = nmr.processing.doFFT2D(nmrData);

% Contour plot
nmr.visualization.plotContour2D(nmrData);
```

---

## qNMR Quantification

```matlab
% After 1D processing, with nmrData in hand:

% Specify integration regions (ppm range)
nmrData = nmr.processing.integrate(nmrData, [3.3 3.5; 7.2 7.6]);

% Compute quantification
ref = struct('regionIdx',1, 'purity',0.99, 'mw',194.18, 'protons',3, 'knownConc_mM',5.0);
tgt = struct('regionIdx',2, 'mw',610.52, 'protons',2);
nmrData = nmr.processing.quantify(nmrData, ref, tgt);

% Validate qNMR conditions
nmrData = nmr.processing.validateQuant(nmrData, 'd1', 5.0, 't1max', 0.8);
```

---

## Batch Validation

```matlab
addpath(genpath('src')); addpath('tests/batch');

% Process all entries with status=pending
run_batch_validation();

% Dry-run for specific IDs
run_batch_validation('ids', {'V001','B001','J001'}, 'dry_run', true);

% Filter by vendor and nucleus
run_batch_validation('filter_vendor', 'Bruker', 'filter_nucleus', '1H');

% Regression check after logic changes — re-run all entries (ignores status)
run_batch_validation('force_rerun', true);

% Re-run entries with a specific status (e.g., re-validate entries that passed the first time)
run_batch_validation('filter_status', 'pass');
run_batch_validation('filter_status', 'done');
```

> **Note**: `run_batch_validation()` defaults to `filter_status='pending'`.
> After the first run all entries move to `pass`/`warn`/`fail`, so subsequent runs must
> either pass `force_rerun=true` or an explicit `filter_status`.

Output goes to `result/batch/<YYYYMMDD_HHMMSS>/`:

```
result/batch/<timestamp>/
  ├─ batch_report.json   ← pass/warn/fail and SNR per entry
  ├─ <dataset_id>/
  │    └─ spectrum_1d.png   ← visualization (when save_png=true)
  └─ failures/
       └─ <id>_error.txt    ← diagnostic log for failures
```

**Registry file**: `data/list/dataset_registry.csv` (551 entries)

```
dataset_id, vendor, instrument, software_version, nucleus, experiment, dim, source_dataset, rel_path, status, notes
V001, Varian, ...
B001–B006, Bruker TopSpin 2.1 (MTBLS1), ...
J001–J002, JEOL ECZ400S (Rutin), ...
XU001–XU120, Bruker TopSpin 3.2 (Xu et al. 1D, 118 entries), ...
```

---

## Troubleshooting (FAQ)

**Q: Path error**  
A: Open `main_nmr.m` first, then run. Confirm that the project root is the MATLAB current folder.

**Q: "File not found"**  
A: For Varian, specify the `.fid` **folder** — not a file. Confirm `fid` and `procpar` are inside it.

**Q: Distorted / incorrectly phased spectrum**  
A: Adjust the LB parameter, or run manual phase correction. For Bruker data, confirm GRPDLY is read correctly.

**Q: Cannot find artifacts**  
A: Check the latest timestamp folder under `result/runs/`.

---

## Log Output Format

```
[HH:MM:SS][INFO]  Loaded Varian data: /path/to/sample.fid (32768 pts)
[HH:MM:SS][INFO]  FFT completed, spectrum range: 12.5 to -2.5 ppm
[HH:MM:SS][WARN]  GRPDLY not found in acqus, using default
[HH:MM:SS][ERROR] Unsupported file format: /path/to/unknown
```
