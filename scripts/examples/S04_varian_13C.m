%% S-04: 13C Pipeline (Varian)
%
% Scenario : Load a Varian 13C 1D dataset and apply a processing pipeline
%             suited for carbon spectra (broader linewidth, SNIP baseline).
%
% Typical dataset : Varian .fid directory containing 'fid' and 'procpar'
%                   (e.g. s2pul experiment, 13C ~150 MHz).
%
% Reference (Metabolomics WorkBench ST000101 mix, D2O, 150.8 MHz):
%   Aromatic / conjugated C   : 100–180 ppm
%   Carboxyl                  : ~178 ppm
%   O-substituted C (sugars)  : 60–80 ppm
%   CDCl3 solvent             : ~77 ppm (absent in D2O)
%
% -- Set your data path here --------------------------------------------------
dataPath = "data/external/ST000101_wb_1d_vari/ST000101/Carbon_1D_RAW/MixA1_2hrC.fid";  % <-- EDIT
% e.g.  dataPath = "C:/NMR/my13C.fid";
% e.g.  dataPath = "/absolute/path/to/varian/sample.fid";
% -----------------------------------------------------------------------------

addpath(genpath("src"));

%% 1. Load
nmrData = nmr.io.loadVarian(dataPath);
nmr.util.printMeta(nmrData);

%% 2. Process
% NOTE: 13C processing differs from 1H:
%   lb=2.0  : broader line broadening. 13C natural linewidths are wider
%              and SNR is 60x lower than 1H; mild broadening aids sensitivity.
%   'snip'  : SNIP baseline estimator is recommended for 13C.
%              It tracks the envelope between sparse peaks without requiring
%              knowledge of signal-free regions (unlike 'poly'+regions).
%              'als' also works but can be slower for large point counts.
nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 2.0);
nmrData = nmr.processing.zeroFill(nmrData, 'factor', 2);
nmrData = nmr.processing.doFFT(nmrData);
nmrData = nmr.processing.autoPhase(nmrData);
% NOTE: 13C phase quality thresholds differ from 1H:
%   neg_int_ratio > 0.10 is WARNING for 1H but normal for short-d1 13C
%   (d1=0.1s << 5xT1 for 13C).  Values up to ~0.60 can be acceptable.
%   correctBaseline offset_ratio > 1.0 is also normal for 13C wide baseline.
nmrData = nmr.processing.correctBaseline(nmrData, 'method', 'snip');
% NOTE: minProm=0.05 recommended for 13C to reduce noise-peak detections.
%   Default 0.01 returns thousands of noise peaks at 13C low SNR.
nmrData = nmr.processing.pickPeaks(nmrData, 'minProm', 0.05);

%% 2b. ppm Calibration (optional)
% NOTE: Varian 13C uses reffrq (same nucleus as observe) for ref_ppm.
%   loadVarian computes ref_ppm = (sfrq - reffrq)/sfrq * 1e6 automatically.
%   For ST000101: ref_ppm ≈ 92.33 ppm (normal Varian 13C referencing).
%   To pin a known peak (e.g. CDCl3 at 77.00 ppm):
%
%   % Auto-locate the CDCl3 triplet near 77 ppm and calibrate:
%   cdcl3_mask = nmrData.spec.ppm > 75 & nmrData.spec.ppm < 79;
%   [~, ci] = max(real(nmrData.spec.data(cdcl3_mask)));
%   p_cdcl3 = nmrData.spec.ppm(cdcl3_mask);
%   nmrData  = nmr.processing.setReference(nmrData, 77.00, 'peakPpm', p_cdcl3(ci));

%% 3. Visualize
% NOTE: YLimFraction trims the y-axis to exclude dominant noise baseline.
%   For 13C with low SNR, 0.8-0.95 often gives better visual result.
nmr.visualization.plotFid(nmrData);
nmr.visualization.plotSpectrum1D(nmrData, 'PeakAnnotMaxN', 20, 'YLimFraction', 0.95);

%% 4. Export
runDir = nmr.pipeline.makeRunDir('Prefix', 'S04_varian_13C');
nmr.visualization.exportFigure(gcf, fullfile(runDir, 'spectrum_1d.png'), 'Dpi', 300);
fprintf('[S-04] Results saved to: %s\n', runDir);

%% Verification checklist (manual)
%  [ ] printMeta: bf ~150 MHz, vendor='Varian', nucleus='13C'
%  [ ] ppm axis range: approx [-15, 200] ppm (13C standard range)
%  [ ] Aromatic peaks present in 100–180 ppm region
%  [ ] No CDCl3 peak at 77 ppm if D2O solvent (correct)
%  [ ] neg_int_ratio may be high (> 0.10) for short d1 — not a bug
%  [ ] autoPhase WARN on neg_int_ratio is expected for d1=0.1s 13C data
