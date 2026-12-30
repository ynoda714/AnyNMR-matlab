[← README](../README.md) | 🇯🇵 [日本語](ja/quickstart.ja.md)

# Quick Start Guide — AnyNMR

> Version: v2.0.0 / Updated: 2026-12-29

---

## Prerequisites

| Item | Details |
|---|---|
| MATLAB | R2026b |
| Toolboxes | Signal Processing Toolbox, Curve Fitting Toolbox, Statistics and Machine Learning Toolbox |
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
NMR_DATA_PATH         = 'path/to/your/data';  % '' = configured path or dialog
NMR_WINDOW            = 'em';    % 'em' | 'gm' | 'sine' | 'matched' | 'none'
NMR_LINE_BROAD        = 0.3;     % LB (Hz)
NMR_AUTO_PHASE        = true;    % Auto phase correction
NMR_INTERACTIVE_PHASE = false;   % true = opens slider UI
NMR_BASELINE          = 'none';  % 'none' | 'snip' | 'als' | 'poly'
NMR_PEAK_PICKING      = true;    % Peak detection
```

| Variable | Description | Default |
|---|---|---|
| `NMR_DATA_PATH` | Path to the data. `''` uses the configured path; if that is also empty, a dialog opens (choose a `.jdf` file or a folder) | `''` |
| `NMR_WINDOW` | Window function type | `'em'` |
| `NMR_LINE_BROAD` | EM / GM line broadening (Hz) | `0.3` |
| `NMR_AUTO_PHASE` | Auto phase correction | `true` |
| `NMR_INTERACTIVE_PHASE` | `true` opens slider UI | `false` |
| `NMR_BASELINE` | Baseline correction method | `'none'` |
| `NMR_PEAK_PICKING` | Enable peak detection | `true` |

> Advanced settings (matched filter parameters, etc.) are in `config/settings.json`.
> Copy `config/settings.example.json` and edit as needed.

**Step 2. Run each section of main_nmr.m with Run Section**

Place your cursor inside each section in the MATLAB Editor and press Ctrl+Enter.

**Step 3. Check artifacts**

```
result/runs/<YYYYMMDD_HHMMSS>/
  ├─ spectrum.png          ← 1D spectrum image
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

% 2D FFT (uses the loaded fnmode_f1)
nmrData = nmr.processing.doFFT2D(nmrData);

% Contour plot
nmr.visualization.plotContour2D(nmrData);
```

---

## qNMR Quantification

```matlab
% After 1D processing, with no existing integration regions in nmrData:

% Specify integration regions (ppm range)
nmrData = nmr.processing.integrate(nmrData, [3.3 3.5; 7.2 7.6]);

% Compute purity (replace example regions and values with measured data)
ref = struct('region_idx',1, 'nH',6, 'mw',94.13, 'purity',0.999, 'mass_mg',5.23, 'name','DMSO2');
tgt = struct('region_idx',2, 'nH',1, 'mw',610.52, 'mass_mg',3.08, 'name','Rutin');
nmrData = nmr.processing.quantify(nmrData, ref, tgt);

% Validate qNMR conditions
nmrData = nmr.processing.validateQuant(nmrData, 'd1', 5.0, 't1max', 0.8);
```

---

## Automation levels

How much you need to configure depends on the experiment.

| Level | Meaning | Examples |
|---|---|---|
| 🟢 **Auto** | Defaults work | Standard ¹H (zg / zg30) |
| 🟡 **Preset** | One `applyPreset` call | Water suppression, ¹³C, ¹⁹F, 2D |
| 🔵 **Manual** | Parameters that depend on your data | Integration regions, qNMR, referencing |

```matlab
nmrData = nmr.io.loadBruker("path/to/bruker/1");
nmrData = nmr.processing.applyPreset(nmrData, 'water_suppressed_1H');
nmr.visualization.plotSpectrum1D(nmrData, 'YLimFraction', 0.1);
```

Settings of each preset → [preset catalog](preset_catalog.md)

---

## Batch conversion

```matlab
addpath(genpath("src"));

fidDirs = dir("path/to/archive/**/*.fid");      % all Varian .fid folders
outDir  = nmr.pipeline.makeRunDir('Prefix', 'batch');
for k = 1:numel(fidDirs)
    nmrData = nmr.io.loadVarian(fullfile(fidDirs(k).folder, fidDirs(k).name));
    nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.5);
    nmrData = nmr.processing.doFFT(nmrData);
    nmrData = nmr.processing.autoPhase(nmrData);
    nmr.io.exportJson(nmrData, fullfile(outDir, sprintf('sample_%03d.json', k)));
end
```

---

## Feature table and PCA

```matlab
addpath(genpath("src"));

dirs = ["path/to/sample_A/1", "path/to/sample_B/1", "path/to/sample_C/1"];
dataArr = cell(size(dirs));
for k = 1:numel(dirs)
    d = nmr.io.loadAuto(dirs(k));
    d = nmr.processing.applyWindow(d, 'em');
    d = nmr.processing.doFFT(d);
    d = nmr.processing.autoPhase(d);
    dataArr{k} = nmr.processing.correctBaseline(d);
end

T      = nmr.ml.buildFeatureMatrix([dataArr{:}]);   % uniform binning + PQN
result = nmr.ml.runPCA(T);                          % result.score, result.coeff, result.explained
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

Examples (values depend on the data):

```
[HH:MM:SS][INFO] Varian data loaded: /path/to/sample.fid (32768 pts x 1 blocks, 1H, 400.0 MHz, dim=1)
[HH:MM:SS][INFO] doFFT: FFT applied (32768 pts)
[HH:MM:SS][WARN] acqus: DTYPA not found; defaulting to int32 (DTYPA=0). Float64 instruments may produce garbled FID.
```

An unknown format passed to `nmr.io.loadAuto` raises an error rather than producing a log message. A missing or nonpositive Bruker GRPDLY is set to zero without a warning.
