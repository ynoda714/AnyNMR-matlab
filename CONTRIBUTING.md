# Contributing to AnyNMR

Thank you for your interest in contributing!  
This project is maintained as a personal side project — responses may take time,
but all issues and suggestions are genuinely appreciated.

---

## How to Report a Bug

Please open an [Issue](../../issues/new) with the following information:

1. **MATLAB version** (e.g., R2024b)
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
| New experiment type | DEPT, TOCSY, DOSY |
| Open format support | JCAMP-DX dialects, nmrML |
| Processing improvements | Baseline correction methods, peak fitting |

---

## How to Submit a Pull Request

1. **Open an Issue first** — describe your proposed change and wait for feedback before coding.
   This avoids wasted effort if the direction doesn't align with the project goals.
2. **Target the `main` branch**.
3. **Follow existing conventions** (see `docs/quickstart.md` and `CLAUDE.md` for architecture rules):
   - Logic goes in `src/+nmr/` packages Only. No logic files in the root.
   - All parser outputs must conform to the `nmrData` struct spec (`docs/nmr_data_spec.md`).
   - New functions must include at least one `matlab.unittest` test in `tests/unit/`.
   - No Japanese text in source code comments or output strings.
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
- MATLAB Online-specific workarounds (deferred to a future milestone)

---

## Data Policy

NMR raw data files (`.fid`, `.jdf`, `ser`, etc.) are **not** accepted as repository attachments.
If your bug report or feature request requires example data, please provide a link to a
publicly available dataset (MetaboLights, BMRB, HMDB, SDBS, etc.).

---

## License

By contributing, you agree that your contributions will be licensed under the
[MIT License](LICENSE) that covers this project.
