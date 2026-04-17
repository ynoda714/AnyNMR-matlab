%% S-06: 1H-13C HSQC 2D (Varian)
%
% Scenario : Load a Varian 2D 1H-13C HSQC dataset, apply 2D FFT, display
%             a contour map, and detect cross-peaks with detectCorrelations.
%
% Typical dataset : Varian .fid directory with 2D FID (procpar ni > 1,
%                   seqfil=HSQC or gHSQC, 1H direct dimension).
%
% Reference (HMDB00225 Adenosine, D2O, 500 MHz):
%   H2/C2  : F2=8.20, F1=141.1 ppm  (purine C2-H)
%   H8/C8  : F2=7.93, F1=151.9 ppm  (purine C8-H)
%   H1'/C1': F2=6.26, F1=92.5 ppm   (ribose anomeric)
%   H4'/C4': F2=4.30, F1=89.8 ppm   (ribose C4')
%   H5'/C5': F2=3.60, F1=65.6 ppm   (ribose C5')
%
% -- Set your data path here --------------------------------------------------
dataPath = "data/external/HMDB00225_2D20121204-98079-13e8ahx";  % <-- EDIT: .fid directory
% e.g.  dataPath = "C:/NMR/myHSQC.fid";
% e.g.  dataPath = "data/external/HMDB00225_2D.../";
% -----------------------------------------------------------------------------

addpath(genpath("src"));

%% 1. Load
nmrData = nmr.io.loadVarian(dataPath);
nmr.util.printMeta(nmrData);

%% 2. Process (2D)
% NOTE: 2D processing differences from 1D:
%   - Use doFFT2D instead of doFFT (handles States/TPPI/QF F1 modes)
%   - autoPhase and correctBaseline are applied to F2 only (per 2D convention)
%   - zeroFill expands F2 dimension; F1 dimension is processed by doFFT2D
nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.5);
nmrData = nmr.processing.zeroFill(nmrData, 'factor', 2);
nmrData = nmr.processing.doFFT2D(nmrData);

%% 3. Cross-peak detection
nmrData = nmr.processing.detectCorrelations(nmrData);
fprintf('Detected cross-peaks: %d\n', numel(nmrData.correlations));

%% 4. Visualize
% NOTE on D2O HOD artifact:
%   D2O samples show a strong HOD residual at F2~4.65 ppm (intensity ~50x
%   the analyte signals). The auto-Base estimator uses 8×sigma of the noise
%   distribution, which is skewed by this peak.
%   If the contour map appears blank, reduce Base manually:
%     nmr.visualization.plotContour2D(nmrData, 'Base', 4000);
%   The number 4000 = approximately 4× the true noise RMS.
nmr.visualization.plotContour2D(nmrData);

%% 5. Export
runDir = nmr.pipeline.makeRunDir('Prefix', 'S06_varian_hsqc');
nmr.visualization.exportFigure(gcf, fullfile(runDir, 'contour_2d.png'), 'Dpi', 300);
fprintf('[S-06] Results saved to: %s\n', runDir);

%% Verification checklist (manual)
%  [ ] printMeta: raw.dim=2, vendor='Varian', nucleus='1H', nucleus_f1='13C'
%  [ ] F2 axis: 1H range (0–12 ppm), F1 axis: 13C range (0–180 ppm)
%  [ ] Cross-peaks in chemically plausible regions:
%        Aromatic   : F2 7–9 ppm  x  F1 120–160 ppm
%        Aliphatic  : F2 1–5 ppm  x  F1  20–100 ppm
%  [ ] No cross-peaks at F2=0 / F1=0 (artifact check)
%  [ ] If blank contour: reduce 'Base' manually (see NOTE above)
%  [ ] 1D projections (top/left) match expected 1H/13C chemical shift range
