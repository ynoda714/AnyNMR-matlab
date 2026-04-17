%% S-08: 1H-15N HSQC 2D (Bruker, Protein)
%
% Scenario : Load a Bruker 2D 1H-15N HSQC dataset, apply Echo-AntiEcho
%             2D FFT, and detect NH backbone cross-peaks.
%
% Typical dataset : Bruker TopSpin directory with 2D FID (ser file),
%                   PULPROG=hsqcetf3gpsi or similar, FnMODE=EchoAntiecho,
%                   15N in F1 (~60 MHz BF1), protein sample.
%
% Expected features of a 15N-HSQC (backbone):
%   F2 (1H-NH) : 6.5–10 ppm (amide protons)
%   F1 (15N)   : 100–135 ppm (backbone nitrogen)
%   Number of peaks ≈ number of non-proline residues
%
% NOTE: 15N is a low-sensitivity nucleus. The sample in this example
%   (BMRB bmr50568, 600 MHz) shows ~9 NH backbone peaks. High-field
%   (800+ MHz) or higher concentration samples give more peaks.
%
% -- Set your data path here --------------------------------------------------
dataPath = "data/external/bmrb_td_bmr50568/600CP-uncleaved_Nhsqc/600CP-uncleaved_Nhsqc";  % <-- EDIT
% e.g.  dataPath = "C:/NMR/myProtein/hsqc/1";
% e.g.  dataPath = "data/external/bmrb_td.../600CP.../";
% -----------------------------------------------------------------------------

addpath(genpath("src"));

%% 1. Load
nmrData = nmr.io.loadBruker(dataPath);
nmr.util.printMeta(nmrData);

%% 2. Process (2D)
% NOTE: Echo-AntiEcho mode (doFFT2D handles the combination automatically).
%   The raw ser file has TD_F1 = 512 complex rows stored as 512 real t1 pairs.
%   doFFT2D converts these to 256 complex F1 points in the spectrum.
nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.5);
nmrData = nmr.processing.zeroFill(nmrData, 'factor', 2);
nmrData = nmr.processing.doFFT2D(nmrData);

%% 3. Cross-peak detection
% NOTE: Type='N-HSQC' assigns semantic_tag='H-N_1bond'.
%   Without explicit Type, nucleus_f1='15N' triggers automatic N-HSQC
%   classification when experiment name contains 'hsqc'.
nmrData = nmr.processing.detectCorrelations(nmrData, 'Type', 'N-HSQC');
fprintf('Detected cross-peaks: %d\n', numel(nmrData.correlations));

%% 4. Visualize
% NOTE on Base setting for 15N-HSQC protein spectra:
%   H2O/D2O solvent peak creates a t1-noise stripe at F2~4.7 ppm.
%   The auto-Base threshold may exceed the NH backbone signal intensity.
%   If the NH backbone region (F2: 6–10 ppm x F1: 100–135 ppm) appears
%   blank, reduce Base manually.  Try:
%     nmr.visualization.plotContour2D(nmrData, ...
%         'Base', 5e6, 'XLim', [5.5 10.5], 'YLim', [102 132]);
%
%   Publication-quality plot:
%     nmr.visualization.plotContour2D(nmrData, 'Base', 5e6, ...
%         'XLim', [5.5 10.5], 'YLim', [102 132], ...
%         'ColorMode', 'publication', 'Style', 'publication');
nmr.visualization.plotContour2D(nmrData);

%% 5. Export
runDir = nmr.pipeline.makeRunDir('Prefix', 'S08_bruker_15N_hsqc');
nmr.visualization.exportFigure(gcf, fullfile(runDir, 'contour_2d.png'), 'Dpi', 300);
fprintf('[S-08] Results saved to: %s\n', runDir);

%% Verification checklist (manual)
%  [ ] printMeta: raw.dim=2, vendor='Bruker', nucleus='1H', nucleus_f1='15N'
%  [ ] ref_ppm_f1 ~117 ppm (15N carrier offset; 0 ppm would be wrong)
%  [ ] bf_f1 ~60 MHz (15N at ~600 MHz proton field)
%  [ ] fnmode_f1 = 'Echo-AntiEcho'
%  [ ] spec.data size: [4096, 256] after doFFT2D (512 -> 256 for EchoAntiEcho)
%  [ ] F2 axis: ~-1 to 11 ppm (1H); F1 axis: ~100 to 135 ppm (15N)
%  [ ] NH backbone peaks in F2: 6.5–10 ppm x F1: 100–135 ppm
%        (zoom with 'XLim'/Base if needed — see NOTE above)
