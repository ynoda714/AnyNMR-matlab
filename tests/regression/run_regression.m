function results = run_regression(varargin)
% run_regression  M3.5 Step 4: 回帰テストスイート実行
%
% regression_suite.json に定義された 16 件の代表サブセットに対してパイプライン
% 全段 (load → validate → applyWindow → doFFT → autoPhase → estimateSNR) を実行し、
% ゴールデン値 (bf / sw_hz / npts / nucleus / SNR) と照合する。
%
% コード変更後にこのテストを回し、全件 PASS が維持されることで回帰を防ぐ。
%
% Usage:
%   addpath(genpath('src')); addpath('tests/regression');
%   run_regression();                           % 全件実行
%   run_regression('ids', {'B001','J001'});     % 特定 ID のみ
%   run_regression('save_png', true);           % スペクトル PNG を result/ に保存
%   r = run_regression();                       % 結果構造体を返す
%
% Options (Name-Value):
%   'ids'       (cell)    - 実行する entry.id リスト。空 = 全件
%   'save_png'  (logical) - true にすると result/regression/<ts>/ に PNG を保存 (デフォルト false)
%   'suite'     (char)    - JSON スイートファイルパス。省略時は自動検出
%
% Returns:
%   results  struct with fields:
%     .n_total  .n_pass  .n_warn  .n_fail
%     .entries  struct array (id, status, message, snr, elapsed_s)
%     .all_pass logical (warn は PASS とみなす)

    %% --- Parse arguments ---
    p = inputParser;
    addParameter(p, 'ids',      {}, @iscell);
    addParameter(p, 'save_png', false, @islogical);
    addParameter(p, 'suite',    '',  @ischar);
    parse(p, varargin{:});
    opt = p.Results;

    %% --- Project root & paths ---
    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    addpath(genpath(fullfile(projectRoot, 'src')));

    if isempty(opt.suite)
        suiteFile = fullfile(projectRoot, 'tests', 'regression', 'regression_suite.json');
    else
        suiteFile = opt.suite;
    end

    if ~isfile(suiteFile)
        error('nmr:regression:noSuite', 'Suite file not found: %s', suiteFile);
    end

    suite   = jsondecode(fileread(suiteFile));
    entries = suite.entries;

    %% --- ID filter ---
    if ~isempty(opt.ids)
        ids_set = opt.ids;
        keep    = false(numel(entries), 1);
        for k = 1:numel(entries)
            keep(k) = ismember(entries(k).id, ids_set);
        end
        entries = entries(keep);
    end

    if isempty(entries)
        nmr.util.log.warn('No entries to run after ID filter.');
        results = buildEmptyResults_();
        return;
    end

    %% --- Output directory (for PNG only) ---
    ts = datestr(now, 'yyyymmdd_HHMMSS'); %#ok<TNOW1,DATST>
    if opt.save_png
        outDir = nmr.pipeline.makeRunDir('Prefix', 'regression');
    else
        outDir = '';
    end

    %% --- Banner ---
    nmr.util.log.info('=== Regression Test Start ===');
    nmr.util.log.info('Suite  : %s', suiteFile);
    nmr.util.log.info('Entries: %d', numel(entries));

    %% --- Loop ---
    nPass   = 0;
    nWarn   = 0;
    nFail   = 0;
    entryResults = struct('id', {}, 'status', {}, 'message', {}, 'snr', {}, 'elapsed_s', {});

    for k = 1:numel(entries)
        e       = entries(k);
        ds_id   = e.id;
        rel     = strrep(e.rel_path, '/', filesep);
        absPath = fullfile(projectRoot, rel);
        vendor  = e.vendor;
        exp_    = e.expected;

        nmr.util.log.info('[%d/%d] %s  (%s / %s / %s)', ...
            k, numel(entries), ds_id, vendor, e.nucleus, e.experiment);

        tStart  = tic;
        status  = 'fail';
        msg     = '';
        snrVal  = NaN;

        try
            %% 1. Path check
            if ~exist(absPath, 'file') && ~isfolder(absPath)
                error('nmr:regression:pathNotFound', 'Path not found: %s', absPath);
            end

            %% 2. Load
            nmrData = loadByVendor_(absPath, vendor);

            %% 3. Structural validation
            nmr.io.validateNmrData(nmrData);

            %% 4. Golden value checks — physical parameters (pre-FFT)
            checkParam_(nmrData.params.bf, exp_.bf_min, exp_.bf_max, 'bf_MHz', ds_id);

            if exp_.sw_hz_min > 0 || exp_.sw_hz_max > 0
                checkParam_(nmrData.params.sw_hz, exp_.sw_hz_min, exp_.sw_hz_max, 'sw_hz', ds_id);
            end

            if exp_.npts > 0
                checkExact_(nmrData.params.npts, exp_.npts, 'npts', ds_id);
            end

            if ~isempty(exp_.nucleus)
                checkNucleus_(nmrData.params.nucleus, exp_.nucleus, ds_id);
            end

            %% 5. FID quality
            checkFidQuality_(nmrData, ds_id);

            %% 6. Processing pipeline
            nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.5);
            nmrData = nmr.processing.doFFT(nmrData);
            nmrData = nmr.processing.autoPhase(nmrData);

            %% 7. SNR
            nmrData = nmr.processing.estimateSNR(nmrData);
            snrVal  = nmrData.proc.snr;

            if exp_.snr_min > 0 && snrVal < exp_.snr_min
                % SNR 不足 → WARN または FAIL（expected_status が 'warn' なら WARN、'pass' なら FAIL）
                if strcmpi(exp_.expected_status, 'warn')
                    status = 'warn';
                    msg    = sprintf('SNR=%.1f < golden_min=%.0f (expected_status=warn; OK)', ...
                        snrVal, exp_.snr_min);
                else
                    error('nmr:regression:lowSNR', ...
                        '%s: SNR=%.1f < golden_min=%.0f', ds_id, snrVal, exp_.snr_min);
                end
            else
                % SNR OK — check expected_status
                if strcmpi(exp_.expected_status, 'warn')
                    % WARN が期待されている → 実際に WARN になっているか確認
                    effThresh = nmrData.proc.snr_threshold;
                    if snrVal < effThresh
                        status = 'warn';
                        msg    = sprintf('SNR=%.1f (expected warn; threshold=%.0f)', ...
                            snrVal, effThresh);
                    else
                        % WARN 期待だが PASS → 警告として通知 (WARN 扱い、テスト失敗ではない)
                        status = 'warn';
                        msg    = sprintf('Expected warn but SNR=%.1f >= threshold=%.0f; treating as warn', ...
                            snrVal, effThresh);
                    end
                else
                    status = 'pass';
                    msg    = sprintf('SNR=%.1f', snrVal);
                end
            end

            %% 8. ppm axis post-FFT sanity
            checkPpmAxis_(nmrData, ds_id);

            %% 9. Optional PNG
            if opt.save_png
                savePng_(nmrData, ds_id, outDir, vendor, e.nucleus, e.experiment);
            end

        catch ME
            status = 'fail';
            snrVal = NaN;
            msg    = ME.message;
            nmr.util.log.err('%s FAILED: %s', ds_id, ME.message);
        end

        elapsed = toc(tStart);
        switch status
            case 'pass'; nPass = nPass + 1;
            case 'warn'; nWarn = nWarn + 1;
            case 'fail'; nFail = nFail + 1;
        end

        entryResults(end+1) = struct( ...#ok<AGROW>
            'id',        ds_id, ...
            'status',    status, ...
            'message',   msg, ...
            'snr',       snrVal, ...
            'elapsed_s', elapsed); %#ok<AGROW>

        nmr.util.log.info('  -> %s  SNR=%.1f  (%.2fs)  %s', status, snrVal, elapsed, msg);
        nmr.util.log.progress(k, numel(entries), 'Regression');
    end

    %% --- Summary ---
    nTotal   = numel(entries);
    nFatal   = nFail;
    allPass  = (nFatal == 0);
    nmr.util.log.info('');
    nmr.util.log.info('=== Regression Test Complete ===');
    nmr.util.log.info('  Total: %d  |  PASS: %d  |  WARN: %d  |  FAIL: %d', ...
        nTotal, nPass, nWarn, nFail);
    if ~allPass
        nmr.util.log.err('  *** %d REGRESSION(S) DETECTED ***', nFail);
        for k = 1:numel(entryResults)
            if strcmp(entryResults(k).status, 'fail')
                nmr.util.log.err('  FAIL: %s — %s', entryResults(k).id, entryResults(k).message);
            end
        end
    else
        nmr.util.log.info('  All checks passed. No regressions detected.');
    end

    if opt.save_png
        nmr.util.log.info('  Output dir: %s', outDir);
    end

    %% --- Return ---
    results          = struct();
    results.n_total  = nTotal;
    results.n_pass   = nPass;
    results.n_warn   = nWarn;
    results.n_fail   = nFail;
    results.all_pass = allPass;
    results.entries  = entryResults;
    results.suite    = suiteFile;
    results.run_ts   = ts;
end

%% ========================================================================
%%  Local helpers
%% ========================================================================

function nmrData = loadByVendor_(absPath, vendor)
    switch upper(vendor)
        case 'VARIAN'
            nmrData = nmr.io.loadVarian(absPath);
        case 'BRUKER'
            nmrData = nmr.io.loadBruker(absPath);
        case 'JEOL'
            nmrData = nmr.io.loadJeol(absPath);
        otherwise
            detected = nmr.util.detectVendor(absPath);
            switch detected
                case 'Varian'; nmrData = nmr.io.loadVarian(absPath);
                case 'Bruker'; nmrData = nmr.io.loadBruker(absPath);
                case 'JEOL';   nmrData = nmr.io.loadJeol(absPath);
                otherwise
                    error('nmr:regression:unknownVendor', ...
                        'Cannot determine vendor for: %s', absPath);
            end
    end
end

function checkParam_(actual, minVal, maxVal, name, ds_id)
    if actual < minVal || actual > maxVal
        error('nmr:regression:paramOutOfRange', ...
            '%s: %s=%.6g out of golden range [%.6g, %.6g]', ...
            ds_id, name, actual, minVal, maxVal);
    end
end

function checkExact_(actual, expected, name, ds_id)
    if actual ~= expected
        error('nmr:regression:paramMismatch', ...
            '%s: %s=%d (expected %d)', ds_id, name, actual, expected);
    end
end

function checkNucleus_(actual, expected, ds_id)
    % 大文字小文字を無視し、JEOL英語名 (Proton/Carbon13/Fluorine等) も吸収して照合する
    a = normalizeNucleus_(actual);
    e = normalizeNucleus_(expected);
    if ~strcmpi(a, e)
        error('nmr:regression:nucleusMismatch', ...
            '%s: nucleus=''%s'' (expected ''%s'')', ds_id, actual, expected);
    end
end

function n = normalizeNucleus_(raw)
    % JEOL Delta が返す英語名を NMR 標準表記にマップする
    jeolMap = {
        'Proton',       '1H';
        'Carbon13',     '13C';
        'Fluorine',     '19F';
        'Fluorine19',   '19F';
        'Silicon29',    '29Si';
        'Phosphorus31', '31P';
        'Nitrogen15',   '15N';
        'Deuterium',    '2H';
        'Nitrogen14',   '14N';
    };
    for k = 1:size(jeolMap, 1)
        if strcmpi(raw, jeolMap{k,1})
            n = lower(strrep(jeolMap{k,2}, ' ', ''));
            return;
        end
    end
    n = lower(strrep(raw, ' ', ''));
end

function checkFidQuality_(nmrData, ds_id)
    fid = nmrData.raw.fid(:);
    if all(fid == 0)
        error('nmr:regression:allZeroFid', '%s: raw.fid is all-zero', ds_id);
    end
    if any(isnan(fid))
        error('nmr:regression:nanFid', '%s: raw.fid contains NaN', ds_id);
    end
    if any(isinf(fid))
        error('nmr:regression:infFid', '%s: raw.fid contains Inf', ds_id);
    end
end

function checkPpmAxis_(nmrData, ds_id)
    if ~nmrData.proc.isFT; return; end
    ppm = nmrData.spec.ppm;
    if isempty(ppm) || numel(ppm) < 2; return; end
    bf    = nmrData.params.bf;
    sw_hz = nmrData.params.sw_hz;
    sw_ppm_actual   = abs(ppm(1) - ppm(end));
    sw_ppm_expected = sw_hz / bf;
    if abs(sw_ppm_actual - sw_ppm_expected) / sw_ppm_expected > 0.01
        nmr.util.log.warn('%s: ppm axis SW mismatch: actual=%.4f ppm, expected=%.4f ppm', ...
            ds_id, sw_ppm_actual, sw_ppm_expected);
    end
end

function savePng_(nmrData, ds_id, outDir, vendor, nucleus, experiment)
    ax  = nmr.visualization.plotSpectrum1D(nmrData, ...
        'Visible', 'off', ...
        'Title',   sprintf('%s | %s %s %s', ds_id, vendor, nucleus, experiment));
    fig = ancestor(ax, 'figure');
    nmr.visualization.exportFigure(fig, fullfile(outDir, [ds_id '_spectrum.png']));
    close(fig);
end

function r = buildEmptyResults_()
    r          = struct();
    r.n_total  = 0;
    r.n_pass   = 0;
    r.n_warn   = 0;
    r.n_fail   = 0;
    r.all_pass = true;
    r.entries  = struct('id', {}, 'status', {}, 'message', {}, 'snr', {}, 'elapsed_s', {});
    r.suite    = '';
    r.run_ts   = '';
end
