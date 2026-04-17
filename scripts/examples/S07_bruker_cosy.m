%% S-07: 1H-1H COSY 2D (Bruker)
%
% Scenario : Load a Bruker 2D 1H-1H COSY dataset, apply QF-mode 2D FFT,
%             display a contour map, and verify the diagonal line.
%
% Typical dataset : Bruker TopSpin directory with 2D FID (ser file,
%                   PULPROG=cosygpprqf or similar, FnMODE=QF).
%
% Expected features of a COSY spectrum:
%   - Diagonal peaks along F1=F2
%   - Off-diagonal cross-peaks symmetric about the diagonal
%   - Water suppressed samples: residual HOD streak at ~4.7 ppm
%
% NOTE on QF mode: Bruker COSY often uses QF (quadrature-free) mode in F1.
%   In QF mode the F1 dimension contains dispersive (mixed-phase) signals.
%   Use Mode='abs' (default) or Mode='power' for the contour display.
%   detectCorrelations requires UseAbs=true for QF COSY data.
%
% -- Set your data path here --------------------------------------------------
dataPath = "data/external/Xu et al. 2D NMR raw data/3";  % <-- EDIT
% e.g.  dataPath = "C:/NMR/myCOSY/3";    % Bruker expno directory
% e.g.  dataPath = "data/external/mycosy/1";
% -----------------------------------------------------------------------------

addpath(genpath("src"));

%% 1. Load
nmrData = nmr.io.loadBruker(dataPath);
nmr.util.printMeta(nmrData);

%% 2. Process (2D)
nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.5);
nmrData = nmr.processing.zeroFill(nmrData, 'factor', 2);
nmrData = nmr.processing.doFFT2D(nmrData);

%% 3. Cross-peak detection
% NOTE: UseAbs=true is required for QF COSY (dispersive phase in F1).
%   Type='COSY' ensures the semantic tag 'H-H_vicinal' is assigned.
nmrData = nmr.processing.detectCorrelations(nmrData, 'UseAbs', true, 'Type', 'COSY');
fprintf('Detected cross-peaks: %d\n', numel(nmrData.correlations));

%% 4. Visualize
% NOTE on Base setting for metabolomics water-suppressed COSY:
%   The strong water diagonal peak (~4.7 ppm) creates horizontal/vertical
%   streaks (t1 noise). The auto-Base value is often determined by these
%   streaks, making metabolite cross-peaks invisible at default settings.
%
%   Options to improve visibility:
%     a) Zoom to metabolite region (exclude water):
%        nmr.visualization.plotContour2D(nmrData, 'XLim', [0.5 4.2], 'YLim', [0.5 4.2]);
%
%     b) Raise Base to suppress water streaks:
%        nmr.visualization.plotContour2D(nmrData, 'Base', 5e8);
%
%     c) Publication style (black lines, no color gradient):
%        nmr.visualization.plotContour2D(nmrData, 'ColorMode', 'publication', 'Style', 'publication');
nmr.visualization.plotContour2D(nmrData);

%% 5. Export
runDir = nmr.pipeline.makeRunDir('Prefix', 'S07_bruker_cosy');
nmr.visualization.exportFigure(gcf, fullfile(runDir, 'contour_2d.png'), 'Dpi', 300);
fprintf('[S-07] Results saved to: %s\n', runDir);

%% Verification checklist (manual)
%  [ ] printMeta: raw.dim=2, vendor='Bruker', nucleus='1H', nucleus_f1='1H'
%  [ ] ppm axis: F2 and F1 both cover same 1H range (e.g. 0–10 ppm)
%  [ ] Diagonal line present at F2=F1 (water peak ~4.7 ppm usually dominant)
%  [ ] At least 1 symmetric cross-peak pair visible in metabolite region
%        (zoom to 0.5–4.2 ppm to avoid water streak)
%  [ ] fnmode_f1 = 'QF' (printMeta or nmrData.params.fnmode_f1)
