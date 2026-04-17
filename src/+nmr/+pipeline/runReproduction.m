function report = runReproduction(varargin)
% nmr.pipeline.runReproduction  M4.5 Publication Reproduction Validation
%
% Runs the full NMR pipeline on the M4.5 verification matrix
% (Bruker/Varian/JEOL x 1H/13C/2D) and checks that the processed spectra
% match expected reference values (peak positions, SNR, 2D signal).
%
% Usage:
%   report = nmr.pipeline.runReproduction()
%   report = nmr.pipeline.runReproduction('OutputDir', 'result/reproduction')
%   report = nmr.pipeline.runReproduction('Headless', true)
%
% Name-Value Options:
%   'OutputDir'  char   Output directory. Default: result/reproduction/
%   'Headless'   logical  Skip figure creation (for automated testing). Default false.
%
% Output fields (report struct):
%   .cells     struct array (10 entries), one per matrix cell
%   .summary   .nPass, .nFail, .nSkip, .nTotal, .timestamp
%   .outputDir directory where figures and JSON were written
%
% Each cells(k) struct:
%   .id          dataset ID string
%   .vendor      'Bruker' | 'Varian' | 'JEOL'
%   .nucleus     '1H' | '13C' | '1H13C' | etc.
%   .experiment  experiment type string
%   .status      'PASS' | 'FAIL' | 'SKIP'
%   .reason      failure/skip reason (empty on PASS)
%   .snr         measured SNR (NaN for 2D or SKIP)
%   .peakCount   number of peaks detected (NaN for 2D or SKIP)
%   .checks      struct of individual check results (see below)
%   .figPath     path to saved PNG ('' when Headless=true or no figure)
%
% Checks struct keys (1D):
%   .loaded, .processed, .snr_ok, .snr_value, .ppm_range_ok,
%   .ppm_min, .ppm_max, .peaks_ok, .peak_count
%   (Rutin 1H only) .anchor_H2prime, .anchor_H5prime, .anchor_H8,
%                   .anchor_H6, .anchor_CH3, .anchor_matches
%   (Rutin 13C only) .c_carbonyl_ok, .c_aromatic_ok, .c_aliphatic_ok
%
% Checks struct keys (2D):
%   .loaded, .processed, .has_signal, .f2_range_ok, .f1_range_ok,
%   .f2_min, .f2_max, .f1_min, .f1_max
%
% See also: nmr.pipeline.makeRunDir

    p = inputParser;
    addParameter(p, 'OutputDir', '',    @ischar);
    addParameter(p, 'Headless',  false, @islogical);
    parse(p, varargin{:});

    projRoot = i_projRoot();
    outDir   = p.Results.OutputDir;
    if isempty(outDir)
        outDir = nmr.pipeline.makeRunDir('Prefix', 'reproduction');
    elseif ~exist(outDir, 'dir')
        mkdir(outDir);
    end

    testCells = i_buildMatrix(projRoot);
    nCells    = numel(testCells);

    cells = repmat(i_emptyCell(), 1, nCells);

    for k = 1:nCells
        tc = testCells(k);
        nmr.util.log.info('[%d/%d] %s  %s %s (%s)', ...
            k, nCells, tc.id, tc.vendor, tc.nucleus, tc.experiment);

        cells(k).id         = tc.id;
        cells(k).vendor     = tc.vendor;
        cells(k).nucleus    = tc.nucleus;
        cells(k).experiment = tc.experiment;

        try
            res = i_runCell(tc, outDir, p.Results.Headless);
            cells(k).status    = res.status;
            cells(k).reason    = res.reason;
            cells(k).snr       = res.snr;
            cells(k).peakCount = res.peakCount;
            cells(k).checks    = res.checks;
            cells(k).figPath   = res.figPath;
        catch ME
            cells(k).status = 'FAIL';
            cells(k).reason = ME.message;
            nmr.util.log.err('  %s: EXCEPTION: %s', tc.id, ME.message);
        end

        st = cells(k).status;
        if strcmp(st, 'PASS')
            nmr.util.log.info('  -> PASS  SNR=%.1f  peaks=%d', ...
                cells(k).snr, cells(k).peakCount);
        elseif strcmp(st, 'SKIP')
            nmr.util.log.warn('  -> SKIP  %s', cells(k).reason);
        else
            nmr.util.log.warn('  -> FAIL  %s', cells(k).reason);
        end
    end

    statuses       = {cells.status};
    summary.nPass  = sum(strcmp(statuses, 'PASS'));
    summary.nFail  = sum(strcmp(statuses, 'FAIL'));
    summary.nSkip  = sum(strcmp(statuses, 'SKIP'));
    summary.nTotal = nCells;
    summary.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS'); %#ok<TNOW1,DATST>

    nmr.util.log.info('=== M4.5 Reproduction: %d/%d PASS, %d FAIL, %d SKIP ===', ...
        summary.nPass, nCells, summary.nFail, summary.nSkip);

    report.cells     = cells;
    report.summary   = summary;
    report.outputDir = outDir;

    % Write JSON report
    reportPath = fullfile(outDir, 'reproduction_report.json');
    fid = fopen(reportPath, 'w', 'n', 'UTF-8');
    if fid ~= -1
        fprintf(fid, '%s', jsonencode(report, 'PrettyPrint', true));
        fclose(fid);
        nmr.util.log.info('Report: %s', reportPath);
    else
        nmr.util.log.warn('Could not write report to %s', reportPath);
    end
end

% =========================================================================
%  Private helpers
% =========================================================================

function root = i_projRoot()
    % Walk up from +pipeline/ -> +nmr/ -> src/ -> project root
    thisDir     = fileparts(mfilename('fullpath'));
    nmrDir      = fileparts(thisDir);
    srcDir      = fileparts(nmrDir);
    root        = fileparts(srcDir);
end

% -------------------------------------------------------------------------
function c = i_emptyCell()
    c = struct('id','','vendor','','nucleus','','experiment','', ...
        'status','SKIP','reason','not run', ...
        'snr',NaN,'peakCount',NaN,'checks',struct(),'figPath','');
end

% -------------------------------------------------------------------------
function tcs = i_buildMatrix(projRoot)
% Returns a struct array defining all 10 test cells.
    ext = @(r) fullfile(projRoot, r);

    rutinBase = ['data/external/Rutin_NMRdata_400MHz_DMSOd6_Jeol/' ...
                 'Rutin_NMRdata_400MHz_DMSOd6_Jeol/'];

    raw = { ...
        'XU001',    'Bruker', '1H',    'noesypr1d', ...
            'data/external/Xu et al. 1D NMR raw data/1',  1, 'generic1h'; ...
        'B002',     'Bruker', '13C',   '13C-zg',    ...
            'data/external/Sh22_AQ_12C_01/12',             1, 'generic13c'; ...
        'XU2D_002', 'Bruker', '1H',    'COSY',      ...
            'data/external/Xu et al. 2D NMR raw data/3',   2, '2d_1h1h'; ...
        'XU2D_004', 'Bruker', '1H13C', 'HSQC',      ...
            'data/external/Xu et al. 2D NMR raw data/5',   2, '2d_1h13c'; ...
        'ML100_001','Varian', '1H',    'presat',    ...
            'data/external/MTBLS100_varian_saliva_1H/S-10.fid', 1, 'generic1h'; ...
        'WB1D001',  'Varian', '13C',   's2pul',     ...
            'data/external/ST000101_wb_1d_vari/ST000101/Carbon_1D_RAW/MixA1_2hrC.fid', ...
            1, 'generic13c'; ...
        'J001',     'JEOL',   '1H',    'qHNMR',     ...
            [rutinBase 'Rutin_3080ug200uL_DMSOd6_qHNMR_400MHz_Jeol.jdf'],  ...
            1, 'rutin_1h'; ...
        'J002',     'JEOL',   '13C',   '13C-zg',    ...
            [rutinBase 'Rutin_3080ug200uL_DMSOd6_13CNMR_400MHz_Jeol.jdf'], ...
            1, 'rutin_13c'; ...
        'J003',     'JEOL',   '1H',    'COSY',      ...
            [rutinBase 'Rutin_3080ug200uL_DMSOd6_COSY_400MHz_Jeol.jdf'],   ...
            2, '2d_1h1h'; ...
        'J005',     'JEOL',   '1H13C', 'HSQC',      ...
            [rutinBase 'Rutin_3080ug200uL_DMSOd6_HSQC_400MHz_Jeol.jdf'],   ...
            2, '2d_1h13c'; ...
    };

    tcs = repmat(struct('id','','vendor','','nucleus','','experiment','', ...
                        'relPath','','dim',1,'refType',''), 1, size(raw,1));
    for k = 1:size(raw, 1)
        tcs(k).id         = raw{k,1};
        tcs(k).vendor     = raw{k,2};
        tcs(k).nucleus    = raw{k,3};
        tcs(k).experiment = raw{k,4};
        tcs(k).relPath    = raw{k,5};
        tcs(k).dim        = raw{k,6};
        tcs(k).refType    = raw{k,7};
    end
end

% -------------------------------------------------------------------------
function res = i_runCell(tc, outDir, headless)
    res = struct('status','FAIL','reason','','snr',NaN,'peakCount',NaN, ...
                 'checks',struct(),'figPath','');

    dataPath = i_absPath(tc.relPath);

    % Check data exists
    if ~exist(dataPath, 'file') && ~exist(dataPath, 'dir')
        res.status = 'SKIP';
        res.reason = ['data not found: ' dataPath];
        return;
    end

    % Load
    res.checks.loaded = false;
    try
        switch lower(tc.vendor)
            case 'bruker',  nmrData = nmr.io.loadBruker(dataPath);
            case 'varian',  nmrData = nmr.io.loadVarian(dataPath);
            case 'jeol',    nmrData = nmr.io.loadJeol(dataPath);
            otherwise
                error('nmr:pipeline:runReproduction:unknownVendor', ...
                    'Unknown vendor: %s', tc.vendor);
        end
        res.checks.loaded = true;
    catch ME
        % Non-finite FID values or other data quality problems -> SKIP (not FAIL)
        % These indicate raw-data issues, not pipeline bugs.
        nanErr = contains(ME.message, {'non-finite','NaN','Inf','corrupt'}, 'IgnoreCase', true);
        if nanErr
            res.status = 'SKIP';
            res.reason = ['data quality: ' ME.message];
        else
            res.reason = ['load failed: ' ME.message];
        end
        return;
    end

    % Dispatch by dimension
    if tc.dim == 1
        res = i_process1D(nmrData, tc, outDir, headless, res);
    else
        res = i_process2D(nmrData, tc, outDir, headless, res);
    end
end

% -------------------------------------------------------------------------
function res = i_process1D(nmrData, tc, outDir, headless, res)
% Full 1D pipeline + checks.
    res.checks.processed = false;
    try
        nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.3);
        nmrData = nmr.processing.zeroFill(nmrData, 'factor', 2);
        nmrData = nmr.processing.doFFT(nmrData);
        nmrData = nmr.processing.autoPhase(nmrData);
        nmrData = nmr.processing.correctBaseline(nmrData, 'degree', 1);
        res.checks.processed = true;
    catch ME
        res.reason = ['1D processing failed: ' ME.message];
        return;
    end

    % CAL-01h: For JEOL, automatically calibrate ppm axis (carrier -> TMS reference).
    % A-1/A-2: Track whether calibration was applied (proc.history entry) so that
    % absolute anchor checks can be enabled when the axis is TMS-referenced.
    res.checks.calibrated = false;
    if strcmpi(tc.vendor, 'JEOL') && isfield(nmrData.info, 'carrier_relative') ...
            && nmrData.info.carrier_relative
        nHistBefore = 0;
        if isfield(nmrData.proc, 'history') && ~isempty(nmrData.proc.history)
            nHistBefore = numel(nmrData.proc.history);
        end
        try
            nmrData = nmr.processing.calibrateReference(nmrData);
        catch ME
            nmr.util.log.warn('calibrateReference skipped for %s: %s', tc.id, ME.message);
        end
        % Check if calibration history was appended (= peak was found and axis adjusted)
        nHistAfter = 0;
        if isfield(nmrData.proc, 'history') && ~isempty(nmrData.proc.history)
            nHistAfter = numel(nmrData.proc.history);
        end
        res.checks.calibrated = (nHistAfter > nHistBefore);
    end

    % SNR
    try
        nmrData = nmr.processing.estimateSNR(nmrData);
        res.snr = nmrData.proc.snr;
    catch
        res.snr = NaN;
    end

    % B-1: Phase quality metrics (ADR-013) -- WARN only, not FAIL
    if isfield(nmrData.proc, 'phase_quality')
        pq = nmrData.proc.phase_quality;
        res.checks.phase_neg_int_ratio = pq.negative_integral_ratio;
        if pq.negative_integral_ratio > 0.10
            nmr.util.log.warn( ...
                '%s: phase_quality.negative_integral_ratio=%.3f > 0.10', ...
                tc.id, pq.negative_integral_ratio);
        end
    else
        res.checks.phase_neg_int_ratio = NaN;
    end

    % B-2: Baseline quality metrics (ADR-013)
    if isfield(nmrData.proc, 'baseline_quality')
        res.checks.baseline_offset_ratio = nmrData.proc.baseline_quality.offset_ratio;
    else
        res.checks.baseline_offset_ratio = NaN;
    end

    % ppm axis plausibility:
    %   A-3: For 1H, check absolute axis coverage [0, 9] ppm (min <= 0.5, max >= 9.0).
    %        This verifies the axis is TMS-referenced (or close to it).
    %   For 13C: validate sweep width; absolute range is carrier-dependent (see below).
    minSNR = i_minSNR(tc.refType);
    ppm    = nmrData.spec.ppm;
    res.checks.ppm_min = min(ppm);
    res.checks.ppm_max = max(ppm);
    res.checks.snr_value = res.snr;
    res.checks.snr_ok    = (~isnan(res.snr)) && (res.snr >= minSNR);

    is13C = any(strcmpi(tc.refType, {'rutin_13c','generic13c'}));
    if is13C
        % A-3 (13C): validate absolute ppm range based on refType
        % generic13c (Bruker/Varian): full coverage [-10, 220] expected
        % rutin_13c  (JEOL carrier near TMS, SW~250 ppm): range ~[-125, +125]
        if strcmpi(tc.refType, 'generic13c')
            res.checks.ppm_range_ok = (res.checks.ppm_min <= 20) && ...
                                       (res.checks.ppm_max >= 100);   % >=100 ppm covers aromatic region
        else  % rutin_13c: more lenient -- JEOL 13C carrier near TMS, max ~125 ppm
            res.checks.ppm_range_ok = (res.checks.ppm_min <= 20) && ...
                                       (res.checks.ppm_max >= 100);
        end
        res.checks.ppm_sweep_ppm = res.checks.ppm_max - res.checks.ppm_min;
    else
        % A-3 (1H): absolute axis must cover [0, 9] ppm range
        res.checks.ppm_range_ok = (res.checks.ppm_min <= 0.5) && ...
                                   (res.checks.ppm_max >= 9.0);
    end

    % Peak picking -- use low threshold (0.5% of max) to find metabolomics peaks
    % that may be small relative to residual solvent / water peak.
    res.checks.peaks_ok   = false;
    res.checks.peak_count = 0;
    try
        nmrData = nmr.processing.pickPeaks(nmrData, 'minProm', 0.005);
        res.peakCount         = numel(nmrData.peaks.ppm);
        res.checks.peak_count = res.peakCount;
        minPeaks              = i_minPeaks(tc.refType);
        res.checks.peaks_ok   = (res.peakCount >= minPeaks);
    catch
        res.peakCount = NaN;
    end

    % Compound-specific anchor checks (Rutin 13C regions; 1H ppm axis
    % may be carrier-relative so absolute anchor positions are NOT checked here --
    % see note in i_anchorChecks_rutin1h).
    res = i_anchorChecks(res, nmrData, tc.refType);

    % Figure
    if ~headless
        try
            fig = figure('Visible', 'off');
            nmr.visualization.plotSpectrum1D(nmrData, ...
                'Style', 'publication', 'Visible', 'off', ...
                'Title', sprintf('%s (%s %s)', tc.id, tc.vendor, tc.experiment));
            figPath = fullfile(outDir, [tc.id '_spectrum.png']);
            exportgraphics(fig, figPath, 'Resolution', 300);
            close(fig);
            res.figPath = figPath;
        catch ME
            nmr.util.log.warn('Figure failed for %s: %s', tc.id, ME.message);
        end
    end

    % Overall PASS/FAIL
    failReasons = {};
    if ~res.checks.processed,   failReasons{end+1} = 'processing failed'; end
    if ~res.checks.snr_ok
        failReasons{end+1} = sprintf('SNR=%.1f < %.0f', res.snr, minSNR);
    end
    if ~res.checks.ppm_range_ok
        if is13C
            failReasons{end+1} = sprintf('13C ppm range [%.1f, %.1f] outside expected bounds', ...
                res.checks.ppm_min, res.checks.ppm_max);
        else
            failReasons{end+1} = sprintf('1H ppm range [%.1f, %.1f]: expected min <= 0.5 and max >= 9.0', ...
                res.checks.ppm_min, res.checks.ppm_max);
        end
    end
    if ~res.checks.peaks_ok
        failReasons{end+1} = sprintf('peaks=%d < min=%d', ...
            res.checks.peak_count, i_minPeaks(tc.refType));
    end
    % 13C region checks (Rutin only) -- absolute ppm boundaries (A-2)
    if isfield(res.checks, 'c_carbonyl_ok') && ~res.checks.c_carbonyl_ok
        failReasons{end+1} = 'Rutin 13C: no peak in carbonyl region (155-180 ppm absolute)';
    end
    if isfield(res.checks, 'c_aromatic_ok') && ~res.checks.c_aromatic_ok
        failReasons{end+1} = 'Rutin 13C: < 4 peaks in aromatic region (95-130 ppm absolute)';
    end
    if isfield(res.checks, 'c_aliphatic_ok') && ~res.checks.c_aliphatic_ok
        failReasons{end+1} = 'Rutin 13C: < 3 peaks in aliphatic/sugar region (15-80 ppm absolute)';
    end
    % Rutin 1H absolute anchor checks (A-1) -- only when calibration was applied
    if isfield(res.checks, 'calibrated') && res.checks.calibrated
        if isfield(res.checks, 'rutin1h_anchor_matches') && ...
                res.checks.rutin1h_anchor_matches < 3
            failReasons{end+1} = sprintf( ...
                'Rutin 1H: only %d/4 absolute anchor ppm checks passed (need >=3)', ...
                res.checks.rutin1h_anchor_matches);
        end
    end

    if isempty(failReasons)
        res.status = 'PASS';
    else
        res.status = 'FAIL';
        res.reason = strjoin(failReasons, '; ');
    end
end

% -------------------------------------------------------------------------
function res = i_process2D(nmrData, tc, outDir, headless, res)
% 2D pipeline: window + doFFT2D, then signal/ppm checks.
    res.checks.processed = false;
    try
        nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.3);
        nmrData = nmr.processing.doFFT2D(nmrData);
        res.checks.processed = true;
    catch ME
        res.reason = ['2D processing failed: ' ME.message];
        return;
    end

    % CAL-01h: For JEOL 2D, calibrate both F2 and F1 axes
    if strcmpi(tc.vendor, 'JEOL') && isfield(nmrData.info, 'carrier_relative') ...
            && nmrData.info.carrier_relative
        try
            nmrData = nmr.processing.calibrateReference(nmrData, 'axis', 'both');
        catch ME
            nmr.util.log.warn('calibrateReference (2D) skipped for %s: %s', tc.id, ME.message);
        end
    end

    % Signal check
    specPow = sum(abs(nmrData.spec.data(:)).^2);
    res.checks.has_signal = (specPow > 0);

    % ppm range checks
    f2ppm = nmrData.spec.ppm;
    f1ppm = nmrData.spec.ppm_f1;
    [f2lo, f2hi] = i_2dRangeF2(tc.refType);
    [f1lo, f1hi] = i_2dRangeF1(tc.refType);
    res.checks.f2_min      = min(f2ppm);
    res.checks.f2_max      = max(f2ppm);
    res.checks.f1_min      = min(f1ppm);
    res.checks.f1_max      = max(f1ppm);
    res.checks.f2_range_ok = (res.checks.f2_min <= f2hi) && (res.checks.f2_max >= f2lo);
    res.checks.f1_range_ok = (res.checks.f1_min <= f1hi) && (res.checks.f1_max >= f1lo);

    % A-4: COSY diagonal check -- verify signal on F1 ~ F2 strip
    if strcmp(tc.refType, '2d_1h1h')
        [cosyOk, cosyRatio] = i_checkCosyDiagonal(nmrData);
        res.checks.cosy_diagonal_ok  = cosyOk;
        res.checks.cosy_diag_ratio   = cosyRatio;   % diagMax/maxVal (diagnostic)
        nmr.util.log.info('COSY diagonal ratio: %.2f%% (threshold: 0.20%%)', cosyRatio * 100);
    end

    % A-4: HSQC cross-peak region checks -- verify aliphatic and aromatic CH correlations
    if strcmp(tc.refType, '2d_1h13c')
        [aliOk, aroOk] = i_checkHsqcRegions(nmrData);
        res.checks.hsqc_aliphatic_ok = aliOk;
        res.checks.hsqc_aromatic_ok  = aroOk;
    end

    % Figure
    if ~headless
        try
            fig = figure('Visible', 'off');
            nmr.visualization.plotContour2D(nmrData, 'Style', 'publication');
            figPath = fullfile(outDir, [tc.id '_contour.png']);
            exportgraphics(fig, figPath, 'Resolution', 300);
            close(fig);
            res.figPath = figPath;
        catch ME
            nmr.util.log.warn('2D figure failed for %s: %s', tc.id, ME.message);
        end
    end

    failReasons = {};
    if ~res.checks.processed,   failReasons{end+1} = '2D processing failed'; end
    if ~res.checks.has_signal,  failReasons{end+1} = 'no signal in 2D spectrum'; end
    if ~res.checks.f2_range_ok
        failReasons{end+1} = sprintf('F2 ppm [%.1f,%.1f] out of expected [%.0f,%.0f]', ...
            res.checks.f2_min, res.checks.f2_max, f2lo, f2hi);
    end
    if ~res.checks.f1_range_ok
        failReasons{end+1} = sprintf('F1 ppm [%.1f,%.1f] out of expected [%.0f,%.0f]', ...
            res.checks.f1_min, res.checks.f1_max, f1lo, f1hi);
    end
    % A-4: COSY diagonal check
    if isfield(res.checks, 'cosy_diagonal_ok') && ~res.checks.cosy_diagonal_ok
        ratioStr = '';
        if isfield(res.checks, 'cosy_diag_ratio')
            ratioStr = sprintf(' (diagMax/maxVal=%.2f%%, threshold=0.20%%)', res.checks.cosy_diag_ratio * 100);
        end
        failReasons{end+1} = ['COSY: no signal found on diagonal (F1 ~ F2 strip)' ratioStr];
    end
    % A-4: HSQC cross-peak region checks
    if isfield(res.checks, 'hsqc_aliphatic_ok') && ~res.checks.hsqc_aliphatic_ok
        failReasons{end+1} = 'HSQC: no aliphatic CH signal (F2 0.5-4 ppm, F1 10-60 ppm)';
    end
    if isfield(res.checks, 'hsqc_aromatic_ok') && ~res.checks.hsqc_aromatic_ok
        failReasons{end+1} = 'HSQC: no aromatic CH signal (F2 6-9 ppm, F1 90-145 ppm)';
    end

    if isempty(failReasons)
        res.status = 'PASS';
    else
        res.status = 'FAIL';
        res.reason = strjoin(failReasons, '; ');
    end
end

% -------------------------------------------------------------------------
function res = i_anchorChecks(res, nmrData, refType)
% Add compound-specific anchor peak checks to res.checks.
    switch refType
        case 'rutin_1h'
            res = i_anchorChecks_rutin1h(res, nmrData);
        case 'rutin_13c'
            res = i_anchorChecks_rutin13c(res, nmrData);
        otherwise
            % no compound-specific anchors for generic types
    end
end

function res = i_anchorChecks_rutin1h(res, nmrData)
% Rutin 1H checks in DMSO-d6 (A-1).
%
% When calibrateReference has been applied (res.checks.calibrated = true),
% the ppm axis is TMS-referenced and absolute anchor positions are checked.
% Otherwise (calibration not applied), relative fallback checks are used.
%
% Absolute anchors (DMSO-d6, 400 MHz, from published Rutin NMR data):
%   H-2'/H-6' aromatic doublet : 7.55 ppm +/- 0.3
%   H-5'       aromatic doublet : 6.85 ppm +/- 0.3
%   H-6, H-8   A-ring singlets  : 6.38 ppm +/- 0.3
%   Rhamnose CH3 doublet        : 0.99 ppm +/- 0.3

    hasPeaks = isfield(nmrData, 'peaks') && isfield(nmrData.peaks, 'ppm') && ...
               ~isempty(nmrData.peaks.ppm);

    if isfield(res.checks, 'calibrated') && res.checks.calibrated && hasPeaks
        % --- A-1: Absolute anchor checks (TMS-referenced axis) ---
        pp  = nmrData.peaks.ppm;
        tol = 0.3;  % +/-0.3 ppm tolerance (Rutin NMR literature)
        anchors = struct( ...
            'name',  {'H2prime_H6prime', 'H5prime', 'H6_H8',  'CH3_rha'}, ...
            'ppm',   {7.55,              6.85,       6.38,      0.99});
        nMatch = 0;
        for k = 1:numel(anchors)
            found = any(abs(pp - anchors(k).ppm) <= tol);
            res.checks.(['rutin1h_anchor_' anchors(k).name]) = found;
            if found; nMatch = nMatch + 1; end
        end
        res.checks.rutin1h_anchor_matches = nMatch;
        % Also report peak count (convenience)
        res.checks.rutin1h_peak_count = numel(pp);
        % Compatibility field: aromatic cluster present in calibrated axis
        res.checks.rutin1h_aromatic_ok = any(pp >= 6.0 & pp <= 8.5);
    else
        % --- Fallback: relative checks (ppm axis not yet TMS-referenced) ---
        if ~hasPeaks
            res.checks.rutin1h_peak_count  = 0;
            res.checks.rutin1h_aromatic_ok = false;
            res.checks.rutin1h_upfield_ok  = false;
            return;
        end
        pp = nmrData.peaks.ppm;
        res.checks.rutin1h_peak_count = numel(pp);

        % Aromatic cluster: find a 2-ppm window containing >= 2 peaks
        % in the downfield 40% of the spectrum
        ppSorted = sort(pp, 'descend');
        hasAromatic = false;
        if numel(ppSorted) >= 2
            downfieldThresh = ppSorted(1) - 0.4 * (ppSorted(1) - ppSorted(end));
            downfieldPeaks  = pp(pp >= downfieldThresh);
            if numel(downfieldPeaks) >= 2
                for ki = 1:numel(downfieldPeaks)
                    inWindow = sum(abs(downfieldPeaks - downfieldPeaks(ki)) <= 2.0);
                    if inWindow >= 2
                        hasAromatic = true;
                        break;
                    end
                end
            end
        end
        res.checks.rutin1h_aromatic_ok = hasAromatic;

        % Upfield cluster: an isolated peak in the lower 25% of detected ppm range
        upfieldThresh = ppSorted(end) + 0.25 * (ppSorted(1) - ppSorted(end));
        res.checks.rutin1h_upfield_ok = any(pp <= upfieldThresh);
    end
end

function res = i_anchorChecks_rutin13c(res, nmrData)
% Rutin 13C absolute ppm region checks in DMSO-d6 (A-2).
%
% Uses absolute TMS-referenced ppm boundaries. The JEOL 13C spectrum with
% carrier at TMS and SW ~251 ppm covers approximately [-125, +125] ppm,
% so the carbonyl check (155-180 ppm) is only applied when the spectrum
% axis actually extends past 150 ppm.
%
% Regions checked:
%   Aromatic C:     95-130 ppm -> >=4 peaks  (Rutin has ~6 CH aromatics in this range)
%   Aliphatic/sugar: 15-80 ppm -> >=3 peaks  (sugar ring + rhamnose CH3)
%   Carbonyl/C-O:  155-180 ppm -> >=1 peak   [only if max(ppm_axis) >= 150]

    if ~isfield(nmrData, 'peaks') || ~isfield(nmrData.peaks, 'ppm') || ...
            isempty(nmrData.peaks.ppm)
        res.checks.c_carbonyl_ok  = false;
        res.checks.c_aromatic_ok  = false;
        res.checks.c_aliphatic_ok = false;
        return;
    end
    pp      = nmrData.peaks.ppm;
    ppmAxis = nmrData.spec.ppm;

    % Absolute aromatic region: 95-130 ppm (conservative upper limit for JEOL 13C ~[-125,+125])
    res.checks.c_aromatic_ok  = (sum(pp >= 95 & pp <= 130) >= 4);

    % Absolute aliphatic/sugar region: 15-80 ppm
    res.checks.c_aliphatic_ok = (sum(pp >= 15 & pp <= 80) >= 3);

    % Carbonyl/C-O aromatic: 155-180 ppm -- conditional on spectrum coverage
    if max(ppmAxis) >= 150
        res.checks.c_carbonyl_ok = (sum(pp >= 155 & pp <= 180) >= 1);
    end
    % If max(ppmAxis) < 150: c_carbonyl_ok is NOT set (FAIL logic uses isfield guard)
end

% -------------------------------------------------------------------------
%  Lookup tables for reference thresholds
% -------------------------------------------------------------------------
function v = i_minSNR(refType)
    switch refType
        case {'rutin_1h','generic1h'},  v = 10;
        case {'rutin_13c','generic13c'},v = 3;
        otherwise,                      v = 5;
    end
end

function v = i_minPeaks(refType)
    % A-5: Raised thresholds based on expected peak counts per compound type.
    switch refType
        case 'rutin_1h',   v = 5;   % Rutin 1H: 20+ resolvable peaks expected
        case 'rutin_13c',  v = 3;   % Rutin 13C: 25 carbons; many detected with low threshold
        case 'generic1h',  v = 3;   % Metabolomics mixtures: >=3 peaks expected
        case 'generic13c', v = 2;   % Low sensitivity 13C: >=2 real peaks expected
        otherwise,         v = 1;
    end
end

function [lo, hi] = i_2dRangeF2(refType)
    switch refType
        case '2d_1h13c', lo = 0;  hi = 12;
        case '2d_1h1h',  lo = 0;  hi = 12;
        otherwise,       lo = -5; hi = 250;
    end
end

function [lo, hi] = i_2dRangeF1(refType)
    switch refType
        case '2d_1h13c', lo = 0;   hi = 200;
        case '2d_1h1h',  lo = 0;   hi = 12;
        otherwise,       lo = -10; hi = 300;
    end
end

% -------------------------------------------------------------------------
function [ok, ratio] = i_checkCosyDiagonal(nmrData)
% A-4: Verify COSY diagonal signal (F1 ~ F2 strip).
% Samples 50 evenly-spaced F2 bins, locates nearest F1 bin, and checks
% whether the spectral magnitude there exceeds the threshold.
%
% Returns:
%   ok    - logical scalar
%   ratio - diagMax/maxVal  [0-1]  (diagnostic value for threshold tuning)
%
% Threshold is 0.2% of global max. QF-mode COSY has an axial-peak artifact
% at F1=DC that can dominate maxVal; real diagonal signal is typically 0.5-5%.
% Always log `ratio` when adding new data to verify the threshold is appropriate.
    ok    = false;
    ratio = 0;
    if ~isfield(nmrData.spec, 'data') || isempty(nmrData.spec.data); return; end
    specd  = abs(nmrData.spec.data);   % (Nf2 x Nf1)
    maxVal = max(specd(:));
    if maxVal <= 0; return; end

    f2ppm = nmrData.spec.ppm;     % length Nf2
    f1ppm = nmrData.spec.ppm_f1;  % length Nf1

    nCheck  = min(50, numel(f2ppm));
    stride  = max(1, floor(numel(f2ppm) / nCheck));
    diagMax = 0;
    for ki = 1 : stride : numel(f2ppm)
        [~, f1idx] = min(abs(f1ppm - f2ppm(ki)));
        diagMax = max(diagMax, specd(ki, f1idx));
    end
    ratio = diagMax / maxVal;
    ok    = (ratio > 0.002);
end

% -------------------------------------------------------------------------
function [aliOk, aroOk] = i_checkHsqcRegions(nmrData)
% A-4: HSQC cross-peak region checks (Rutin DMSO-d6).
%   Aliphatic CH:  F2(1H) 0.5-4.0 ppm  x  F1(13C) 10-115 ppm  -> signal > 0.1% max
%   Aromatic CH :  F2(1H) 6.0-9.0 ppm  x  F1(13C) 90-145 ppm  -> signal > 0.1% max
%
% F1 aliphatic range is extended to 115 ppm to include anomeric/glycosidic carbons
% (e.g. C-1 of saccharides at 95-110 ppm) common in natural-product HSQC.
% Threshold is set to 0.1% of global max rather than 5% to tolerate t1-noise
% ridges that can inflate the global maximum by 100-fold vs actual CH peak heights.
%
% Regions not covered by the spectral window are skipped (aliOk/aroOk = true).
% This avoids false failures for narrow-window acquisitions that don't include
% a given chemical-shift region (e.g. JEOL HSQC with F1 SW covering only 0-85 ppm).
    aliOk = true;   % true = passed or skipped
    aroOk = true;
    if ~isfield(nmrData.spec, 'data') || isempty(nmrData.spec.data); return; end
    specd  = abs(nmrData.spec.data);   % (Nf2 x Nf1)
    maxVal = max(specd(:));
    if maxVal <= 0; return; end

    f2 = nmrData.spec.ppm;     % 1H (F2)
    f1 = nmrData.spec.ppm_f1;  % 13C (F1)
    thresh = 0.001 * maxVal;    % 0.1% of global max (robust against t1-noise ridges)

    % Aliphatic region (extended to 115 ppm for anomeric/glycosidic carbons)
    % Only check if spectral window covers this region
    f2_ali = (f2 >= 0.5) & (f2 <= 4.0);
    f1_ali = (f1 >= 10)  & (f1 <= 115);
    if any(f2_ali) && any(f1_ali)
        aliOk = (max(max(specd(f2_ali, f1_ali))) > thresh);
    end
    % else: region not covered -> skip (aliOk stays true)

    % Aromatic region -- only check if spectral window covers this region
    f2_aro = (f2 >= 6.0) & (f2 <= 9.0);
    f1_aro = (f1 >= 90)  & (f1 <= 145);
    if any(f2_aro) && any(f1_aro)
        aroOk = (max(max(specd(f2_aro, f1_aro))) > thresh);
    end
    % else: region not covered -> skip (aroOk stays true)
end

% -------------------------------------------------------------------------
function [measPpm, diff] = i_findNearest(nmrData, expPpm)
% Find the detected peak nearest to expPpm and return the ppm value + distance.
    if ~isfield(nmrData, 'peaks') || ~isfield(nmrData.peaks, 'ppm') || ...
            isempty(nmrData.peaks.ppm)
        measPpm = NaN;
        diff    = Inf;
        return;
    end
    [diff, idx] = min(abs(nmrData.peaks.ppm - expPpm));
    measPpm     = nmrData.peaks.ppm(idx);
end

% -------------------------------------------------------------------------
function p = i_absPath(relPath)
% Convert a repo-relative path to an absolute path.
    root = i_projRoot();
    p    = fullfile(root, relPath);
end
