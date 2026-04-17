function run_batch_validation(varargin)
% run_batch_validation - M3.5 バッチ検証スクリプト
%
% データセット台帳 (data/list/dataset_registry.csv) を読み込み、
% status = 'pending' の全エントリーに対して以下のパイプラインを実行する:
%   load → validateNmrData → FFT → autoPhase → estimateSNR → plotSpectrum1D → exportFigure
%
% 成否を result/batch/<timestamp>/batch_report.json に出力する。
% 失敗エントリーは result/batch/<timestamp>/failures/ に診断ログを格納する。
%
% Usage:
%   addpath(genpath('src')); addpath('tests/batch');
%   run_batch_validation();
%   run_batch_validation('ids', {'V001','B001','J001'});   % 特定 ID のみ
%   run_batch_validation('filter_vendor', 'Bruker');       % ベンダー絞り込み
%   run_batch_validation('filter_nucleus', '1H');         % 核種絞り込み
%   run_batch_validation('dry_run', true);                % ロード確認のみ
%   run_batch_validation('force_rerun', true);            % 全エントリー再実行 (status を無視)
%   run_batch_validation('filter_status', 'done');        % status='done' を再実行
%
% Options (Name-Value):
%   'registryPath'   (char)      - CSV パス。デフォルト: <projectRoot>/data/list/dataset_registry.csv
%   'ids'            (cell)      - 実行する dataset_id の明示的リスト。空=全 pending
%   'filter_vendor'  (char)      - ベンダー名でフィルタ (Bruker / Varian / JEOL)
%   'filter_nucleus' (char)      - 核種でフィルタ (1H / 13C 等)
%   'filter_status'  (char)      - ステータスフィルタ。デフォルト 'pending'。
%                    force_rerun=true のとき無視される。
%   'force_rerun'    (logical)   - true のとき filter_status を無視して全エントリーを対象とする。
%                    ロジック変更後の回帰確認に使用。デフォルト: false
%   'dry_run'        (logical)   - true のとき load のみ実行し FFT 以降をスキップ
%   'save_png'       (logical)   - true (default) のとき各スペクトル PNG を保存
%   'snr_threshold'  (numeric|struct) - SNR がこの値を下回ると WARNING 扱い。
%                    scalar: 全核種共通。struct: フィールド名=核種 (例: s.c13=5, s.h1=10)。
%                    デフォルト: 核種別自動 (estimateSNR に委ねる)
%   'update_registry'(logical)   - true (default) のとき台帳の status を更新して保存

    %% --- Parse arguments ---
    p = inputParser;
    addParameter(p, 'registryPath',    '', @ischar);
    addParameter(p, 'ids',             {}, @iscell);
    addParameter(p, 'filter_vendor',   '', @ischar);
    addParameter(p, 'filter_nucleus',  '', @ischar);
    addParameter(p, 'filter_status',   'pending', @ischar);
    addParameter(p, 'force_rerun',     false, @islogical);
    addParameter(p, 'dry_run',         false, @islogical);
    addParameter(p, 'save_png',        true,  @islogical);
    addParameter(p, 'snr_threshold',   [],    @(x) isnumeric(x) || isstruct(x));
    addParameter(p, 'update_registry', true,  @islogical);
    parse(p, varargin{:});
    opt = p.Results;

    %% --- Project root & paths ---
    projectRoot  = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    addpath(genpath(fullfile(projectRoot, 'src')));

    if isempty(opt.registryPath)
        opt.registryPath = fullfile(projectRoot, 'data', 'list', 'dataset_registry.csv');
    end

    if ~isfile(opt.registryPath)
        error('nmr:batch:noRegistry', 'Registry not found: %s', opt.registryPath);
    end

    %% --- Run directory ---
    ts     = datestr(now, 'yyyymmdd_HHMMSS'); %#ok<TNOW1,DATST>
    runDir = fullfile(projectRoot, 'result', 'batch', ts);
    mkdir(runDir);
    mkdir(fullfile(runDir, 'failures'));

    nmr.util.log.info('=== Batch Validation Start ===');
    nmr.util.log.info('Run dir: %s', runDir);

    %% --- Load registry ---
    opts = detectImportOptions(opt.registryPath);
    opts.VariableNamesLine = 1;
    T = readtable(opt.registryPath, opts);
    nmr.util.log.info('Registry loaded: %d total entries', height(T));

    %% --- Apply filters ---
    mask = true(height(T), 1);

    if ~isempty(opt.ids)
        mask = mask & ismember(T.dataset_id, opt.ids);
    end
    if opt.force_rerun
        % force_rerun: ignore filter_status and process all entries
        nmr.util.log.info('force_rerun=true: filter_status ignored, all entries targeted');
    elseif ~isempty(opt.filter_status)
        mask = mask & strcmp(T.status, opt.filter_status);
    end
    if ~isempty(opt.filter_vendor)
        mask = mask & strcmp(T.vendor, opt.filter_vendor);
    end
    if ~isempty(opt.filter_nucleus)
        mask = mask & strcmp(T.nucleus, opt.filter_nucleus);
    end

    rows = find(mask);
    nmr.util.log.info('Filtered to %d entries to process', numel(rows));

    if isempty(rows)
        nmr.util.log.warn('No entries to process after filtering. Check filters and registry status.');
        return;
    end

    %% --- Batch loop ---
    results  = struct('dataset_id', {}, 'status', {}, 'snr', {}, ...
                      'message', {}, 'elapsed_s', {});
    nPass    = 0;
    nFail    = 0;
    nWarn    = 0;

    for k = 1:numel(rows)
        r_idx      = rows(k);
        ds_id      = char(T.dataset_id{r_idx});
        rel_path   = strrep(char(T.rel_path{r_idx}), '/', filesep);
        abs_path   = fullfile(projectRoot, rel_path);
        vendor     = char(T.vendor{r_idx});
        nucleus    = char(T.nucleus{r_idx});
        experiment = char(T.experiment{r_idx});

        nmr.util.log.info('[%d/%d] %s  (%s/%s/%s)', ...
            k, numel(rows), ds_id, vendor, nucleus, experiment);

        tStart     = tic;
        snr_val    = NaN;
        msg        = '';

        try
            %% 1. Load
            if ~exist(abs_path, 'file') && ~isfolder(abs_path)
                error('nmr:batch:pathNotFound', 'Path not found: %s', abs_path);
            end
            nmrData = loadByVendor_(abs_path, vendor);

            %% 2. Validate structure
            nmr.io.validateNmrData(nmrData);

            %% 3. ppm axis sanity check
            checkPpmAxis_(nmrData, ds_id);

            %% 4. FID quality check (all-zero / NaN / Inf)
            checkFidQuality_(nmrData, ds_id);

            if opt.dry_run
                status_out = 'pass_dry';
                msg = 'dry_run: load+validate OK';
            else
                %% 5. Processing pipeline
                nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.5);
                nmrData = nmr.processing.doFFT(nmrData);
                nmrData = nmr.processing.autoPhase(nmrData);

                %% 6. SNR estimate
                nmrData  = nmr.processing.estimateSNR(nmrData);
                snr_val  = nmrData.proc.snr;

                % 核種別閾値の選択:
                %   opt.snr_threshold が scalar → それを使用
                %   opt.snr_threshold が空     → estimateSNR が已に計算した nucleus-aware 閾値を利用
                if isempty(opt.snr_threshold)
                    eff_threshold = nmrData.proc.snr_threshold;  % nucleus-aware
                elseif isstruct(opt.snr_threshold)
                    fn = matlab.lang.makeValidName(['x_' regexprep(lower(nucleus), '[^a-z0-9]', '')]);
                    if isfield(opt.snr_threshold, fn)
                        eff_threshold = opt.snr_threshold.(fn);
                    else
                        eff_threshold = nmrData.proc.snr_threshold;
                    end
                else
                    eff_threshold = opt.snr_threshold;
                end

                if snr_val < eff_threshold
                    nmr.util.log.warn('%s: SNR=%.1f < threshold=%.0f (%s)', ...
                        ds_id, snr_val, eff_threshold, nucleus);
                    status_out = 'warn';
                    msg = sprintf('Low SNR: %.1f (threshold=%.0f, nucleus=%s)', ...
                        snr_val, eff_threshold, nucleus);
                else
                    status_out = 'pass';
                end

                %% 7. Optional: save spectrum PNG
                if opt.save_png
                    figDir = fullfile(runDir, ds_id);
                    mkdir(figDir);
                    ax = nmr.visualization.plotSpectrum1D(nmrData, ...
                        'Visible', 'off', ...
                        'Title',   sprintf('%s | %s %s %s', ds_id, vendor, nucleus, experiment));
                    fig = ancestor(ax, 'figure');
                    pngPath = nmr.visualization.exportFigure(fig, ...
                        fullfile(figDir, 'spectrum_1d.png'));
                    close(fig);
                    msg = [msg sprintf(' | PNG: %s', pngPath)]; %#ok<AGROW>
                end
            end

        catch ME
            status_out = 'fail';
            snr_val    = NaN;
            msg        = ME.message;
            nmr.util.log.err('%s FAILED: %s', ds_id, ME.message);
            % Write diagnostic log
            diagFile = fullfile(runDir, 'failures', [ds_id '_error.txt']);
            fid_diag = fopen(diagFile, 'w');
            fprintf(fid_diag, 'dataset_id: %s\n', ds_id);
            fprintf(fid_diag, 'abs_path:   %s\n', abs_path);
            fprintf(fid_diag, 'error_id:   %s\n', ME.identifier);
            fprintf(fid_diag, 'message:    %s\n', ME.message);
            fprintf(fid_diag, '\n--- Stack ---\n');
            for si = 1:numel(ME.stack)
                fprintf(fid_diag, '  %s (line %d)\n', ME.stack(si).name, ME.stack(si).line);
            end
            fclose(fid_diag);
            nFail = nFail + 1;
        end

        elapsed = toc(tStart);

        % Update counts
        switch status_out
            case {'pass','pass_dry'}; nPass = nPass + 1;
            case 'warn';              nWarn = nWarn + 1;
        end

        % Store result
        results(end+1) = struct( ...
            'dataset_id', ds_id, ...
            'status',     status_out, ...
            'snr',        snr_val, ...
            'message',    msg, ...
            'elapsed_s',  elapsed); %#ok<AGROW>

        nmr.util.log.info('  -> %s  SNR=%.1f  (%.2fs)', status_out, snr_val, elapsed);

        % Update registry table in memory
        if opt.update_registry
            switch status_out
                case {'pass','pass_dry'}
                    T.status{r_idx} = 'pass';
                case 'warn'
                    T.status{r_idx} = 'warn';
                case 'fail'
                    T.status{r_idx} = 'fail';
            end
        end

        nmr.util.log.progress(k, numel(rows), 'Batch');
    end

    %% --- Summary ---
    nTotal    = numel(rows);
    pctFail   = 100 * nFail / nTotal;
    nmr.util.log.info('');
    nmr.util.log.info('=== Batch Validation Complete ===');
    nmr.util.log.info('  Total:  %d  |  PASS: %d  |  WARN: %d  |  FAIL: %d  (%.1f%% fail)', ...
        nTotal, nPass, nWarn, nFail, pctFail);
    nmr.util.log.info('  Run dir: %s', runDir);

    %% --- Write batch_report.json ---
    report = struct();
    report.run_timestamp      = ts;
    report.registry_path      = opt.registryPath;
    report.n_total            = nTotal;
    report.n_pass             = nPass;
    report.n_warn             = nWarn;
    report.n_fail             = nFail;
    report.failure_rate_pct   = pctFail;
    report.snr_threshold      = opt.snr_threshold;  % may be [] (nucleus-aware auto)
    report.dry_run            = opt.dry_run;
    report.entries            = results;

    jsonStr  = jsonencode(report, 'PrettyPrint', true);
    jsonPath = fullfile(runDir, 'batch_report.json');
    fid_json = fopen(jsonPath, 'w');
    fprintf(fid_json, '%s\n', jsonStr);
    fclose(fid_json);
    nmr.util.log.info('  Report: %s', jsonPath);

    %% --- Save updated registry ---
    if opt.update_registry
        writetable(T, opt.registryPath);
        nmr.util.log.info('  Registry updated: %s', opt.registryPath);
    end
end

%% ========================================================================
%  Local helpers
%% ========================================================================

function nmrData = loadByVendor_(absPath, vendor)
% Dispatch to the correct loader based on vendor field in registry
    switch upper(vendor)
        case 'VARIAN'
            nmrData = nmr.io.loadVarian(absPath);
        case 'BRUKER'
            nmrData = nmr.io.loadBruker(absPath);
        case 'JEOL'
            nmrData = nmr.io.loadJeol(absPath);
        otherwise
            % Fallback: auto-detect via detectVendor
            detectedVendor = nmr.io.detectVendor(absPath);
            switch detectedVendor
                case 'Varian'; nmrData = nmr.io.loadVarian(absPath);
                case 'Bruker'; nmrData = nmr.io.loadBruker(absPath);
                case 'JEOL';   nmrData = nmr.io.loadJeol(absPath);
                otherwise
                    error('nmr:batch:unknownVendor', ...
                        'Cannot determine vendor for: %s', absPath);
            end
    end
end

function checkPpmAxis_(nmrData, ds_id)
% Verify ppm axis is consistent with bf and sw_hz
    if ~nmrData.proc.isFT
        return; % Pre-FFT: no spec.ppm yet
    end
    ppm   = nmrData.spec.ppm;
    bf    = nmrData.params.bf;
    sw_hz = nmrData.params.sw_hz;

    if isempty(ppm) || numel(ppm) < 2
        return;
    end

    sw_ppm_actual   = abs(ppm(1) - ppm(end));
    sw_ppm_expected = sw_hz / bf;

    % Allow 1% tolerance for rounding
    if abs(sw_ppm_actual - sw_ppm_expected) / sw_ppm_expected > 0.01
        nmr.util.log.warn('%s: ppm axis SW mismatch: actual=%.4f ppm, expected=%.4f ppm', ...
            ds_id, sw_ppm_actual, sw_ppm_expected);
    end
end

function checkFidQuality_(nmrData, ds_id)
% Detect all-zero, NaN, or Inf in raw FID — error on any
    fid = nmrData.raw.fid(:);

    if all(fid == 0)
        error('nmr:batch:allZeroFid', '%s: raw.fid is all-zero (empty/corrupted data)', ds_id);
    end
    if any(isnan(fid))
        error('nmr:batch:nanFid', '%s: raw.fid contains NaN values', ds_id);
    end
    if any(isinf(fid))
        error('nmr:batch:infFid', '%s: raw.fid contains Inf values', ds_id);
    end

    % Check extreme amplitude ratio (max/rms > 1e6 suggests scaling issue)
    rmsVal = rms(abs(fid));
    maxVal = max(abs(fid));
    if rmsVal > 0 && maxVal / rmsVal > 1e6
        nmr.util.log.warn('%s: extreme FID amplitude ratio max/rms=%.1e (possible scaling issue)', ...
            ds_id, maxVal / rmsVal);
    end
end
