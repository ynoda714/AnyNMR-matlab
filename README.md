# AnyNMR

🇯🇵 [日本語はこちら](docs/ja/README.ja.md)

**Open Bruker, Varian and JEOL NMR data in MATLAB.**

[![Open in MATLAB Online](https://www.mathworks.com/images/responsive/global/open-in-matlab-online.svg)](https://matlab.mathworks.com/open/github/v1?repo=ynoda714/AnyNMR-matlab&file=main_nmr.m)

> *A personal side project, not affiliated with MathWorks. Please verify the results yourself.*

![NMR Analyzer App](docs/assets/app_gui.png)

## What this is

AnyNMR reads raw NMR data, converts it into one MATLAB structure (`nmrData`), and processes it from FFT to peaks, quantification and multivariate analysis.

- **One workflow for several vendors.** The processing functions are the same whichever instrument recorded the data, including old archives.
- **It starts from the FID.** For Bruker, Varian and JEOL data, spectra processed by vendor software are not read; FFT and the later steps are run again here.
- **Validated on more than 365 real datasets**, with differences by vendor, nucleus and experiment (see below).
- **Tested on R2026b** (Windows desktop).

It is meant for researchers and students who use MATLAB, and for shared instrument facilities with data from more than one vendor.

## What is supported

| Format | 1D | 2D | Notes |
|---|:---:|:---:|---|
| Bruker (`fid` / `ser` + `acqus`) | ✅ | ✅ | TopSpin and XWIN-NMR |
| Varian / Agilent (`.fid` folder) | ✅ | ✅ | |
| JEOL Delta (`.jdf`) | ✅ | ✅ | Fewer 2D experiment types verified |
| JCAMP-DX (`.jdx`, `.dx`) | ⚠️ | — | Verified with specification test files only |
| nmrML (`.nmrML`) | ⚠️ | — | Verified with specification test files only |

✅ verified with real data / ⚠️ not verified with instrument output / — not supported

Nuclei, experiment types, processing features and open items are listed in the [compatibility matrix](docs/compatibility_matrix.md).

## Requirements

| Item | Desktop | MATLAB Online |
|---|---|---|
| MATLAB | R2026b | R2026b |
| Signal Processing Toolbox | Peak picking | Same |
| Curve Fitting Toolbox | Peak, relaxation and DOSY fitting | Same |
| Statistics and Machine Learning Toolbox | PCA, PLS-DA | Same |

Older releases may be able to start the tool, but they are not tested.

## Getting started

Small synthetic datasets (1D and COSY) are included in `data/sample/`, so no data of your own is needed for a first try.

### MATLAB Online

1. Click **Open in MATLAB Online** above. It opens a copy of this repository.
2. Run the app or the code below.

### Desktop

1. Clone the repository: `git clone https://github.com/ynoda714/AnyNMR-matlab.git`
2. In MATLAB, make the repository root the current folder.
3. Run the app or the code below.

### App

```matlab
addpath(genpath("src"));
nmr.app.NmrAnalyzerApp
```

In the app, load the folder `data/sample/bruker_1h/1`, then work through the tabs from left to right.

### Code

```matlab
addpath(genpath("src"));

% 1D
nmrData = nmr.io.loadAuto("data/sample/bruker_1h/1");
nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.3);
nmrData = nmr.processing.zeroFill(nmrData, 'factor', 2);
nmrData = nmr.processing.doFFT(nmrData);
nmrData = nmr.processing.autoPhase(nmrData);
nmrData = nmr.processing.correctBaseline(nmrData);
nmrData = nmr.processing.pickPeaks(nmrData);
nmr.visualization.plotSpectrum1D(nmrData);

% 2D COSY
cosy = nmr.io.loadAuto("data/sample/bruker_cosy/1");
cosy = nmr.processing.doFFT2D(cosy);
nmr.visualization.plotContour2D(cosy);
```

`main_nmr.m` processes data section by section and saves the results (use **Run Section**, Ctrl+Enter). Baseline correction is off by default; set `NMR_BASELINE` in Section 1 to turn it on. For 2D data it runs only the 2D FFT, contour plot and export. See the [quick start guide](docs/quickstart.md).

## Load your own data

`nmr.io.loadAuto` detects the format from the path.

| Format | Path to give |
|---|---|
| Bruker | The experiment folder that contains `acqus` (for example `sample/1`) |
| Varian / Agilent | The folder that contains `fid` and `procpar` |
| JEOL | The `.jdf` file |
| JCAMP-DX, nmrML | The file |

To choose the parser yourself, use `nmr.io.loadBruker`, `loadVarian`, `loadJeol`, `loadJcampDx` or `loadNmrMl`. Put your data in `data/external/`, which Git ignores, or anywhere else.

Defaults suit standard ¹H spectra. Water-suppressed, ¹³C, ¹⁹F and 2D data need other settings: see the [preset catalog](docs/preset_catalog.md).

## Packages

| Package | Contents |
|---|---|
| `nmr.io` | Vendor and open-format readers, JSON / JCAMP-DX / nmrML export |
| `nmr.processing` | Window, FFT, phase, baseline, peaks, integration, qNMR |
| `nmr.visualization` | 1D, FID, 2D contour and DOSY plots, figure export |
| `nmr.ml` | Feature tables, PCA, PLS-DA |
| `nmr.relax` | T1, T2 and DOSY fitting |
| `nmr.util`, `nmr.pipeline` | Logging, format detection, run folders |

Signatures and options are in the [function reference](docs/function_reference.md).

## Directory structure

```
main_nmr.m      Entry point, run section by section
scripts/        Quick look, examples, sample data generator
src/+nmr/       NMR functions and the app
src/config/     Settings loader
mlapp/          .mlapp copy of the app
config/         Example settings file
tests/          Unit, smoke and regression tests
data/sample/    Synthetic sample data
data/external/  Your own data (not tracked by Git)
docs/           Documents (Japanese in docs/ja/)
result/         Output of each run (not tracked by Git)
```

## Other projects

By the same author: [EasyMolKit](https://github.com/ynoda714/EasyMolKit-matlab) (chemoinformatics paper reproductions) · [AnyResearch](https://github.com/ynoda714/AnyResearch-matlab) (literature trend analysis) · [ElabftwKit](https://github.com/ynoda714/ElabftwKit-matlab) (eLabFTW records, unofficial)

## Limitations, data, license

**Limitations**

- Feature tables, PCA and PLS-DA accept 1D spectra only.
- 2D data has no baseline correction or integration.
- Some nuclei and experiments have not been verified for lack of public raw data. [Data contributions](CONTRIBUTING.md) are welcome.

**Data.** The repository holds no measured NMR data, only the synthetic samples. The tool sends no data anywhere.

**License.** [MIT License](LICENSE). Algorithm sources are credited in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

**Contributing.** Bug reports and requests are welcome as Issues. Please discuss in an Issue before sending a pull request. See [CONTRIBUTING.md](CONTRIBUTING.md).

## Documents

| To do this | English | 日本語 |
|---|---|---|
| Follow the steps, read the FAQ | [Quick start](docs/quickstart.md) | [クイックスタート](docs/ja/quickstart.ja.md) |
| Check what is verified | [Compatibility matrix](docs/compatibility_matrix.md) | [対応表](docs/ja/compatibility_matrix.ja.md) |
| Choose settings for an experiment | [Preset catalog](docs/preset_catalog.md) | [プリセット一覧](docs/ja/preset_catalog.ja.md) |
| Find a function | [Function catalog](docs/function_catalog.md) | [関数カタログ](docs/ja/function_catalog.ja.md) |
| Look up arguments and results | [Function reference](docs/function_reference.md) | [関数リファレンス](docs/ja/function_reference.ja.md) |
| Understand the calculations | [Algorithm guide](docs/algorithm_guide.md) | [アルゴリズム解説](docs/ja/algorithm_guide.ja.md) |
| See what the tests cover | [Test catalog](docs/test_catalog.md) | [テストカタログ](docs/ja/test_catalog.ja.md) |
| See what changed | [Changelog](CHANGELOG.md) | [変更履歴](docs/ja/CHANGELOG.ja.md) |
