%% AnyNMR — main_nmr.m
%  Single entry point for NMR data processing pipeline.
%  2D data: window, zero fill, 2D FFT, contour plot and export only
%  (phase, baseline and peak picking are 1D steps and are skipped).
%  Run each section with Ctrl+Enter (Run Section) in MATLAB Editor.
%
%  TARGET AUDIENCE : Graduate students and researchers (Tier 2)
%
%  3-TIER OVERVIEW
%    Tier 1 (first-time)  : scripts/quick_look.m  — one path change, press F5
%    Tier 2 (this file)   : main_nmr.m            — Quick Settings, per-section run, artifacts saved
%    Tier 3 (advanced)    : nmr.* APIs directly   — batch / ML / custom
%
%  See docs/function_reference.md for the API and the nmrData structure.

%% Section 1: Setup
addpath(genpath('src'));

% =========================================================
%  Quick Settings — Edit here then Run Section (Ctrl+Enter)
%  These override config/settings.json for interactive use.
% =========================================================
NMR_DATA_PATH         = '';        % data folder path; '' = use dialog
NMR_WINDOW            = 'em';      % 'em' | 'gm' | 'sine' | 'matched' | 'none'
NMR_LINE_BROAD        = 0.3;       % line broadening (Hz) for em / gm
NMR_AUTO_PHASE        = true;      % automatic phase correction after FFT
NMR_INTERACTIVE_PHASE = false;     % true = open slider UI after autoPhase
NMR_BASELINE          = 'none';    % 'none' | 'snip' | 'als' | 'poly'
NMR_PEAK_PICKING      = true;      % detect peaks (enables peak table in summary)
NMR_SHOW_FID          = true;      % true = show FID time-domain plot in Section 4
NMR_XLIM              = [];        % ppm range for spectrum plot, e.g. [0 10]; [] = full
NMR_PEAK_MAX_N        = 10;        % max peak labels shown in spectrum (tallest first)
NMR_PEAK_MIN_SPACING  = 0.05;     % min ppm gap between adjacent peak labels
% =========================================================

cfg = loadConfig();

% Apply Quick Settings overrides into cfg
if ~isempty(NMR_DATA_PATH);  cfg.input.data_path = NMR_DATA_PATH; end
cfg.processing.window_function    = NMR_WINDOW;
cfg.processing.line_broadening    = NMR_LINE_BROAD;
cfg.processing.auto_phase         = NMR_AUTO_PHASE;
cfg.processing.interactive_phase  = NMR_INTERACTIVE_PHASE;
cfg.processing.baseline_correction = NMR_BASELINE;
cfg.processing.peak_picking       = NMR_PEAK_PICKING;

nmr.util.log.info('=== AnyNMR ===');
nmr.util.log.info('Config: eval_mode=%s, vendor=%s', cfg.runtime.eval_mode, cfg.input.vendor);

%% Section 2: Load Data
dataPath = cfg.input.data_path;
if isempty(dataPath)
    % No path in config — ask for a JEOL file or a Bruker/Varian folder.
    % To skip the dialog, set input.data_path in config/settings.json
    % or export NMR_INPUT_DATA_PATH=<path> before launching MATLAB.
    choice = questdlg('Select data source type:', 'Select NMR data', ...
        'File (.jdf)', 'Folder (Bruker / Varian)', 'File (.jdf)');
    dataPath = 0;
    if strcmp(choice, 'File (.jdf)')
        [fileName, folderName] = uigetfile('*.jdf', 'Select JEOL data file');
        if ~isequal(fileName, 0)
            dataPath = fullfile(folderName, fileName);
        end
    elseif strcmp(choice, 'Folder (Bruker / Varian)')
        dataPath = uigetdir(pwd, 'Select NMR data folder (Bruker / Varian)');
    end
    if isequal(dataPath, 0)
        error('nmr:main:noDataPath', 'No data selected.');
    end
end

% Vendor auto-detection
vendor = cfg.input.vendor;
if strcmpi(vendor, 'auto')
    vendor = nmr.util.detectVendor(dataPath);
end

switch lower(vendor)
    case 'varian'
        nmrData = nmr.io.loadVarian(dataPath);
    case 'bruker'
        nmrData = nmr.io.loadBruker(dataPath);
    case 'jeol'
        nmrData = nmr.io.loadJeol(dataPath);
    otherwise
        error('nmr:main:unknownVendor', 'Unknown vendor: %s', vendor);
end

nmr.util.printMeta(nmrData);

%% Section 3: Processing
nmr.util.log.info('--- Processing pipeline ---');
is2D = nmrData.raw.dim == 2;

% 3a. Window function (apodization)
winType = '';
if isfield(cfg.processing, 'window_function')
    winType = cfg.processing.window_function;
end
% Map settings names to applyWindow type codes
winMap = struct('exponential','em', 'gaussian','gm', 'sine','sine', ...
               'em','em', 'gm','gm', 'matched','matched', ...
               'matched_filter','matched', 'none','');
if isfield(winMap, lower(winType))
    winType = winMap.(lower(winType));
end
if ~isempty(winType) && ~strcmpi(winType, 'none')
    switch lower(winType)
        case 'em'
            nmrData = nmr.processing.applyWindow(nmrData, 'em', ...
                'lb', cfg.processing.line_broadening);

        case 'gm'
            gmLb = cfg.processing.line_broadening;
            gmGf = cfg.processing.gaussian_broadening;
            nmrData = nmr.processing.applyWindow(nmrData, 'gm', ...
                'lb', gmLb, 'gf', gmGf);

        case 'sine'
            nmrData = nmr.processing.applyWindow(nmrData, 'sine');

        case 'matched'
            mLbScale = 1.0;
            if isfield(cfg.processing, 'matched_lb_scale')
                mLbScale = cfg.processing.matched_lb_scale;
            end

            mAuto = false;
            if isfield(cfg.processing, 'matched_lb_auto')
                mAuto = logical(cfg.processing.matched_lb_auto);
            end

            mCandidates = [0.5 0.75 1.0 1.25 1.5 2.0];
            if isfield(cfg.processing, 'matched_lb_candidates') && ...
                    isnumeric(cfg.processing.matched_lb_candidates) && ...
                    ~isempty(cfg.processing.matched_lb_candidates)
                mCandidates = cfg.processing.matched_lb_candidates;
            end

            mNoiseFrac = 0.05;
            if isfield(cfg.processing, 'matched_snr_noise_frac')
                mNoiseFrac = cfg.processing.matched_snr_noise_frac;
            end

            mObjective = 'snr_lw';
            if isfield(cfg.processing, 'matched_opt_objective')
                mObjective = cfg.processing.matched_opt_objective;
            end

            % 校正値 2026-03-27: 5実データ 1H を用い自然線幅中央値=2.20 Hz を測定。
            % lwRefHz=2.5 (中央値×1.15), lwPenaltyWeight=0.5 (2×lwRef で SNR 50% 減)。
            % スコア式は乗算形式 snr/(1+w*penalty) を採用 (加算形式は SNR スケール不変ではない)。
            mLwPenalty = 0.5;
            if isfield(cfg.processing, 'matched_lw_penalty_weight')
                mLwPenalty = cfg.processing.matched_lw_penalty_weight;
            end

            mLwRefHz = 2.5;  % 2026-03-27 校正: 2.20 Hz × 1.15
            if isfield(cfg.processing, 'matched_lw_ref_hz')
                mLwRefHz = cfg.processing.matched_lw_ref_hz;
            end

            mStat = 'median';
            if isfield(cfg.processing, 'matched_stat')
                mStat = cfg.processing.matched_stat;
            end

            hasExplicitT2 = isfield(cfg.processing, 'matched_t2star') && ...
                isnumeric(cfg.processing.matched_t2star) && ...
                isscalar(cfg.processing.matched_t2star) && ...
                isfinite(cfg.processing.matched_t2star) && ...
                cfg.processing.matched_t2star > 0;

            if hasExplicitT2
                if mAuto
                    opt = nmr.processing.optimizeMatchedLbScale(nmrData, ...
                        't2star', cfg.processing.matched_t2star, ...
                        'lbCandidates', mCandidates, ...
                        'zeroFillFactor', cfg.processing.zero_fill_factor, ...
                        'autoPhase', cfg.processing.auto_phase, ...
                        'noiseFrac', mNoiseFrac, ...
                        'objective', mObjective, ...
                        'lwPenaltyWeight', mLwPenalty, ...
                        'lwRefHz', mLwRefHz);
                    mLbScale = opt.best_lb_scale;
                end

                nmrData = nmr.processing.applyWindow(nmrData, 'matched', ...
                    't2star', cfg.processing.matched_t2star, ...
                    'lbScale', mLbScale, ...
                    'stat', mStat);

                if mAuto
                    nmrData.proc.matched_opt = opt;
                end
            else
                error('nmr:main:matchedNeedsT2star', ...
                    ['window_function=''matched'' requires processing.matched_t2star in settings ', ...
                    '(main pipeline applies window before FFT/fitPeaks).']);
            end

        otherwise
            error('nmr:main:unknownWindow', 'Unknown window_function: %s', winType);
    end
end

% 3b. Zero fill
if isfield(cfg.processing, 'zero_fill_factor') && cfg.processing.zero_fill_factor > 1
    nmrData = nmr.processing.zeroFill(nmrData, 'factor', cfg.processing.zero_fill_factor);
end

% 3c. FFT
if is2D
    nmrData = nmr.processing.doFFT2D(nmrData);
else
    nmrData = nmr.processing.doFFT(nmrData);
end

% 3d. Phase correction
if ~is2D && isfield(cfg.processing, 'auto_phase') && cfg.processing.auto_phase
    nmrData = nmr.processing.autoPhase(nmrData);
end

% 3d-i. Interactive phase (opens slider UI)
if ~is2D && isfield(cfg.processing, 'interactive_phase') && cfg.processing.interactive_phase
    nmrData = nmr.processing.interactivePhase(nmrData);
end

% 3e. Baseline correction
% Quick Settings value (NMR_BASELINE) has already been written to cfg.processing.baseline_correction.
if ~is2D && isfield(cfg.processing, 'baseline_correction') && ~strcmpi(cfg.processing.baseline_correction, 'none')
    bcMethod = cfg.processing.baseline_correction;  % 'poly' | 'als' | 'snip'
    switch lower(bcMethod)
        case 'als'
            bcLambda = 1e6;
            if isfield(cfg.processing, 'baseline_als_lambda')
                bcLambda = cfg.processing.baseline_als_lambda;
            end
            bcP = 0.01;
            if isfield(cfg.processing, 'baseline_als_p_asym')
                bcP = cfg.processing.baseline_als_p_asym;
            end
            nmrData = nmr.processing.correctBaseline(nmrData, ...
                'method', 'als', 'lambda', bcLambda, 'p_asym', bcP);
        case 'snip'
            bcNiter = 50;
            if isfield(cfg.processing, 'baseline_snip_niter')
                bcNiter = cfg.processing.baseline_snip_niter;
            end
            nmrData = nmr.processing.correctBaseline(nmrData, ...
                'method', 'snip', 'niter', bcNiter);
        otherwise  % 'poly' or legacy boolean-style
            nmrData = nmr.processing.correctBaseline(nmrData, ...
                'degree', cfg.processing.baseline_order);
    end
end

% 3f. Peak picking
if ~is2D && isfield(cfg.processing, 'peak_picking') && cfg.processing.peak_picking
    nmrData = nmr.processing.pickPeaks(nmrData);
end

% 3g. Peak fitting (Lorentzian / pseudo-Voigt)
%     Requires: peak_picking = true already run above, Curve Fitting Toolbox
if ~is2D && isfield(cfg.processing, 'peak_fitting') && cfg.processing.peak_fitting
    fitModel = 'lorentzian';
    if isfield(cfg.processing, 'peak_fitting_model')
        fitModel = cfg.processing.peak_fitting_model;
    end
    nmrData = nmr.processing.fitPeaks(nmrData, 'model', fitModel);
end

nmr.util.log.info('Processing complete: %d history entries', numel(nmrData.proc.history));

%% Section 4: Visualization
% 4a. FID time-domain plot (measurement quality check)
if NMR_SHOW_FID
    fidFig = figure('Tag', 'nmr_fid_plot');
    nmr.visualization.plotFid(nmrData, 'Parent', axes(fidFig));
end

% 4b. Plot spectrum (1D) or contour (2D)
if nmrData.raw.dim == 2
    nmr.visualization.plotContour2D(nmrData);
else
    nmr.visualization.plotSpectrum1D(nmrData, ...
        'XLim',               NMR_XLIM, ...
        'PeakAnnotMaxN',      NMR_PEAK_MAX_N, ...
        'PeakAnnotMinSpacing', NMR_PEAK_MIN_SPACING);
end

% 4c. Formatted summary -----------------------------------------------
%     Designed as a readable starting point for students:
%       - Undergrad: verify instrument / nucleus / S·N before peak assignment
%       - Grad:      check phase / S/N / peaks before integration / qNMR
ppmRange = nmrData.params.sw_hz / nmrData.params.bf;
nmr.util.log.print('');
nmr.util.log.print('================================================');
nmr.util.log.print('  NMR Spectrum Summary');
nmr.util.log.print('================================================');
nmr.util.log.print('  Vendor  : %-10s  Nucleus : %s @ %.1f MHz', ...
    nmrData.info.vendor, nmrData.params.nucleus, nmrData.params.bf);
if isfield(nmrData.params, 'solvent') && ~isempty(nmrData.params.solvent)
    nmr.util.log.print('  Solvent : %s', nmrData.params.solvent);
end
nmr.util.log.print('  SW      : %.1f Hz  /  %.2f ppm', ...
    nmrData.params.sw_hz, ppmRange);
nmr.util.log.print('  Points  : %d', nmrData.params.npts);
if nmrData.proc.isPhased
    nmr.util.log.print('  Phase   : ph0 = %.2f°   ph1 = %.2f°', ...
        nmrData.proc.ph0, nmrData.proc.ph1);
end
if isfield(nmrData.proc, 'snr') && isnumeric(nmrData.proc.snr) && ~isnan(nmrData.proc.snr)
    nmr.util.log.print('  S/N     : %.1f', nmrData.proc.snr);
end

% 4d. Peak table (requires peak_picking: true in settings.json)
if isfield(nmrData, 'peaks') && isfield(nmrData.peaks, 'ppm') && ~isempty(nmrData.peaks.ppm)
    nPeaks = numel(nmrData.peaks.ppm);
    nmr.util.log.print('------------------------------------------------');
    nmr.util.log.print('  Peaks : %d detected', nPeaks);
    nmr.util.log.print('  %4s  %8s  %12s  %9s', '#', 'ppm', 'Height', 'FWHM(ppm)');
    nShow = min(20, nPeaks);
    for k = 1:nShow
        nmr.util.log.print('  %4d  %8.3f  %12.3e  %9.4f', ...
            k, nmrData.peaks.ppm(k), nmrData.peaks.height(k), nmrData.peaks.width(k));
    end
    if nPeaks > 20
        nmr.util.log.print('  ... (%d more peaks not shown)', nPeaks - 20);
    end
end

% 4e. Phase quality diagnostic
if isfield(nmrData.proc, 'phase_quality')
    pq = nmrData.proc.phase_quality;
    negRatio = 0;
    if isfield(pq, 'negative_integral_ratio'); negRatio = pq.negative_integral_ratio; end
    if negRatio > 0.10
        nmr.util.log.print('------------------------------------------------');
        nmr.util.log.print('  *** Phase Warning ***');
        nmr.util.log.print('  Negative integral ratio = %.2f (threshold 0.10).', negRatio);
        nmr.util.log.print('  Spectrum may be mis-phased. Options:');
        nmr.util.log.print('  1) Set NMR_INTERACTIVE_PHASE = true in Section 1 and re-run.');
        nmr.util.log.print('  >> NMR_INTERACTIVE_PHASE = true');
        nmr.util.log.print('  2) Open slider UI directly:');
        nmr.util.log.print('  >> nmrData = nmr.processing.interactivePhase(nmrData);');
    end
end

% 4f. S/N and peak count diagnostics
if isfield(nmrData.proc, 'snr') && isnumeric(nmrData.proc.snr) && isfinite(nmrData.proc.snr)
    if nmrData.proc.snr < 10
        nmr.util.log.print('------------------------------------------------');
        nmr.util.log.print('  *** S/N Warning: %.1f (< 10) ***', nmrData.proc.snr);
        nmr.util.log.print('  Spectrum may be too noisy for reliable integration.');
        nmr.util.log.print('  Consider: more scans, longer acquisition time, or different solvent.');
    end
end
if NMR_PEAK_PICKING && ~is2D
    if ~(isfield(nmrData, 'peaks') && isfield(nmrData.peaks, 'ppm') && ~isempty(nmrData.peaks.ppm))
        nmr.util.log.print('------------------------------------------------');
        nmr.util.log.print('  *** No peaks detected ***');
        nmr.util.log.print('  Check: (1) phase correction, (2) ppm range, (3) peak threshold.');
        nmr.util.log.print('  >> nmrData = nmr.processing.interactivePhase(nmrData);');
    end
end

nmr.util.log.print('================================================');
if ~is2D
    if ~NMR_PEAK_PICKING
        nmr.util.log.print('  Tip: set NMR_PEAK_PICKING = true in Section 1 to see peak table.');
    end
    nmr.util.log.print('  Useful commands (copy one line at a time into Command Window):');
    nmr.util.log.print('  >> nmrData = nmr.processing.interactivePhase(nmrData);');
    nmr.util.log.print('  >> nmrData = nmr.processing.integrate(nmrData, [7.2 7.6; 3.3 3.5]);');
    nmr.util.log.print('  >> nmrData = nmr.processing.correctBaseline(nmrData, ''method'', ''snip'');');
    nmr.util.log.print('  >> nmr.visualization.plotSpectrum1D(nmrData, ''XLim'', [0 10]);');
    nmr.util.log.print('================================================');
end
nmr.util.log.print('');

%% Section 5: Export
% Create timestamped run directory; all artifacts go here.
runDir = nmr.pipeline.makeRunDir();

% Save nmrData struct
save(fullfile(runDir, 'nmrData.mat'), 'nmrData', '-v7.3');

% Export spectrum figure (1D or 2D)
specFig = findobj('Type', 'figure', '-regexp', 'Name', '');
% Find the most recently created figure that is not a FID plot
allFigs = findall(0, 'Type', 'figure');
if ~isempty(allFigs)
    % Export the front-most (last created) spectrum figure
    nmr.visualization.exportFigure(allFigs(1), fullfile(runDir, 'spectrum'));
end

% Export FID figure if it was shown
if NMR_SHOW_FID
    fidFigs = findall(0, 'Type', 'figure', 'Tag', 'nmr_fid_plot');
    if ~isempty(fidFigs)
        nmr.visualization.exportFigure(fidFigs(1), fullfile(runDir, 'fid_plot'));
    end
end

% run_meta.json
meta.timestamp     = datestr(now, 'yyyy-mm-dd HH:MM:SS');  %#ok<TNOW1,DATST>
meta.vendor        = nmrData.info.vendor;
meta.source_path   = nmrData.info.source_path;
meta.nucleus       = nmrData.params.nucleus;
meta.npts          = nmrData.params.npts;
meta.bf_mhz        = nmrData.params.bf;
meta.sw_hz         = nmrData.params.sw_hz;
meta.isFT          = nmrData.proc.isFT;
meta.ph0           = nmrData.proc.ph0;
meta.ph1           = nmrData.proc.ph1;
fid = fopen(fullfile(runDir, 'run_meta.json'), 'w');
fprintf(fid, '%s\n', jsonencode(meta));
fclose(fid);

nmr.util.log.info('Artifacts saved to: %s', runDir);
nmr.util.log.info('=== Pipeline complete ===');

