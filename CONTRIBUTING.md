[← README](README.md)

# Contributing to AnyNMR

Thank you for your interest in contributing!  
This project is maintained as a personal side project — responses may take time,
but all issues and suggestions are genuinely appreciated.

---

## How to Report a Bug

Please open an [Issue](../../issues/new) with the following information:

1. **MATLAB version** (e.g., R2026b)
2. **Operating system** (Windows / macOS / Linux)
3. **Vendor and data type** (e.g., Bruker 1H 1D, JEOL COSY)
4. **Steps to reproduce** — minimal code snippet or description
5. **Error message** — full MATLAB error output (copy from Command Window)
6. **Expected vs. actual behavior**

Optional but helpful: output of `ver` (MATLAB version/toolbox list) and
the result of `nmr.util.printMeta(nmrData)` for data-specific issues.

---

## How to Request a Feature

Open an [Issue](../../issues/new) and describe:

- **Use case**: What are you trying to achieve?
- **Vendor / experiment type** (if applicable): e.g., Bruker 13C, Varian HSQC
- **Data availability**: Is there a publicly accessible dataset (MetaboLights, BMRB, HMDB, SDBS)
  that demonstrates the need? A download link helps greatly.

Feature requests most likely to be addressed:

| Category | Examples |
|---|---|
| New vendor / instrument support | Additional Bruker TopSpin versions, XWIN-NMR variants |
| New experiment type | DEPT-HSQC, multi-component DOSY |
| Open format support | JCAMP-DX dialects, nmrML |
| Processing improvements | Baseline correction methods, peak fitting |

---

## How to Submit a Pull Request

1. **Open an Issue first** — describe your proposed change and wait for feedback before coding.
   This avoids wasted effort if the direction doesn't align with the project goals.
2. **Target the `main` branch**.
3. **Follow existing conventions**:
   - Logic goes in `src/+nmr/` packages only. No logic files in the root.
   - All parser outputs must conform to the [`nmrData` struct](docs/function_reference.md#the-nmrdata-structure).
   - New functions must include at least one `matlab.unittest` test in `tests/unit/`.
   - No Japanese text in source code comments or output strings.
   - Run artifacts go to a folder made by `nmr.pipeline.makeRunDir()` under `result/`.
   - Log with `nmr.util.log` (`info`, `warn`, `err`, `progress`), not `fprintf`.
4. **Run unit tests before submitting**:
   ```matlab
   addpath(genpath("src"));
   results = run(testsuite("tests/unit"));
   fprintf("%d PASS / %d FAIL\n", sum([results.Passed]), sum([results.Failed]));
   ```
   All tests must pass (0 FAIL).

---

## Project Scope

This tool is scoped to:
- Reading vendor NMR binary formats (JEOL / Bruker / Varian) and open formats (JCAMP-DX, nmrML)
- Standard 1D/2D processing pipeline (FFT, phase, baseline, peaks)
- qNMR quantification
- Multivariate analysis (PCA, PLS-DA) and relaxation fitting

Out of scope:
- Deep learning / neural network models (toolbox licensing concerns)
- Real-time instrument control

---

## Wanted Data

Several features are currently **blocked solely by lack of test data**.
If you have access to any of the datasets below and can share a publicly linkable copy
(or can point us to an existing public repository), please open an Issue tagged **`data-contribution`**.

### High Priority

| # | Vendor | Experiment / Nucleus | Format | Notes |
|---|---|---|---|---|
| W-1 | JEOL | ¹⁵N (any 1D or HSQC) | `.jdf` | Raw FID required — no processed-only files |
| W-2 | Bruker / JEOL | ¹¹B 1D | vendor raw | e.g., BF₃·Et₂O reference sample |
| W-3 | Any | ²H (deuterium) 1D | vendor raw | Lock-channel spectrum or dedicated probe |
| W-4 | Varian / JEOL | ²⁹Si 1D | vendor raw | TMS or silicone standard |
| W-5 | Any | ²³Na 1D | vendor raw | NaCl(aq) standard acceptable |
| W-6 | Bruker / JEOL / MestReNova | JCAMP-DX vendor dialect | `.jdx` / `.dx` | Instrument-exported, not converted |
| W-7 | Any | JCAMP-DX ¹⁹F or ³¹P | `.jdx` / `.dx` | Instrument-exported dialect |

### Medium Priority

| # | Vendor | Experiment | Format | Notes |
|---|---|---|---|---|
| W-8 | Varian / JEOL | ROESY 2D | vendor raw | Phase-sensitive TPPI or States |
| W-9 | JEOL | ¹⁵N-HSQC 2D | `.jdf` | Any sample with NH groups |
| W-10 | Varian / JEOL | J-resolved 2D | vendor raw | Homonuclear J-res preferred |
| W-11 | Varian / JEOL | DEPT-HSQC 2D | vendor raw | DEPT-135 edited HSQC |
| W-12 | Any | 2D nmrML | `.nmrml` | Exported from nmrML-compatible software |

> **What "vendor raw" means**: unprocessed FID file(s) + acquisition parameter file(s) as produced
> by the spectrometer software (e.g., Varian `fid` + `procpar`, Bruker `fid`/`ser` + `acqus`).
> Processed-only exports (PDF, JCAMP peak table, MestReNova `.mnova`) cannot be used.

---

## How to Contribute Data

Contributing example data is the highest-impact way to expand AnyNMR support for
rare nuclei, vendors, and experiment types.

### Step 1 — Check data ownership and licensing

Before contributing, confirm that:
- You are the **owner or authorized user** of the data, and
- The data can be shared under an **open license** (e.g., CC BY 4.0) or placed in a
  public repository.

AnyNMR uses the contributed data **only for automated testing** (regression and smoke tests).
No spectra are published or redistributed; only pass/fail test results are reported.

### Step 2 — Upload to a public repository

Preferred deposition targets (free, persistent DOI):

| Repository | URL | Typical use |
|---|---|---|
| Zenodo | https://zenodo.org | Any file type, max 50 GB/record |
| MetaboLights | https://www.ebi.ac.uk/metabolights | NMR metabolomics |
| BMRB | https://bmrb.io | Biomolecular NMR |
| SDBS | https://sdbs.db.aist.go.jp | Reference spectra |
| figshare | https://figshare.com | Any file type |

For Zenodo, select **"Open Access"** and the **CC BY 4.0** license.
Include the acquisition parameters (e.g., `procpar`, `acqus`) in the same submission.

### Step 3 — Open a Data Contribution Issue

Open an Issue with the tag **`data-contribution`** and include:

```
## Data Contribution

- **Wanted-Data #**: W-xx (from the table above)
- **Vendor**: e.g., JEOL
- **Experiment / Nucleus**: e.g., ¹⁵N-HSQC
- **MATLAB version used for acquisition software** (if known):
- **Dataset URL**: https://zenodo.org/records/...
- **License**: CC BY 4.0 (or other)
- **Brief description**: e.g., 1 mM caffeine in D₂O, 500 MHz, 25 °C
```

### Step 4 — What happens next

1. We download the dataset and run it through the parser.
2. If parsing succeeds, we add a smoke test + regression test referencing the dataset URL.
3. The frozen feature is unblocked and scheduled for the next milestone.
4. You are credited in `CHANGELOG.md` and `THIRD_PARTY_NOTICES.md`.

---

## Data Policy

NMR raw data files (`.fid`, `.jdf`, `ser`, etc.) are **not** accepted as repository attachments.
If your bug report or feature request requires example data, please provide a link to a
publicly available dataset (MetaboLights, BMRB, HMDB, SDBS, etc.).

---

## License

By contributing, you agree that your contributions will be licensed under the
[MIT License](LICENSE) that covers this project.
