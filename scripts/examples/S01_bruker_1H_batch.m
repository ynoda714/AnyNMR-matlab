%% S-01 Batch: 1H Basic Pipeline -- Multi-sample Bruker processing
%
% Processes multiple Bruker 1H 1D datasets in a single run, automatically
% selects a processing preset based on PULPROG, and produces:
%   - 4x4 subplot overview grid PNG  (first 16 samples, optional)
%   - Quality summary table printed to console
%   - Quality summary CSV in the run directory (optional)
%
% Typical use-case: metabolomics batch QC e.g. Xu et al. noesypr1d dataset.
%
% See also: S01_bruker_1H.m  (single-sample walkthrough with detailed notes)
%
% ===========================================================================
%% CONFIGURATION -- edit this section only
% ===========================================================================

% Root directory containing numbered sample sub-directories (1, 2, 3, ...)
BASE_DIR = "data/external/Xu et al. 1D NMR raw data";

% Sample IDs to process (sub-directory names relative to BASE_DIR).
% Default: evenly spread 30-sample selection from Xu et al. dataset.
SAMPLE_IDS = [1:5, 10, 15, 20, 25, 30, 35, 40, 45, 50, ...
              55, 60, 65, 70, 75, 80, 85, 90, 95, 100, ...
              101, 102, 105, 110, 115, 116, 117, 118, 119, 120];

% Preset override: '' = auto-detect from PULPROG (recommended).
%   'water_suppressed' -- noesypr1d / presat / zgpr experiments
%   'standard_1H'      -- zg / zg30 experiments
%   'high_res_1H'      -- high-resolution qNMR (narrow lb)
PRESET = '';

% Export options
EXPORT_CSV = true;   % write summary table to <runDir>/quality_summary.csv
PLOT_GRID  = true;   % produce 4x4 overview grid (first 16 processed samples)

% ===========================================================================
%% PRESET DEFINITIONS (do not edit unless adding a new preset)
% ===========================================================================

addpath(genpath("src"));

presets = struct();

presets.water_suppressed.lb               = 0.3;
presets.water_suppressed.autoPhaseMethod  = 'abs';
presets.water_suppressed.autoPhaseNStart  = 4;
presets.water_suppressed.autoPhasePenalty = 0.5;
presets.water_suppressed.excludeRegions   = [4.2 5.2];
presets.water_suppressed.minProm          = 0.01;

presets.standard_1H.lb               = 0.3;
presets.standard_1H.autoPhaseMethod  = 'deriv';
presets.standard_1H.autoPhaseNStart  = 2;
presets.standard_1H.autoPhasePenalty = 1.0;
presets.standard_1H.excludeRegions   = [];
presets.standard_1H.minProm          = 0.02;

presets.high_res_1H.lb               = 0.1;
presets.high_res_1H.autoPhaseMethod  = 'abs';
presets.high_res_1H.autoPhaseNStart  = 4;
presets.high_res_1H.autoPhasePenalty = 0.5;
presets.high_res_1H.excludeRegions   = [];
presets.high_res_1H.minProm          = 0.02;

% PULPROG keyword -> preset mapping (lower-case; first match wins)
pulprogMap = {
    'noesy',  'water_suppressed';
    'presat', 'water_suppressed';
    'zgpr',   'water_suppressed';
    'zg30',   'standard_1H';
    'zg',     'standard_1H';
};

% ===========================================================================
%% INITIALISE OUTPUT STRUCTURES
% ===========================================================================

nSamples = numel(SAMPLE_IDS);

sampleIdCol    = cell(nSamples, 1);
pulprogCol     = cell(nSamples, 1);
presetCol      = cell(nSamples, 1);
ph0Col         = nan(nSamples, 1);
ph1Col         = nan(nSamples, 1);
negIntRatioCol = nan(nSamples, 1);
nPeaksCol      = nan(nSamples, 1);
snrCol         = nan(nSamples, 1);
statusCol      = cell(nSamples, 1);

runDir = nmr.pipeline.makeRunDir('Prefix', 'S01_batch');
nmr.util.log.info('Batch run directory: %s', runDir);

% ===========================================================================
%% GRID FIGURE SETUP (if requested)
% ===========================================================================

if PLOT_GRID
    nGrid = min(nSamples, 16);
    nRows = ceil(sqrt(nGrid));
    nCols = ceil(nGrid / nRows);
    hFig  = figure('Name', 'S-01 Batch Overview', ...
                   'Units', 'pixels', 'Position', [50 50 1600 1200], ...
                   'Visible', 'off');
end

% ===========================================================================
%% MAIN LOOP
% ===========================================================================

nmr.util.log.info('Processing %d sample(s) from: %s', nSamples, BASE_DIR);

for iSample = 1:nSamples
    sid      = SAMPLE_IDS(iSample);
    dataPath = fullfile(BASE_DIR, num2str(sid));
    sampleIdCol{iSample} = num2str(sid);

    %% --- Load ---
    try
        nmrData = nmr.io.loadBruker(dataPath);
    catch ME
        nmr.util.log.warn('Sample %s: loadBruker failed (%s)', num2str(sid), ME.message);
        pulprogCol{iSample} = 'ERROR';
        presetCol{iSample}  = 'ERROR';
        statusCol{iSample}  = 'ERROR';
        continue;
    end

    %% --- PULPROG detection ---
    if isfield(nmrData.info, 'experiment') && ~isempty(nmrData.info.experiment)
        pulprog = lower(strtrim(nmrData.info.experiment));
    else
        pulprog = 'unknown';
    end
    pulprogCol{iSample} = pulprog;

    %% --- Preset selection ---
    if ~isempty(PRESET)
        chosenPreset = PRESET;
    else
        chosenPreset = 'standard_1H';   % default fallback
        for k = 1:size(pulprogMap, 1)
            if contains(pulprog, pulprogMap{k, 1})
                chosenPreset = pulprogMap{k, 2};
                break;
            end
        end
    end
    presetCol{iSample} = chosenPreset;
    ps = presets.(chosenPreset);

    %% --- Processing ---
    try
        nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', ps.lb);
        nmrData = nmr.processing.zeroFill(nmrData, 'factor', 2);
        nmrData = nmr.processing.doFFT(nmrData);
        nmrData = nmr.processing.autoPhase(nmrData, ...
            'method',  ps.autoPhaseMethod, ...
            'nStart',  ps.autoPhaseNStart, ...
            'penalty', ps.autoPhasePenalty);
        nmrData = nmr.processing.correctBaseline(nmrData, 'method', 'als');
        nmrData = nmr.processing.pickPeaks(nmrData, ...
            'minProm',        ps.minProm, ...
            'excludeRegions', ps.excludeRegions);
        nmrData = nmr.processing.estimateSNR(nmrData);
    catch ME
        nmr.util.log.warn('Sample %s: processing failed (%s)', num2str(sid), ME.message);
        statusCol{iSample} = 'ERROR';
        continue;
    end

    %% --- Extract quality metrics ---
    histOps = {nmrData.proc.history.operation};
    apIdx   = find(strcmp(histOps, 'autoPhase'), 1, 'last');
    if ~isempty(apIdx)
        ph0Col(iSample) = nmrData.proc.history(apIdx).params.ph0;
        ph1Col(iSample) = nmrData.proc.history(apIdx).params.ph1;
    end
    negIntRatioCol(iSample) = nmrData.proc.phase_quality.negative_integral_ratio;
    nPeaksCol(iSample)      = numel(nmrData.peaks.ppm);
    snrCol(iSample)         = nmrData.proc.snr;

    % Status assignment: WARN if quality is marginal
    if (negIntRatioCol(iSample) > 0.05) || (snrCol(iSample) < 5)
        statusCol{iSample} = 'WARN';
    else
        statusCol{iSample} = 'OK';
    end

    %% --- Grid subplot ---
    if PLOT_GRID && iSample <= nGrid
        figure(hFig);
        subplot(nRows, nCols, iSample);
        plot(nmrData.spec.ppm, real(nmrData.spec.data), 'k', 'LineWidth', 0.5);
        set(gca, 'XDir', 'reverse');
        xlim([0 10]);
        title(sprintf('%s [%s]', sampleIdCol{iSample}, chosenPreset), ...
              'FontSize', 7, 'Interpreter', 'none');
        xlabel('ppm', 'FontSize', 6);
        set(gca, 'YTick', []);
        box off;
    end

    nmr.util.log.progress(iSample, nSamples, 'samples');
end
fprintf('\n');

% ===========================================================================
%% EXPORT GRID FIGURE
% ===========================================================================

if PLOT_GRID
    gridPath = fullfile(runDir, 'overview_grid.png');
    exportgraphics(hFig, gridPath, 'Resolution', 150);
    close(hFig);
    nmr.util.log.info('Grid figure saved: %s', gridPath);
end

% ===========================================================================
%% QUALITY SUMMARY TABLE
% ===========================================================================

T = table( ...
    sampleIdCol, pulprogCol, presetCol, ...
    ph0Col,      ph1Col,     negIntRatioCol, ...
    nPeaksCol,   snrCol,     statusCol, ...
    'VariableNames', { ...
        'sampleId', 'pulprog', 'preset', ...
        'ph0_deg',  'ph1_deg', 'neg_int_ratio', ...
        'nPeaks',   'snr',     'status'});

nmr.util.log.print('\n=== Quality Summary (%d samples) ===\n', nSamples);
disp(T);

nOK   = sum(strcmp(T.status, 'OK'));
nWarn = sum(strcmp(T.status, 'WARN'));
nErr  = sum(strcmp(T.status, 'ERROR'));
nmr.util.log.print('OK: %d  WARN: %d  ERROR: %d\n', nOK, nWarn, nErr);

if EXPORT_CSV
    csvPath = fullfile(runDir, 'quality_summary.csv');
    writetable(T, csvPath);
    nmr.util.log.info('Summary CSV saved: %s', csvPath);
end

nmr.util.log.info('[S-01 Batch] Done. Results in: %s', runDir);
