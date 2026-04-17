# Third-Party Notices

This software implements algorithms described in the following published academic papers
and standards. No source code was copied from these works; they are cited as algorithmic
references only.

---

## Algorithms and References

### Entropy Minimization Phase Correction

- **Used in**: `src/+nmr/+processing/autoPhase.m`
- **Reference**: Chen, L., Weng, Z., Goh, L., & Garland, M. (2002).  
  An efficient algorithm for automatic phase correction of NMR spectra based on entropy minimization.  
  *Journal of Magnetic Resonance*, **158**(1–2), 164–168.  
  https://doi.org/10.1016/S1090-7807(02)00069-1

---

### Asymmetric Least Squares Baseline Estimation (ALS)

- **Used in**: `src/+nmr/+processing/correctBaseline.m` (method: `'als'`)
- **Reference**: Eilers, P. H. C., & Boelens, H. F. M. (2005).  
  Baseline Correction with Asymmetric Least Squares Smoothing.  
  Unpublished manuscript, Leiden University Medical Centre.

---

### Statistics-sensitive Non-linear Iterative Peak-clipping (SNIP)

- **Used in**: `src/+nmr/+processing/correctBaseline.m` (method: `'snip'`)
- **Reference**: Ryan, C. G., Clayton, E., Griffin, W. L., Sie, S. H., & Cousens, D. R. (1988).  
  SNIP, a statistics-sensitive background treatment for the quantitative analysis of PIXE spectra
  in geoscience applications.  
  *Nuclear Instruments and Methods in Physics Research Section B*, **34**(3), 396–402.  
  https://doi.org/10.1016/0168-583X(88)90063-8

---

### Probabilistic Quotient Normalization (PQN)

- **Used in**: `src/+nmr/+ml/buildFeatureMatrix.m`
- **Reference**: Dieterle, F., Ross, A., Schlotterbeck, G., & Senn, H. (2006).  
  Probabilistic Quotient Normalization as Robust Method to Account for Dilution of Complex
  Biological Mixtures. Application in 1H NMR Metabonomics.  
  *Analytical Chemistry*, **78**(13), 4281–4290.  
  https://doi.org/10.1021/ac051632c

---

### Pseudo-Voigt Approximation

- **Used in**: `src/+nmr/+processing/fitPeaks.m`
- **Reference**: Thompson, P., Cox, D. E., & Hastings, J. B. (1987).  
  Rietveld refinement of Debye-Scherrer synchrotron X-ray data from Al₂O₃.  
  *Journal of Applied Crystallography*, **20**(2), 79–83.  
  https://doi.org/10.1107/S0021889887087090

---

### NMR Nucleus Reference Frequencies

- **Used in**: `src/+nmr/+util/nucleusTable.m`
- **Reference**: Harris, R. K., Becker, E. D., Cabral de Menezes, S. M., Goodfellow, R.,
  & Granger, P. (2001).  
  NMR Nomenclature — Nuclear Spin Properties and Conventions for Chemical Shifts (IUPAC
  Recommendations 2001).  
  *Pure and Applied Chemistry*, **73**(11), 1795–1818.  
  https://doi.org/10.1351/pac200173111795

---

### Signal-to-Noise Ratio Definition

- **Used in**: SNR estimation throughout `src/+nmr/+processing/`
- **Reference**: ASTM International. (1990).  
  *ASTM E386-90: Standard Practice for Data Presentation Relating to High-Resolution Nuclear
  Magnetic Resonance (NMR) Spectroscopy*.  
  West Conshohocken, PA: ASTM International.

---

---

### DOSY Reference Algorithm — das_dosy_mn.m / linear_dosy_mn.m

- **Located in**: `tools/reference/das_dosy_mn.m`, `tools/reference/linear_dosy_mn.m`
- **License**: Creative Commons Attribution 4.0 International (CC BY 4.0)
- **Source**: Zenodo record 12170718
  https://doi.org/10.5281/zenodo.12170718
- **Authors**: Snyder, D. A. et al. (William Paterson University)
- **Title**: "Application of CoLD-CoP to Detecting Competitively and Cooperatively Binding
  Ligands — MATLAB scripts for DOSY processing"
- **Used in**: Placed in `tools/reference/` as algorithm reference only.
  AnyNMR's `fitDOSY.m` / `nmrData.dosy` implementation is an independent reimplementation
  that conforms to the `nmrData` specification (ADR-030).
  Any code inspired by these scripts is annotated with
  `% cf. Snyder et al., doi:10.5281/zenodo.12170718`.

---

### DOSY Reference Dataset — Zenodo 16756131

- **Located in**: `data/external/23/` (registered as `DOSY_B002`)
- **License**: Creative Commons Attribution 4.0 International (CC BY 4.0)
- **Source**: Zenodo record 16756131
  https://doi.org/10.5281/zenodo.16756131
- **Authors**: LAMEIRAS, Pedro (Université de Reims Champagne-Ardenne, 2025)
- **Title**: "Eutectic point determination using lock-free ¹H and ¹³C NMR self-diffusion
  experiments in NADES (Natural Deep Eutectic Solvents)"
- **Used in**: Smoke / regression testing of `loadBruker.m` DOSY mode.

---

### DOSY Reference Dataset — Zenodo 12170718 (CoLD-CoP raw data)

- **Located in**: `data/external/CompetitiveCooperative_CoLD_CoP_for_archiving/`
  (registered as `DOSY_B003` – `DOSY_B008`)
- **License**: Creative Commons Attribution 4.0 International (CC BY 4.0)
- **Source**: Zenodo record 12170718
  https://doi.org/10.5281/zenodo.12170718
- **Authors**: Snyder, D. A. et al. (William Paterson University)
- **Title**: "Application of CoLD-CoP to Detecting Competitively and Cooperatively Binding
  Ligands — Bruker DOSY raw data (Lysozyme/NAG and Tyrosinase/HCCA systems)"
- **Used in**: Smoke / regression testing of `loadBruker.m` DOSY mode.
  Subsets with actual raw FID/SER are marked `pass`; NMRPipe-only subsets are `skip`.

---

*This file was last updated: 2026-04-04*
