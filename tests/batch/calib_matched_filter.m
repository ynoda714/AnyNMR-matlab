function report = calib_matched_filter(varargin)
% calib_matched_filter - Calibrate matched filter penalty defaults using real 1H data
%
% 実データを使って optimizeMatchedLbScale の既定パラメータ
% (lwPenaltyWeight, lwRefHz) の校正を行う。
%
% 手順:
%   Phase 1 — 実データ収集
%     registry から 1D 1H pass エントリを抽出し層化サンプリング。
%     各サンプルについて:
%       load → estimateT2starFid (FID 時間域) → [fallback: doFFT + fitPeaks]
%       → T2* 推定 → optimizeMatchedLbScale(objective='snr') で
%         各 lbCandidate の (snr, lw_hz) を計測
%     (E-3a) FID 直接フィットで T2* を推定することで、スペクトル域 FWHM に
%     含まれる磁場不均一性・渦電流等の付加的広幅化バイアスを回避する。
%
%   Phase 2 — 解析的校正
%     測定済み (snr_i, lw_hz_i) を使い、(w, lwRef) グリッド毎に
%     score = snr - w*max(0, lw/lwRef - 1) を再計算して best_lb_scale を求める。
%     lb_scale=1.0 が選ばれる割合を集計し、目標割合 (targetPct) を達成する
%     最小 (w, lwRef) ペアを校正値として推奨する。
%
% Usage:
%   addpath(genpath('src')); addpath('tests/batch');
%   report = calib_matched_filter();
%   report = calib_matched_filter('nPerVendor', 15);
%   report = calib_matched_filter('ids', {'V001','B001','J001','XU001'});
%
% Options (Name-Value):
%   'nPerVendor'    (int,     default 10)   ベンダーあたり最大サンプル数
%   'ids'           (cell,    default {})   特定 ID のみ (指定時 nPerVendor 無視)
%   'lbCandidates'  (vec,     default [0.5 0.75 1.0 1.25 1.5 2.0])
%   'wGrid'         (vec,     default [0.1 0.25 0.5 1.0 2.0 5.0])   penaltyWeight 候補
%   'lwRefGrid'     (vec,     default [1.5 2.0 3.0 4.0 5.0 7.0]) Hz linewidthRef 候補
%   'maxLwHz'       (scalar,  default 15.0) この線幅を超えるサンプルは除外
%   'targetPct'     (scalar,  default 0.80) lb_scale=1.0 選択割合の目標
%   'saveResults'   (logical, default true)
%   'verbose'       (logical, default true)
%
% Output:
%   report.samples        - 各サンプルの測定データ cell array
%   report.calib_table    - (w, lwRef) グリッドの集計結果 table
%   report.recommended    - 推奨 (w, lwRef) struct
%   report.natural_lw_stats - 自然線幅の統計 struct
%
% 保存先 (saveResults=true):
%   result/intermediate/matched_calib_data.mat
%   result/intermediate/matched_calib_result.json

    %% ── 引数解析 ─────────────────────────────────────────────────────
    p = inputParser;
    addParameter(p, 'nPerVendor',   10,  @(x) isnumeric(x) && isscalar(x) && x >= 1);
    addParameter(p, 'ids',          {},  @iscell);
    addParameter(p, 'lbCandidates', [0.125 0.25 0.5 0.75 1.0 1.25 1.5 2.0], @(x) isnumeric(x) && isvector(x));
    addParameter(p, 'wGrid',        [0.1 0.25 0.5 1.0 2.0 5.0],  @(x) isnumeric(x) && isvector(x));
    addParameter(p, 'lwRefGrid',    [1.5 2.0 3.0 4.0 5.0 7.0],   @(x) isnumeric(x) && isvector(x));
    addParameter(p, 'maxLwHz',      15.0, @(x) isnumeric(x) && isscalar(x) && x > 0);
    addParameter(p, 'targetPct',    0.80, @(x) isnumeric(x) && isscalar(x) && x > 0 && x <= 1);
    addParameter(p, 'saveResults',  true, @islogical);
    addParameter(p, 'verbose',      true, @islogical);
    parse(p, varargin{:});
    opt = p.Results;

    lbCandidates = sort(opt.lbCandidates(:).', 'ascend');
    if ~any(abs(lbCandidates - 1.0) < 1e-10)
        lbCandidates = sort([lbCandidates, 1.0], 'ascend');
    end
    idx1 = find(abs(lbCandidates - 1.0) < 1e-10, 1);

    wGrid     = sort(opt.wGrid(:).', 'ascend');
    lwRefGrid = sort(opt.lwRefGrid(:).', 'ascend');

    %% ── パスセットアップ ─────────────────────────────────────────────
    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    addpath(genpath(fullfile(projectRoot, 'src')));
    registryPath = fullfile(projectRoot, 'data', 'list', 'dataset_registry.csv');

    if ~isfile(registryPath)
        error('nmr:calib:noRegistry', 'Registry not found: %s', registryPath);
    end

    %% ── Phase 1-A: レジストリ読込・サンプリング ─────────────────────
    opts = detectImportOptions(registryPath);
    opts.VariableNamesLine = 1;
    T = readtable(registryPath, opts);

    % 1D 1H pass エントリのみ
    % T.dim は readtable が double に変換する場合があるため数値・文字両対応
    if isnumeric(T.dim)
        dimMask = T.dim == 1;
    else
        dimMask = strcmp(cellstr(T.dim), '1');
    end
    mask1H = strcmp(T.status, 'pass') & dimMask & strcmp(T.nucleus, '1H');
    T1H = T(mask1H, :);

    if ~isempty(opt.ids)
        keep = ismember(T1H.dataset_id, opt.ids);
        T1H = T1H(keep, :);
        if opt.verbose
            nmr.util.log.info('calib_matched_filter: %d IDs specified → %d entries', ...
                numel(opt.ids), height(T1H));
        end
    else
        % ベンダー層化サンプリング
        vendors = unique(T1H.vendor, 'stable');
        selIdx  = [];
        for v = 1:numel(vendors)
            vMask = strcmp(T1H.vendor, vendors{v});
            vRows = find(vMask);
            nPick = min(opt.nPerVendor, numel(vRows));
            selIdx = [selIdx; vRows(1:nPick)]; %#ok<AGROW>
        end
        T1H = T1H(selIdx, :);
        if opt.verbose
            nmr.util.log.info('calib_matched_filter: stratified sample → %d entries', height(T1H));
        end
    end

    nSamples = height(T1H);
    if nSamples == 0
        error('nmr:calib:noSamples', 'No valid samples found after filtering.');
    end

    %% ── Phase 1-B: 各サンプルの測定 ─────────────────────────────────
    samples = cell(nSamples, 1);
    nValid  = 0;

    for k = 1:nSamples
        ds_id    = char(T1H.dataset_id{k});
        rel_path = strrep(char(T1H.rel_path{k}), '/', filesep);
        abs_path = fullfile(projectRoot, rel_path);
        vendor   = char(T1H.vendor{k});

        if opt.verbose
            nmr.util.log.info('[%d/%d] %s (%s) ...', k, nSamples, ds_id, vendor);
        end

        s = struct();
        s.dataset_id    = ds_id;
        s.vendor        = vendor;
        s.valid         = false;
        s.skip_reason   = '';
        s.t2star        = NaN;
        s.t2star_fid    = NaN;   % E-3a: FID 時間域推定値
        s.t2star_spec   = NaN;   % E-3a: スペクトル域 FWHM 推定値 (比較用)
        s.t2star_method = '';    % E-3a: 使用した推定法 ('fid'|'spec'|'fallback_fwhm')
        s.lbCandidates  = lbCandidates;
        s.snr_values    = nan(1, numel(lbCandidates));
        s.lw_hz_values  = nan(1, numel(lbCandidates));
        s.natural_lw_hz = NaN;  % lw at lb_scale=1.0

        try
            if ~exist(abs_path, 'file') && ~isfolder(abs_path)
                s.skip_reason = 'path not found';
                samples{k} = s;
                continue;
            end

            %% 1. ロード
            nmrData = loadByVendor_(abs_path, vendor);

            %% 2. 基本検証
            nmr.io.validateNmrData(nmrData);
            if ~isfield(nmrData.raw, 'fid') || isempty(nmrData.raw.fid)
                s.skip_reason = 'empty FID';
                samples{k} = s;
                continue;
            end
            if nmrData.raw.dim ~= 1
                s.skip_reason = 'not 1D';
                samples{k} = s;
                continue;
            end

            %% 3. T2* 推定 (E-3a: FID 時間域直接フィットを一次推定法として使用)
            % 動機: スペクトル域 FWHM には磁場不均一性・ベースライン・重なりピーク等
            % による付加的広幅化が混入し T2* が過小推定される (E-3 校正で lb_scale=0.5
            % がグリッド最小値として選ばれ続けた原因)。FID 時間域フィットは
            % 支配的ピークを離調後に指数減衰フィットするため, このバイアスを回避する。
            t2star_fid = NaN;
            try
                t2star_fid = nmr.processing.estimateT2starFid(nmrData);
            catch ME_fid
                if opt.verbose
                    nmr.util.log.warn('%s: estimateT2starFid failed: %s', ds_id, ME_fid.message);
                end
            end

            %% 4. スペクトル域推定 (比較用・FID 失敗時フォールバック)
            % 窓なし FFT + pickPeaks + fitPeaks でスペクトル域 T2* を測定する。
            % FID 推定が成功していれば t2star_fid を優先し, こちらは比較記録のみ。
            t2star_spec = NaN;
            d_nowin = [];  %#ok<NASGU>
            try
                d_nowin = nmr.processing.doFFT(nmrData, 'firstPointCorr', true);
                d_nowin = nmr.processing.autoPhase(d_nowin);
                try
                    d_nowin = nmr.processing.correctBaseline(d_nowin);
                catch
                    % ベースライン補正失敗は無視
                end
                d_nowin = nmr.processing.pickPeaks(d_nowin);
                d_nowin = nmr.processing.fitPeaks(d_nowin);
                if isfield(d_nowin, 'peaks') && isfield(d_nowin.peaks, 'fit_t2star') && ...
                        ~isempty(d_nowin.peaks.fit_t2star)
                    t2vals = d_nowin.peaks.fit_t2star(:);
                    t2vals = t2vals(isfinite(t2vals) & t2vals > 0);
                    if ~isempty(t2vals)
                        t2star_spec = median(t2vals);
                    end
                end
            catch ME_spec
                if opt.verbose
                    nmr.util.log.warn('%s: fitPeaks failed: %s', ds_id, ME_spec.message);
                end
            end

            %% T2* 推定値の選択 (FID 優先)
            if isfinite(t2star_fid) && t2star_fid > 0
                t2star     = t2star_fid;
                t2starMethod = 'fid';
            elseif isfinite(t2star_spec) && t2star_spec > 0
                t2star     = t2star_spec;
                t2starMethod = 'spec';
                if opt.verbose
                    nmr.util.log.info('%s: using spec T2* (FID failed): %.4f s', ds_id, t2star);
                end
            else
                % フォールバック: 窓なしスペクトルの最大ピーク FWHM
                if ~isempty(d_nowin) && isfield(d_nowin, 'spec') && ~isempty(d_nowin.spec.data)
                    t2star = i_estimateT2starFromSpectrum_(d_nowin);
                else
                    t2star = NaN;
                end
                t2starMethod = 'fallback_fwhm';
                if opt.verbose && isfinite(t2star)
                    nmr.util.log.info('%s: T2* from FWHM fallback: %.4f s', ds_id, t2star);
                end
            end

            if opt.verbose && isfinite(t2star_fid) && isfinite(t2star_spec)
                nmr.util.log.info('%s: T2* FID=%.3f ms, SPEC=%.3f ms (ratio=%.2f)', ...
                    ds_id, t2star_fid*1e3, t2star_spec*1e3, t2star_fid/t2star_spec);
            end

            if ~isfinite(t2star) || t2star <= 0
                s.skip_reason   = 'could not estimate T2*';
                s.t2star_fid    = t2star_fid;
                s.t2star_spec   = t2star_spec;
                s.t2star_method = t2starMethod;
                samples{k} = s;
                continue;
            end

            %% 5. optimizeMatchedLbScale(objective='snr') で raw 測定
            optResult = nmr.processing.optimizeMatchedLbScale(nmrData, ...
                't2star',       t2star, ...
                'lbCandidates', lbCandidates, ...
                'firstPointCorr', true, ...
                'autoPhase',    false, ...
                'objective',    'snr');

            % lbCandidates が一致する保証がないため再マッピング
            snrVals = nan(1, numel(lbCandidates));
            lwVals  = nan(1, numel(lbCandidates));
            for ci = 1:numel(lbCandidates)
                idx = find(abs(optResult.lb_candidates - lbCandidates(ci)) < 1e-9, 1);
                if ~isempty(idx)
                    snrVals(ci) = optResult.snr_values(idx);
                    lwVals(ci)  = optResult.linewidth_hz_values(idx);
                end
            end

            %% 6. 自然線幅チェック（lb_scale=1.0 の値）
            naturalLw = lwVals(idx1);
            if ~isfinite(naturalLw)
                s.skip_reason = 'NaN linewidth at lb_scale=1.0';
                samples{k} = s;
                continue;
            end
            if naturalLw > opt.maxLwHz
                s.skip_reason = sprintf('natural lw=%.1f Hz > maxLwHz=%.1f Hz', naturalLw, opt.maxLwHz);
                samples{k} = s;
                if opt.verbose
                    nmr.util.log.warn('%s: skipped (poor shimming): lw=%.1f Hz', ds_id, naturalLw);
                end
                continue;
            end

            %% サンプル記録
            s.t2star        = t2star;
            s.t2star_fid    = t2star_fid;
            s.t2star_spec   = t2star_spec;
            s.t2star_method = t2starMethod;
            s.snr_values    = snrVals;
            s.lw_hz_values  = lwVals;
            s.natural_lw_hz = naturalLw;
            s.valid         = true;
            nValid = nValid + 1;

        catch ME
            s.skip_reason = ME.message;
            if opt.verbose
                nmr.util.log.warn('%s: failed: %s', ds_id, ME.message);
            end
        end

        samples{k} = s;
    end

    if opt.verbose
        nmr.util.log.info('Phase 1 complete: %d/%d samples valid', nValid, nSamples);
    end

    if nValid == 0
        error('nmr:calib:noValidSamples', 'No valid samples collected. Cannot calibrate.');
    end

    %% ── Phase 2: 解析的校正 ─────────────────────────────────────────
    % 有効サンプルのみ取り出す
    validMask  = cellfun(@(s) s.valid, samples);
    validSamples = samples(validMask);
    nV = numel(validSamples);

    % 自然線幅の統計
    naturalLws = cellfun(@(s) s.natural_lw_hz, validSamples);
    nlwStats.median  = median(naturalLws);
    nlwStats.mean    = mean(naturalLws);
    nlwStats.std     = std(naturalLws);
    nlwStats.min     = min(naturalLws);
    nlwStats.max     = max(naturalLws);
    nlwStats.p25     = prctile(naturalLws, 25);
    nlwStats.p75     = prctile(naturalLws, 75);

    if opt.verbose
        nmr.util.log.info('Natural LW (lb=1.0): median=%.2f Hz, p25=%.2f, p75=%.2f, range=[%.2f, %.2f]', ...
            nlwStats.median, nlwStats.p25, nlwStats.p75, nlwStats.min, nlwStats.max);
    end

    % SNR gain ratio (lb_scale=2.0 vs 1.0) の統計
    snrGains = zeros(nV, 1);
    for si = 1:nV
        snr1 = validSamples{si}.snr_values(idx1);
        idxMax = numel(lbCandidates);
        snrMax = validSamples{si}.snr_values(idxMax);
        if isfinite(snr1) && isfinite(snrMax) && snr1 > 0
            snrGains(si) = (snrMax - snr1) / snr1;
        else
            snrGains(si) = NaN;
        end
    end
    snrGainStats.median = nanmedian(snrGains);
    snrGainStats.mean   = nanmean(snrGains);
    snrGainStats.max    = nanmax(snrGains);

    if opt.verbose
        nmr.util.log.info('SNR gain (lb=%.4g vs lb=1.0): median=%+.1f%%, max=%+.1f%%', ...
            lbCandidates(end), 100*snrGainStats.median, 100*snrGainStats.max);
    end

    %% グリッド解析: (w, lwRef) で各サンプルの best_lb_scale を再計算
    % スコア式 (乗算ペナルティ): score = snr / (1 + w * max(0, lw/lwRef - 1))
    % 校正目標: lb_scale > 1.25 の選択を防ぐ (lb=0.5-1.0 の選択は許容・推奨)
    % 注: 加算式 (score = snr - w*penalty) は実測 SNR(2000-20000) に対して
    %     w=0.5 が 5 桁小さく無効。乗算式はスケール不変 (2026-03-27 校正確認)。
    nW   = numel(wGrid);
    nRef = numel(lwRefGrid);
    nC   = numel(lbCandidates);  %#ok<NASGU>

    % frac1_0(iW, iRef)        = lb_scale=1.0 を選ぶサンプルの割合
    % fracOverBroad(iW, iRef)  = lb_scale > 1.25 を選ぶサンプルの割合
    % fracOverBroadNoW(iRef)   = penalty なし (w=0) で lb > 1.25 を選ぶ割合
    frac1_0         = zeros(nW, nRef);
    fracOverBroad   = zeros(nW, nRef);
    fracOverBroadNoW = zeros(1, nRef);

    for iRef = 1:nRef
        lRef = lwRefGrid(iRef);
        % まず w=0 (penalty なし) での over-broadening 率を計算
        cnt = 0; cntOB = 0;
        for si = 1:nV
            snrVec = validSamples{si}.snr_values;
            if ~any(isfinite(snrVec)), continue; end
            [~, iBest] = max(snrVec);
            if lbCandidates(iBest) > 1.25, cntOB = cntOB + 1; end
            cnt = cnt + 1;
        end
        if cnt > 0, fracOverBroadNoW(iRef) = cntOB / cnt; end
    end

    for iW = 1:nW
        for iRef = 1:nRef
            w    = wGrid(iW);
            lRef = lwRefGrid(iRef);

            cnt10 = 0;
            cntOB = 0;
            cntOK = 0;

            for si = 1:nV
                snrVec = validSamples{si}.snr_values;
                lwVec  = validSamples{si}.lw_hz_values;
                if ~any(isfinite(snrVec))
                    continue;
                end

                % 乗算ペナルティ: score = snr / (1 + w * max(0, lw/lwRef - 1))
                penaltyVec = max(0, lwVec ./ lRef - 1);
                scoreVec   = snrVec ./ (1.0 + w .* penaltyVec);
                scoreVec(~isfinite(snrVec)) = -Inf;
                [~, iBest] = max(scoreVec);
                bestLb = lbCandidates(iBest);

                cntOK = cntOK + 1;
                if abs(bestLb - 1.0) < 1e-9
                    cnt10 = cnt10 + 1;
                end
                if bestLb > 1.25
                    cntOB = cntOB + 1;
                end
            end

            if cntOK > 0
                frac1_0(iW, iRef)       = cnt10 / cntOK;
                fracOverBroad(iW, iRef) = cntOB / cntOK;
            end
        end
    end

    %% Phase 3: 推奨値の選定 ─────────────────────────────────────────
    % 校正目標: lb_scale > 1.25 の選択を防ぐ。lb=0.5-0.75 選択は正常動作。
    % fracOverBroadNoW = w=0 で lb > 1.25 を選ぶ割合 (ペナルティ不要なら0)
    % fracOverBroad    = 指定 (w,lwRef) で lb > 1.25 を選ぶ割合 (目標: 0%)
    recommended = struct();
    recommended.w         = NaN;
    recommended.lwRef     = NaN;
    recommended.frac1_0   = 0;
    recommended.fracOverBroad     = 0;
    recommended.fracOverBroadNoW  = 0;
    recommended.note      = '';

    % まず過剰広幅化が w=0 でも起こらないかチェック
    if all(fracOverBroadNoW == 0)
        % 全サンプル高SNR → lb > 1.25 は純 SNR でも選ばれない → penalty 不要
        recommended.w     = wGrid(1);  % 最小値
        recommended.lwRef = lwRefGrid(end);  % 最大値 (最緩和かつ安全側)
        recommended.frac1_0 = frac1_0(1, end);
        recommended.fracOverBroad    = 0;
        recommended.fracOverBroadNoW = 0;
        recommended.note = 'No over-broadening in tested samples (all high-SNR). lb=0.5-0.75 selected naturally. Penalty is a safety net for low-SNR/broad-peak scenarios.';
    else
        % lb > 1.25 が w=0 で選ばれるサンプルが存在 → penalty で防止する点を探す
        bestScore = -Inf;
        for iRef = 1:nRef
            for iW = 1:nW
                if fracOverBroad(iW, iRef) == 0
                    % lb > 1.25 完全防止
                    score = frac1_0(iW, iRef) - fracOverBroad(iW, iRef);
                    if score > bestScore || ...
                            (score == bestScore && wGrid(iW) < recommended.w)
                        bestScore = score;
                        recommended.w     = wGrid(iW);
                        recommended.lwRef = lwRefGrid(iRef);
                        recommended.frac1_0          = frac1_0(iW, iRef);
                        recommended.fracOverBroad     = 0;
                        recommended.fracOverBroadNoW  = fracOverBroadNoW(iRef);
                        recommended.note = sprintf( ...
                            'lb>1.25 prevented: 0%%. Without penalty: %.0f%% select lb>1.25.', ...
                            100*fracOverBroadNoW(iRef));
                    end
                    break;
                end
            end
        end
        if ~isfinite(recommended.w)
            % 防止できない点を最小 fracOverBroad の点で妥協
            [minOB, idxMin] = min(fracOverBroad(:));
            [iW, iRef] = ind2sub([nW, nRef], idxMin);
            recommended.w     = wGrid(iW);
            recommended.lwRef = lwRefGrid(iRef);
            recommended.frac1_0          = frac1_0(iW, iRef);
            recommended.fracOverBroad     = minOB;
            recommended.fracOverBroadNoW  = fracOverBroadNoW(iRef);
            recommended.note = sprintf( ...
                'Could not fully prevent lb>1.25. Best: %.0f%% still over-broad.', 100*minOB);
        end
    end

    %% ── 表示出力 ─────────────────────────────────────────────────────
    if opt.verbose
        fprintf('\n=== Calibration Grid: fraction selecting lb_scale=1.0 (multiplicative penalty) ===\n');
        fprintf('%7s', 'w\\lwRef');
        for iRef = 1:nRef, fprintf('%7.1f', lwRefGrid(iRef)); end
        fprintf('\n%s\n', repmat('-', 1, 7 + 7*nRef));
        for iW = 1:nW
            fprintf('%7.3g', wGrid(iW));
            for iRef = 1:nRef
                fprintf('%6.0f%%', 100*frac1_0(iW, iRef));
            end
            fprintf('\n');
        end

        fprintf('\n=== Over-broadening prevention: fraction selecting lb_scale > 1.25 ===\n');
        fprintf('   (w=0 row shows raw baseline; lower = better penalty effect)\n');
        fprintf('%7s', 'w\\lwRef');
        for iRef = 1:nRef, fprintf('%7.1f', lwRefGrid(iRef)); end
        fprintf('\n%s\n', repmat('-', 1, 7 + 7*nRef));
        % Print w=0 baseline
        fprintf('%7s', 'w=0');
        for iRef = 1:nRef, fprintf('%6.0f%%', 100*fracOverBroadNoW(iRef)); end
        fprintf('\n');
        for iW = 1:nW
            fprintf('%7.3g', wGrid(iW));
            for iRef = 1:nRef
                fprintf('%6.0f%%', 100*fracOverBroad(iW, iRef));
            end
            fprintf('\n');
        end

        fprintf('\n=== Natural Linewidth Distribution (N=%d valid samples) ===\n', nV);
        fprintf('  Median: %.2f Hz    Mean: %.2f +/- %.2f Hz\n', ...
            nlwStats.median, nlwStats.mean, nlwStats.std);
        fprintf('  [min, p25, p75, max] = [%.2f, %.2f, %.2f, %.2f] Hz\n', ...
            nlwStats.min, nlwStats.p25, nlwStats.p75, nlwStats.max);
        fprintf('  SNR gain at lb=%.4g vs lb=1.0: median=%+.1f%%, max=%+.1f%%\n\n', ...
            lbCandidates(end), 100*snrGainStats.median, 100*snrGainStats.max);

        fprintf('=== RECOMMENDATION (score: multiplicative penalty, target=prevent lb>1.25) ===\n');
        fprintf('  lwPenaltyWeight = %.4g\n', recommended.w);
        fprintf('  lwRefHz         = %.4g\n', recommended.lwRef);
        fprintf('  Result: %s\n\n', recommended.note);

        % 各サンプルの詳細 (E-3a: FID vs スペクトル T2* 比較列を追加)
        fprintf('=== Per-sample metrics (E-3a: FID vs SPEC T2*) ===\n');
        fprintf('%-12s  %-8s  %10s  %10s  %6s  %8s  %8s  %8s\n', ...
            'dataset_id', 'vendor', 'T2*FID(ms)', 'T2*SPEC(ms)', 'Method', ...
            'NatLW(Hz)', 'SNR(lb=1)', 'SNRgain');
        fprintf('%s\n', repmat('-', 1, 90));
        for si = 1:nV
            ss = validSamples{si};
            snrAt1 = ss.snr_values(idx1);
            snrAtMax = ss.snr_values(end);
            gain = NaN;
            if isfinite(snrAt1) && snrAt1 > 0 && isfinite(snrAtMax)
                gain = 100*(snrAtMax - snrAt1)/snrAt1;
            end
            t2fid_ms  = ss.t2star_fid  * 1e3;
            t2spec_ms = ss.t2star_spec * 1e3;
            method_str = ss.t2star_method;
            if isnan(t2fid_ms),  t2fid_str  = '       NaN'; else, t2fid_str  = sprintf('%10.2f', t2fid_ms);  end
            if isnan(t2spec_ms), t2spec_str = '       NaN'; else, t2spec_str = sprintf('%10.2f', t2spec_ms); end
            fprintf('%-12s  %-8s  %s  %s  %6s  %8.2f  %8.1f  %+7.1f%%\n', ...
                ss.dataset_id, ss.vendor, t2fid_str, t2spec_str, method_str, ...
                ss.natural_lw_hz, snrAt1, gain);
        end
        % E-3a: T2* ratio 統計
        t2ratios = cellfun(@(ss) ss.t2star_fid / ss.t2star_spec, validSamples);
        validRatios = t2ratios(isfinite(t2ratios) & t2ratios > 0);
        if ~isempty(validRatios)
            fprintf('\nT2* FID/SPEC ratio: median=%.2f, mean=%.2f, range=[%.2f, %.2f]\n', ...
                median(validRatios), mean(validRatios), min(validRatios), max(validRatios));
            fprintf('(>1.0 = FID larger → lb_scale should improve toward 1.0)\n');
        end
    end

    %% ── キャリブレーション表の作成 ───────────────────────────────────
    nRows = nW * nRef;
    wVec        = zeros(nRows, 1);
    lwRefVec    = zeros(nRows, 1);
    frac10Vec   = zeros(nRows, 1);
    fracOBVec   = zeros(nRows, 1);
    ri = 1;
    for iW = 1:nW
        for iRef = 1:nRef
            wVec(ri)     = wGrid(iW);
            lwRefVec(ri) = lwRefGrid(iRef);
            frac10Vec(ri)  = frac1_0(iW, iRef);
            fracOBVec(ri)  = fracOverBroad(iW, iRef);
            ri = ri + 1;
        end
    end
    calibTable = table(wVec, lwRefVec, frac10Vec, fracOBVec, ...
        'VariableNames', {'w', 'lwRefHz', 'frac_lb1_0', 'frac_overBroad'});

    %% ── レポート構造体 ───────────────────────────────────────────────
    report.samples               = samples;
    report.valid_samples         = validSamples;
    report.n_valid               = nV;
    report.n_total               = nSamples;
    report.lb_candidates         = lbCandidates;
    report.w_grid                = wGrid;
    report.lw_ref_grid           = lwRefGrid;
    report.frac1_0_matrix        = frac1_0;
    report.frac_overbroad_matrix = fracOverBroad;
    report.frac_overbroad_no_w   = fracOverBroadNoW;
    report.calib_table           = calibTable;
    report.natural_lw_stats      = nlwStats;
    report.snr_gain_stats        = snrGainStats;
    report.recommended           = recommended;
    report.target_pct            = opt.targetPct;
    report.penalty_formula       = 'multiplicative: score = snr / (1 + w * max(0, lw/lwRef - 1))';

    %% ── 結果保存 ─────────────────────────────────────────────────────
    if opt.saveResults
        interDir = fullfile(projectRoot, 'result', 'intermediate');
        if ~isfolder(interDir), mkdir(interDir); end

        % 生データ保存 (.mat)
        matPath = fullfile(interDir, 'matched_calib_data.mat');
        save(matPath, 'report');

        % JSON 推奨値保存
        jsonResult = struct();
        jsonResult.recommended_lw_penalty_weight = recommended.w;
        jsonResult.recommended_lw_ref_hz         = recommended.lwRef;
        jsonResult.frac_lb1_0                    = recommended.frac1_0;
        jsonResult.frac_overBroad_with_penalty   = recommended.fracOverBroad;
        jsonResult.frac_overBroad_no_penalty     = recommended.fracOverBroadNoW;
        jsonResult.note                          = recommended.note;
        jsonResult.penalty_formula = 'multiplicative: score = snr / (1 + w * max(0, lw/lwRef - 1))';
        jsonResult.n_valid_samples               = nV;
        jsonResult.natural_lw_median_hz          = nlwStats.median;
        jsonResult.natural_lw_p25_hz             = nlwStats.p25;
        jsonResult.natural_lw_p75_hz             = nlwStats.p75;
        jsonResult.snr_gain_median_pct           = 100 * snrGainStats.median;
        jsonResult.calibration_grid              = struct( ...
            'w_grid', num2cell(wGrid), ...
            'lw_ref_grid', num2cell(lwRefGrid));
        jsonPath = fullfile(interDir, 'matched_calib_result.json');
        fid = fopen(jsonPath, 'w', 'n', 'UTF-8');
        fprintf(fid, '%s', jsonencode(jsonResult, 'PrettyPrint', true));
        fclose(fid);

        if opt.verbose
            nmr.util.log.info('Results saved: %s', matPath);
            nmr.util.log.info('JSON saved:    %s', jsonPath);
        end
    end
end

%% ── ローカルヘルパー ─────────────────────────────────────────────────

function nmrData = loadByVendor_(absPath, vendor)
    switch upper(vendor)
        case 'VARIAN'; nmrData = nmr.io.loadVarian(absPath);
        case 'BRUKER'; nmrData = nmr.io.loadBruker(absPath);
        case 'JEOL';   nmrData = nmr.io.loadJeol(absPath);
        otherwise
            dv = nmr.io.detectVendor(absPath);
            switch dv
                case 'Varian'; nmrData = nmr.io.loadVarian(absPath);
                case 'Bruker'; nmrData = nmr.io.loadBruker(absPath);
                case 'JEOL';   nmrData = nmr.io.loadJeol(absPath);
                otherwise
                    error('nmr:calib:unknownVendor', 'Cannot determine vendor: %s', absPath);
            end
    end
end

function t2star = i_estimateT2starFromSpectrum_(nmrData)
% スペクトル最大ピークの FWHM から T2* を推定 (fitPeaks フォールバック)
    try
        y    = real(nmrData.spec.data(:));
        xHz  = nmrData.spec.hz(:);
        [pk, iPk] = max(y);
        if ~isfinite(pk) || pk <= 0 || iPk <= 1 || iPk >= numel(y)
            t2star = NaN;
            return;
        end
        half = 0.5 * pk;
        iL = iPk;
        while iL > 1 && y(iL) > half
            iL = iL - 1;
        end
        iR = iPk;
        while iR < numel(y) && y(iR) > half
            iR = iR + 1;
        end
        % 補間で精度向上
        if iL >= 1 && iL < iPk && y(iL+1) ~= y(iL)
            fL = iL + (half - y(iL)) / (y(iL+1) - y(iL));
        else
            fL = iL;
        end
        if iR <= numel(y) && iR > iPk && y(iR-1) ~= y(iR)
            fR = iR - (half - y(iR)) / (y(iR-1) - y(iR));
        else
            fR = iR;
        end
        hzPerBin = abs(xHz(2) - xHz(1));
        fwhm_hz  = abs(fR - fL) * hzPerBin;
        if fwhm_hz > 0
            t2star = 1 / (pi * fwhm_hz);
        else
            t2star = NaN;
        end
    catch
        t2star = NaN;
    end
end
