%% S-02: 1H Basic Pipeline (Varian)
%
% Scenario : Load a Varian 1H 1D dataset and apply the same processing
%             pipeline as S-01 to verify cross-vendor transparency.
%
% Typical dataset : Varian .fid directory that contains 'fid' and 'procpar'
%                   (e.g. presat or s2pul experiment, 1H ~600 MHz).
%
% -- Set your data path here --------------------------------------------------
dataPath = "path/to/your/varian/dataset.fid";   % <-- EDIT: .fid directory
% e.g.  dataPath = "C:/NMR/mySample.fid";
% e.g.  dataPath = "data/external/MTBLS100_varian_saliva_1H/S-1a.fid/S-1a.fid";
% -----------------------------------------------------------------------------

addpath(genpath("src"));

%% 1. Load
nmrData = nmr.io.loadVarian(dataPath);
nmr.util.printMeta(nmrData);

%% 2. Process  (same parameters as S-01 for direct comparison)
nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.3);
nmrData = nmr.processing.zeroFill(nmrData, 'factor', 2);
nmrData = nmr.processing.doFFT(nmrData);
nmrData = nmr.processing.autoPhase(nmrData);
% NOTE: Baseline method selection guide (same as S-01)
%   'als'  (recommended) : data-adaptive, no signal-free regions required.
%                          Safe for ANY 1H dataset regardless of vendor.
%   'poly'+regions        : precise but regions must be signal-free for your sample.
%   'snip'                : AVOID for dense 1H metabolomics (over-corrects).
nmrData = nmr.processing.correctBaseline(nmrData, 'method', 'als');
% Alternative:
%   nmrData = nmr.processing.correctBaseline(nmrData, 'method', 'poly', 'degree', 1, ...
%       'regions', [-2 -1; 9.5 11]);  % H2O/D2O metabolomics
nmrData = nmr.processing.pickPeaks(nmrData);

%% 3. Visualize
nmr.visualization.plotFid(nmrData);
nmr.visualization.plotSpectrum1D(nmrData, 'PeakAnnotMaxN', 15);

%% 4. Export
runDir = nmr.pipeline.makeRunDir('Prefix', 'S02_varian_1H');
nmr.visualization.exportFigure(gcf, fullfile(runDir, 'spectrum_1d.png'), 'Dpi', 300);
fprintf('[S-02] Results saved to: %s\n', runDir);

%% Verification checklist (manual)
%  [ ] printMeta: bf ~600 MHz, vendor='Varian', nucleus='1H'
%  [ ] Cross-vendor: processing experience identical to S-01 (Bruker)
%  [ ] Metabolomics signals chemically consistent (e.g. lactate doublet ~1.33 ppm
%       if using a saliva dataset)
%  [ ] Peak ppm values consistent with published metabolomics references
