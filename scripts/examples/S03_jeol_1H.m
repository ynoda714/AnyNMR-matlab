%% S-03: 1H Basic Pipeline (JEOL) — Known-compound Verification
%
% Scenario : Load a JEOL 1H 1D dataset of a known compound and verify that
%             peak positions match published reference values.
%
% Typical dataset : JEOL .jdf file from a standard organic compound
%                   (e.g. 1-butanol, ~400 MHz).
%
% Reference (1-butanol, CDCl3):
%   CH3       ~0.94 ppm  (triplet,  3H)
%   beta-CH2  ~1.37 ppm  (sextet,   2H)
%   gamma-CH2 ~1.53 ppm  (quintet,  2H)
%   alpha-CH2 ~3.68 ppm  (triplet,  2H)
%   OH        ~2.4  ppm  (broad,    1H, variable)
%   CDCl3     ~7.26 ppm  (solvent)
%
% -- Set your data path here --------------------------------------------------
dataPath = "path/to/your/jeol/dataset.jdf";   % <-- EDIT: .jdf file
% e.g.  dataPath = "C:/NMR/1-butanol.jdf";
% e.g.  dataPath = "data/external/chemserv_jeol/organic/1-butanol_PROTON-1-1.jdf";
% -----------------------------------------------------------------------------

addpath(genpath("src"));

%% 1. Load
nmrData = nmr.io.loadJeol(dataPath);
nmr.util.printMeta(nmrData);

%% 2. Process
nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.3);
nmrData = nmr.processing.zeroFill(nmrData, 'factor', 2);
nmrData = nmr.processing.doFFT(nmrData);
nmrData = nmr.processing.autoPhase(nmrData);
% NOTE: Baseline method selection guide
%   'als'  (recommended) : data-adaptive, works for any solvent (CDCl3, DMSO, D2O).
%                          No need to know which ppm ranges are signal-free.
%   'poly'+regions        : precise but signal-free regions depend on the compound.
%                          [-2 -1; 9.5 11] is valid for simple aliphatic organics in
%                          CDCl3 (e.g. 1-butanol), but NOT for aromatic compounds
%                          (signals near 7-9 ppm would be within the assumed baseline).
%   'snip'                : unreliable when multiple peaks are densely packed.
nmrData = nmr.processing.correctBaseline(nmrData, 'method', 'als');
% Alternative (1-butanol and simple aliphatics, CDCl3, no aromatic signals):
%   nmrData = nmr.processing.correctBaseline(nmrData, 'method', 'poly', 'degree', 1, ...
%       'regions', [-2 -1; 9.5 11]);  % signal-free for aliphatics in CDCl3
nmrData = nmr.processing.pickPeaks(nmrData);

%% 3. Visualize
nmr.visualization.plotFid(nmrData);
nmr.visualization.plotSpectrum1D(nmrData, 'PeakAnnotMaxN', 15);

%% 4. Export
runDir = nmr.pipeline.makeRunDir('Prefix', 'S03_jeol_1H');
nmr.visualization.exportFigure(gcf, fullfile(runDir, 'spectrum_1d.png'), 'Dpi', 300);
fprintf('[S-03] Results saved to: %s\n', runDir);

%% Verification checklist (manual)
%  [ ] printMeta: bf ~400 MHz, vendor='JEOL', nucleus='1H'
%  [ ] Peak ppm matches 1-butanol reference within +/-0.05 ppm
%  [ ] Multiplet patterns (triplet / sextet / quintet) visually identifiable
%  [ ] Solvent peak (CDCl3 ~7.26 ppm) present
%  [ ] Integration ratios approximately 3:2:2:2:1
