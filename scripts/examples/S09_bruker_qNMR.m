%% S-09: qNMR Quantitative Analysis (Bruker)
%
% Scenario : Load a Bruker 1H dataset acquired for quantitative NMR (qNMR),
%             apply high-resolution processing, integrate target regions,
%             quantify relative to a reference standard, and validate
%             acquisition parameters against qNMR requirements.
%
% Typical dataset : Bruker TopSpin directory, zg or zgcpd experiment,
%                   high field (600+ MHz or 1100 MHz), long d1 (≥5s ideal).
%
% qNMR requirements (IUPAC 2019 guidelines):
%   d1    : ≥ 5 × T1(longest)  — relaxation delay must be sufficient
%   pw    : ideally 90° pulse   — maximizes sensitivity
%   S/N   : ≥ 100:1 for ±1% accuracy
%   Baseline: flat, no rolling drift
%
% -- Set your data path here --------------------------------------------------
dataPath = "data/external/HV_PTELHW_topspin4/RAW_Cpd1_Cpd1_1H";  % <-- EDIT
% e.g.  dataPath = "C:/NMR/myQNMR/1";
% e.g.  dataPath = "data/external/your_qnmr_dataset/1";
% -----------------------------------------------------------------------------

addpath(genpath("src"));

%% Step A: Spectral Processing (run this first to identify peaks/regions)
nmrData = nmr.io.loadBruker(dataPath);
nmr.util.printMeta(nmrData);

% NOTE: qNMR processing settings
%   lb=0.1  : narrow line broadening preserves digital resolution
%   zeroFill factor=4 : improves peak shape definition for integration
%   correctBaseline 'poly' degree=5 : polynomial fit for flat qNMR baseline
%     (ALS also works; poly gives more predictable behavior for sparse spectra)
nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.1);
nmrData = nmr.processing.zeroFill(nmrData, 'factor', 4);
nmrData = nmr.processing.doFFT(nmrData);
nmrData = nmr.processing.autoPhase(nmrData);
nmrData = nmr.processing.correctBaseline(nmrData, 'degree', 5);
nmrData = nmr.processing.pickPeaks(nmrData);

% Visualize full spectrum to identify peaks before integration
nmr.visualization.plotSpectrum1D(nmrData, 'PeakAnnotMaxN', 30);
runDir = nmr.pipeline.makeRunDir('Prefix', 'S09_bruker_qNMR_stepA');
nmr.visualization.exportFigure(gcf, fullfile(runDir, 'spectrum_full.png'), 'Dpi', 300);
fprintf('[S-09 Step A] Spectrum saved to: %s\n', runDir);

%% Step B: Integration, Quantification, and Validation
% NOTE: Inspect the spectrum from Step A to identify:
%   1. A reference signal with known ppm range, MW, purity, and H count
%   2. One or more target signals with known H counts
%   Edit the regions/ref/tgt below accordingly.
%
% Example for the HV_PTELHW dataset (MeOD solvent, ~1100 MHz):
%   ref.region   = [3.25 3.41];  % MeOH residual (or known internal standard)
%   ref.mw       = 32.04;        % MW of internal standard (g/mol)
%   ref.purity   = 0.999;        % certified purity
%   ref.protons  = 3;            % number of equivalent protons in ref region
%   tgt.region   = [7.3 7.9];    % aromatic CH
%   tgt.protons  = 3;            % number of equivalent protons in tgt region

% -- EDIT the regions below based on your spectrum ---------------------------
regions = [7.3 7.9; 6.55 6.65; 3.25 3.41; 0.7 1.4];  % <-- EDIT
nH      = [3,   4,    3,       9];                     % <-- EDIT: proton counts
labels  = {'Aromatic', 'Vinyl', 'Ref_MeOH', 'Aliphatic'};  % <-- EDIT
% ---------------------------------------------------------------------------

nmrData = nmr.processing.integrate(nmrData, regions, 'nH', nH, 'label', labels);

% NOTE: quantify computes molar ratio of target vs reference.
%   Set ref = the region you trust (known MW/purity), tgt = unknown.
% ref.idx = index of reference region in the 'regions' matrix above (1-based)
% tgt.idx = index of target region
ref = struct('idx', 3, 'mw', 32.04, 'purity', 0.999, 'protons', nH(3));
tgt = struct('idx', 1, 'protons', nH(1));
nmrData = nmr.processing.quantify(nmrData, ref, tgt);

% NOTE: validateQuant checks if acquisition parameters satisfy qNMR requirements.
%   t1max: estimated T1 of the longest-relaxing peak (s).
%   If d1 < 5*t1max, a CRITICAL warning is issued.
%   For an unknown sample, estimate T1 from the literature or measure separately.
% quant.validation.status = 'OK' | 'WARN' | 'CRITICAL'
nmrData = nmr.processing.validateQuant(nmrData, 'd1', nmrData.params.d1, 't1max', 0.8);

% Visualize qNMR result
nmr.visualization.plotQNMR(nmrData);

runDir2 = nmr.pipeline.makeRunDir('Prefix', 'S09_bruker_qNMR_stepB');
nmr.visualization.exportFigure(gcf, fullfile(runDir2, 'qnmr_result.png'), 'Dpi', 300);
fprintf('[S-09 Step B] qNMR result saved to: %s\n', runDir2);

%% Verification checklist (manual)
%  [ ] printMeta: bf ~1100 MHz (or your instrument), nucleus='1H', d1 value shown
%  [ ] autoPhase: neg_int_ratio < 0.05 (high-field qNMR should phase cleanly)
%  [ ] Integration regions all show positive integrals
%  [ ] validateQuant: if d1 < 5*T1max, CRITICAL badge appears (expected)
%        d1=1.5s with T1max=0.8s -> CRITICAL (1.5 < 4.0 = 5*0.8)
%        d1=5.0s with T1max=0.8s -> OK     (5.0 >= 4.0)
%  [ ] plotQNMR: integration boundaries and curves displayed correctly
%  [ ] Integral ratios approximately match expected H counts
