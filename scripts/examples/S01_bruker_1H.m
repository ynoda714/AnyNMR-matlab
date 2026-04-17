%% S-01: 1H Basic Pipeline (Bruker)
%
% Scenario : Load a Bruker 1H 1D dataset, apply standard processing, and
%             visualize / export the result.
%
% Typical dataset : Bruker TopSpin directory that contains 'acqus' and 'fid'
%                   (e.g. noesypr1d or zg experiment, 1H ~600 MHz).
%
% -- Set your data path here --------------------------------------------------
dataPath = "D:\workspace\20260207_ML_MCP\20260329_AnyNMR_dev\data\external\Xu et al. 1D NMR raw data\1";   % <-- EDIT: top-level expno dir
% e.g.  dataPath = "C:/NMR/myexpt/1";
% e.g.  dataPath = "/absolute/path/to/bruker/expno/1";
% -----------------------------------------------------------------------------

addpath(genpath("src"));

%% 1. Load
nmrData = nmr.io.loadBruker(dataPath);
nmr.util.printMeta(nmrData);

%% 2. Process
nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.3);
nmrData = nmr.processing.zeroFill(nmrData, 'factor', 2);
nmrData = nmr.processing.doFFT(nmrData);
% NOTE: autoPhase settings for water-suppressed experiments (noesypr1d / presat / zgpr)
%   'method','abs'   : entropy of |Re(s)| — more robust than 'deriv' in multi-peak
%                      spectra with large solvent peak.  Less trapped in local minima.
%   'nStart',4       : 4 random ph0 seeds in addition to FID-based estimate.
%                      Required when the large water peak can steer the solver away.
%   'penalty',0.5    : moderate negativity penalty.  Water-suppressed metabolomics
%                      legitimately has some negative excursions near ~4.7 ppm;
%                      a value of 1.0 over-penalises and distorts nearby signals.
% For standard (non-water-suppressed) 1H experiments, use default settings:
%   nmrData = nmr.processing.autoPhase(nmrData);
nmrData = nmr.processing.autoPhase(nmrData, 'method', 'abs', 'nStart', 4, 'penalty', 0.5);
% NOTE: Baseline method selection guide
%   'als'  (recommended) : data-adaptive, no prior knowledge of signal-free
%                          regions needed.  Safe for ANY 1H dataset.
%                          Tune 'lambda' (default 1e6, larger = smoother) if
%                          you see over- or under-correction.
%   'poly'+regions        : precise but regions MUST be verified signal-free
%                          for YOUR sample.  [-2 -1; 9.5 11] is valid only for
%                          H2O/D2O 1H metabolomics with no signals outside 0-9 ppm.
%                          (e.g. aromatic >9 ppm or organolithium <0 ppm: adjust)
%   'snip'                : AVOID for dense 1H — treats metabolite clusters as
%                          baseline and over-corrects.  Best for 13C/19F.
nmrData = nmr.processing.correctBaseline(nmrData, 'method', 'als');
% Alternative (when you know your signal-free regions):
%   nmrData = nmr.processing.correctBaseline(nmrData, 'method', 'poly', 'degree', 1, ...
%       'regions', [-2 -1; 9.5 11]);  % H2O/D2O metabolomics

%% 2b. ppm Calibration (optional but recommended)
% NOTE: ppm-axis calibration guide
%   loadBruker applies the Bruker O1 carrier offset automatically (CAL-02),
%   so the ppm axis is already centred at the irradiation frequency.
%   For water-suppressed metabolomics (noesypr1d, presat):
%     - Residual water appears near ~4.7–4.9 ppm  ← correct
%     - TSP/DSS reference appears near 0 ppm       ← correct
%   If the peaks look shifted, or to pin TSP exactly at 0 ppm, uncomment:
%
%   % Auto-locate TSP (singlet near 0 ppm) and calibrate:
%   tsp_mask = nmrData.spec.ppm > -1 & nmrData.spec.ppm < 0.5;
%   [~, ti]  = max(real(nmrData.spec.data(tsp_mask)));
%   p_tsp    = nmrData.spec.ppm(tsp_mask);
%   nmrData  = nmr.processing.setReference(nmrData, 0.0, 'peakPpm', p_tsp(ti));
%
%   % Manual alternative (if TSP is known to be at e.g. -0.12 ppm):
%   % nmrData = nmr.processing.setReference(nmrData, 0.0, 'peakPpm', -0.12);

% NOTE: pickPeaks settings for water-suppressed experiments (noesypr1d / presat / zgpr)
%   'excludeRegions',[4.2 5.2] : exclude the residual water ppm region when computing
%                                 the spectral maximum used as the minProm baseline.
%                                 The water peak itself can still be detected; only the
%                                 maxVal normalisation reference is affected.
%   'minProm',0.01             : default 1% threshold — safe once water region is excluded.
%                                 (Previously minProm=0.001 was needed as a workaround;
%                                  excludeRegions is the correct solution — S01-T1)
% For standard (non-water-suppressed) 1H experiments, use default settings:
%   nmrData = nmr.processing.pickPeaks(nmrData);
nmrData = nmr.processing.pickPeaks(nmrData, 'minProm', 0.01, 'excludeRegions', [4.2 5.2]);

%% 3. Visualize
nmr.visualization.plotFid(nmrData);
nmr.visualization.plotSpectrum1D(nmrData, 'PeakAnnotMaxN', 15);

%% 4. Export
runDir = nmr.pipeline.makeRunDir('Prefix', 'S01_bruker_1H');
nmr.visualization.exportFigure(gcf, fullfile(runDir, 'spectrum_1d.png'), 'Dpi', 300);
nmr.io.exportJson(nmrData, fullfile(runDir, 'nmrData.json'));
fprintf('[S-01] Results saved to: %s\n', runDir);

%% Verification checklist (manual)
%  [ ] printMeta: bf ~600 MHz, vendor='Bruker', nucleus='1H'
%  [ ] FID plot : decaying sinusoidal oscillation visible
%  [ ] Spectrum  : water-suppression dip around ~4.7 ppm; metabolite signals 0-9 ppm
%  [ ] Phase     : all peaks positive absorption mode
%  [ ] Baseline  : flat, no residual roll
%  [ ] Peak table: top-15 ppm values chemically reasonable
