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

*This file was last updated: 2026-03-29*
