%% S-05: 19F Pipeline (JEOL)
%
% Scenario : Load a JEOL 19F 1D dataset and verify that the fluorine
%             chemical shift is in the correct ppm range.
%
% Typical dataset : JEOL .jdf file from a fluorinated compound standard
%                   (e.g. alpha,alpha,alpha-trifluorotoluene = PhCF3).
%
% Reference (PhCF3 = trifluorotoluene):
%   CF3 singlet (CDCl3) : -63.7 ppm from CFCl3
%   CF3 singlet (C6D6)  : -69.9 ppm from CFCl3   <-- solvent effect shift
%   19F ppm axis        : ~-200 to 0 ppm (CFCl3 = 0 ppm reference)
%
% NOTE on axis direction: 19F ppm increases to the LEFT (same as 1H/13C),
%   so the x-axis is displayed reversed compared to how you might expect.
%   This is the standard 19F NMR convention.
%
% -- Set your data path here --------------------------------------------------
dataPath = "data/external/chemserv_jeol_research/EWachter/Trifolortoluene standard_Fluorine-1-1.jdf";  % <-- EDIT
% e.g.  dataPath = "C:/NMR/PhCF3.jdf";
% e.g.  dataPath = "data/external/chemserv_jeol_research/EWachter/...jdf";
% -----------------------------------------------------------------------------

addpath(genpath("src"));

%% 1. Load
nmrData = nmr.io.loadJeol(dataPath);
nmr.util.printMeta(nmrData);

%% 2. Process
% NOTE: lb=1.0 is appropriate for 19F single-peak calibration standards.
%   For complex 19F spectra with many peaks, reduce to lb=0.5 or 0.3.
%   'snip' baseline is recommended for 19F (sparse peaks, flat baseline).
nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 1.0);
nmrData = nmr.processing.zeroFill(nmrData, 'factor', 2);
nmrData = nmr.processing.doFFT(nmrData);
nmrData = nmr.processing.autoPhase(nmrData);
nmrData = nmr.processing.correctBaseline(nmrData, 'method', 'snip');
nmrData = nmr.processing.pickPeaks(nmrData);

%% 2b. ppm Calibration (optional)
% NOTE: 19F ppm reference (CFCl3 = 0 ppm).
%   loadJeol reads x_offset from the JDF context block and sets ref_ppm
%   automatically (CAL-01x fix).  Manual calibration example:
%
%   % If PhCF3 CF3 is detected near -64 ppm (CDCl3) and you want to pin it:
%   % nmrData = nmr.processing.setReference(nmrData, -63.7, 'peakPpm', -64.1);

%% 3. Visualize
% NOTE: 19F ppm axis: high-field 19F is at very negative ppm.
%   plotSpectrum1D displays the standard reversed axis automatically.
%   PeakAnnotMaxN=10 is sufficient for single CF3 standard.
nmr.visualization.plotFid(nmrData);
nmr.visualization.plotSpectrum1D(nmrData, 'PeakAnnotMaxN', 10);

%% 4. Export
runDir = nmr.pipeline.makeRunDir('Prefix', 'S05_jeol_19F');
nmr.visualization.exportFigure(gcf, fullfile(runDir, 'spectrum_1d.png'), 'Dpi', 300);
fprintf('[S-05] Results saved to: %s\n', runDir);

%% Verification checklist (manual)
%  [ ] printMeta: bf ~376 MHz, vendor='JEOL', nucleus='19F'
%  [ ] ppm axis: approx [-200, 0] ppm (CFCl3 reference, x-axis reversed)
%  [ ] CF3 singlet near -63.7 ppm (CDCl3) or -69.9 ppm (C6D6)
%  [ ] nPeaks = 1 (PhCF3 CF3 is a singlet)
%  [ ] neg_int_ratio < 0.05 (19F single sharp peak phases cleanly)
%  [ ] SNR > 1000 (standard 19F experiment with 16+ scans)
