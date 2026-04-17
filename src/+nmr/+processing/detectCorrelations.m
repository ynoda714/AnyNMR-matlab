function nmrData = detectCorrelations(nmrData, varargin)
% nmr.processing.detectCorrelations - Detect 2D NMR cross-peaks and populate nmrData.correlations
%
% Usage:
%   nmrData = nmr.processing.detectCorrelations(nmrData);
%   nmrData = nmr.processing.detectCorrelations(nmrData, 'MinHeight', 0.1);
%   nmrData = nmr.processing.detectCorrelations(nmrData, 'Type', 'HSQC');
%
% Options (Name-Value):
%   'MinHeight'  (double in (0,1), default 0.05)
%                Fraction of the spectral maximum used as detection threshold.
%                Points below this level are excluded from cross-peak candidates.
%   'HalfWin'    (int >= 1, default 3)
%                Half-window size (samples) for local-maximum detection.
%                Increase to suppress closely spaced spurious peaks.
%   'Type'       (char, default '')
%                Explicitly specify experiment type: 'COSY'|'TOCSY'|'HSQC'|'N-HSQC'|'HMBC'|'NOESY'
%                When omitted, auto-detected from info.experiment pattern.
%                Even when info.experiment contains 'hsqc', if nucleus_f1='15N' the type
%                is refined to N-HSQC (H-N_1bond) automatically (ADR-023 mapping).
%   'UseAbs'     (logical, default false)
%                true:  use abs(spec.data).
%                false: use real(spec.data) (recommended for phase-corrected data).
%
% Output fields set in nmrData.correlations(k) [ADR-023 rev.1 required fields]:
%   .ppm_f2       (double) - F2 ppm coordinate
%   .ppm_f1       (double) - F1 ppm coordinate
%   .intensity    (double) - normalised intensity (0-1, fraction of max peak)
%   .type         (char)   - experiment type: 'COSY','TOCSY','HSQC','HMBC','NOESY','unknown'
%   .semantic_tag (char)   - semantic label: 'H-H_bond','H-C_1bond','H-C_longrange',
%                            'H-N_1bond','H-H_spatial','' (ADR-023 mapping)
%   .confidence   (double) - confidence score [0-1]; equal to normalised intensity (SNR proxy)
%
% Notes:
%   - raw.dim == 2 and proc.isFT == true are required
%   - spec.data is an (nF2 x nF1) matrix; rows = F2, columns = F1
%   - spec.ppm_f1 must be present (set by doFFT2D)
%   - No Image Processing Toolbox required; Signal Processing Toolbox only
%   - peak_idx_f2 / peak_idx_f1 are optional fields and are not set (ADR-023 rev.1)
%
% See also: nmr.processing.doFFT2D, nmr.processing.pickPeaks (ADR-023)

    %% ---- 事前条件チェック ----
    if ~nmrData.proc.isFT
        error('nmr:processing:detectCorrelations:notFT', ...
            'detectCorrelations requires proc.isFT=true. Call doFFT2D first.');
    end
    if nmrData.raw.dim ~= 2
        error('nmr:processing:detectCorrelations:not2D', ...
            'detectCorrelations requires raw.dim=2. Input is %dD.', nmrData.raw.dim);
    end
    if ~isfield(nmrData.spec, 'ppm_f1') || isempty(nmrData.spec.ppm_f1)
        error('nmr:processing:detectCorrelations:missingPpmF1', ...
            'detectCorrelations requires spec.ppm_f1. Call doFFT2D first.');
    end

    %% ---- オプション解析 ----
    p = inputParser;
    addParameter(p, 'MinHeight', 0.05, ...
        @(x) isnumeric(x) && isscalar(x) && x > 0 && x < 1);
    addParameter(p, 'HalfWin',   3, ...
        @(x) isnumeric(x) && isscalar(x) && x >= 1);
    addParameter(p, 'Type', '', @ischar);
    addParameter(p, 'UseAbs', false, @(x) islogical(x) && isscalar(x));
    parse(p, varargin{:});

    minHeightFrac = p.Results.MinHeight;
    halfWin       = round(p.Results.HalfWin);
    typeOverride  = strtrim(p.Results.Type);
    useAbs        = p.Results.UseAbs;

    %% ---- スペクトル取得 ----
    if useAbs
        spec2d = abs(nmrData.spec.data);
    else
        spec2d = real(nmrData.spec.data);
    end
    % spec2d: (nF2 x nF1)

    ppmF2 = nmrData.spec.ppm(:);      % (nF2 x 1) 降順
    ppmF1 = nmrData.spec.ppm_f1(:);   % (nF1 x 1) 降順

    %% ---- 実験タイプ → (type, semantic_tag) 決定 ----
    if ~isempty(typeOverride)
        rawExpStr = typeOverride;
    elseif isfield(nmrData.info, 'experiment') && ~isempty(nmrData.info.experiment)
        rawExpStr = nmrData.info.experiment;
    else
        rawExpStr = '';
    end
    [expType, semTag] = resolveTypeTag_(rawExpStr);

    % Refine HSQC -> N-HSQC when F1 nucleus is 15N (e.g. hsqcetf3gpsi used in 1H-15N experiments)
    if strcmp(expType, 'HSQC') && isempty(typeOverride) && ...
       isfield(nmrData.params, 'nucleus_f1') && strcmp(nmrData.params.nucleus_f1, '15N')
        expType = 'N-HSQC';
        semTag  = 'H-N_1bond';
    end

    %% ---- 閾値・局所最大値検出 ----
    maxVal = max(spec2d(:));
    if maxVal <= 0
        nmr.util.log.warn('detectCorrelations: 正のシグナルがありません。correlations に空配列を設定します');
        nmrData.correlations = buildEmptyCorrelations_();
        nmrData = appendHistory_(nmrData, 0, minHeightFrac, halfWin, expType);
        return;
    end

    threshold = minHeightFrac * maxVal;

    % 局所最大値マスク (Signal Processing Toolbox 不要の純 MATLAB 実装)
    isMax = localMax2D_(spec2d, halfWin);

    % 閾値フィルタ適用
    peakMask = isMax & (spec2d >= threshold);
    [rIdx, cIdx] = find(peakMask);

    nPeaks = numel(rIdx);

    %% ---- correlations struct array 構築 ----
    if nPeaks == 0
        nmr.util.log.warn('detectCorrelations: 検出されたクロスピーク 0 件 (MinHeight=%.3f)', minHeightFrac);
        nmrData.correlations = buildEmptyCorrelations_();
    else
        % 強度で降順ソート
        peakIntensities = spec2d(sub2ind(size(spec2d), rIdx, cIdx));
        [~, sortIdx]    = sort(peakIntensities, 'descend');
        rIdx  = rIdx(sortIdx);
        cIdx  = cIdx(sortIdx);
        peakIntensities = peakIntensities(sortIdx);

        corrArr(nPeaks) = struct( ...
            'ppm_f2', 0, 'ppm_f1', 0, 'intensity', 0, ...
            'type', expType, 'semantic_tag', semTag, 'confidence', 0);

        for k = 1:nPeaks
            normInt = peakIntensities(k) / maxVal;  % 0-1 正規化
            corrArr(k).ppm_f2       = ppmF2(rIdx(k));
            corrArr(k).ppm_f1       = ppmF1(cIdx(k));
            corrArr(k).intensity    = normInt;
            corrArr(k).type         = expType;
            corrArr(k).semantic_tag = semTag;
            corrArr(k).confidence   = normInt;   % proxy: 最大ピーク比 = SNR 代理
        end
        nmrData.correlations = corrArr;
    end

    %% ---- 処理履歴追記 ----
    nmrData = appendHistory_(nmrData, nPeaks, minHeightFrac, halfWin, expType);

    nmr.util.log.info('detectCorrelations: %d クロスピーク検出 [%s / %s]', nPeaks, expType, semTag);

end

% ========================================================================
%  Local functions
% ========================================================================

function [typeOut, semTag] = resolveTypeTag_(expStr)
% ADR-023 実験タイプ → (type, semantic_tag) マッピング (case-insensitive)
%   N-HSQC (1H-15N) は HSQC の前にチェックする
    lower_exp = lower(expStr);
    if contains(lower_exp, 'cosy') || contains(lower_exp, 'dqfcosy')
        typeOut = 'COSY';  semTag = 'H-H_bond';
    elseif contains(lower_exp, 'tocsy')
        typeOut = 'TOCSY'; semTag = 'H-H_bond';
    elseif contains(lower_exp, 'n-hsqc') || contains(lower_exp, 'n_hsqc') || ...
            strcmp(lower_exp, 'nhsqc')
        typeOut = 'N-HSQC'; semTag = 'H-N_1bond';
    elseif contains(lower_exp, 'hsqc') || contains(lower_exp, 'hmqc')
        typeOut = 'HSQC';  semTag = 'H-C_1bond';
    elseif contains(lower_exp, 'hmbc')
        typeOut = 'HMBC';  semTag = 'H-C_longrange';
    elseif contains(lower_exp, 'noesy') || contains(lower_exp, 'roesy')
        typeOut = 'NOESY'; semTag = 'H-H_spatial';
    else
        typeOut = 'unknown'; semTag = '';
    end
end

function mask = localMax2D_(M, halfWin)
% 2D 局所最大値マスクを返す (IPT 不要の純 MATLAB 実装)
%
% M(r,c) をサイズ (2*halfWin+1)^2 の近傍内で最大のとき mask(r,c)=true。
% 境界から halfWin 以内の点は false。
% 同値の複数点が存在する場合は全てに true が立つ。
%
% アルゴリズム: M を各方向に shift して比較（共行列操作でベクトル化）
    [nR, nC] = size(M);
    hw = halfWin;
    mask = true(nR, nC);

    for dr = -hw:hw
        for dc_val = -hw:hw
            if dr == 0 && dc_val == 0
                continue;
            end
            % M(r,c) >= M(r+dr, c+dc_val) を全ての有効領域で確認
            % ソース領域: r=1..nR, c=1..nC  (shifted by [-dr, -dc_val])
            r1 = max(1, 1 - dr);    r2 = min(nR, nR - dr);
            c1 = max(1, 1 - dc_val); c2 = min(nC, nC - dc_val);
            % 比較対象 (シフト先) 領域
            r1s = max(1, 1 + dr);    r2s = min(nR, nR + dr);
            c1s = max(1, 1 + dc_val); c2s = min(nC, nC + dc_val);
            mask(r1:r2, c1:c2) = mask(r1:r2, c1:c2) & ...
                (M(r1:r2, c1:c2) >= M(r1s:r2s, c1s:c2s));
        end
    end

    % 境界除去: 境界 halfWin 点以内は false
    mask([1:hw, end-hw+1:end], :) = false;
    mask(:, [1:hw, end-hw+1:end]) = false;
end

function c = buildEmptyCorrelations_()
% 空の correlations struct array (0 要素) を返す
    c = struct( ...
        'ppm_f2', {}, 'ppm_f1', {}, 'intensity', {}, ...
        'type', {}, 'semantic_tag', {}, 'confidence', {});
end

function nmrData = appendHistory_(nmrData, nPeaks, minHeight, halfWin, expType)
% proc.history に detectCorrelations エントリを追記する
    entry.operation = 'detectCorrelations';
    entry.params    = struct('nPeaks', nPeaks, 'minHeight', minHeight, ...
        'halfWin', halfWin, 'type', expType);
    entry.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS'); %#ok<TNOW1,DATST>
    if ~isfield(nmrData.proc, 'history') || isempty(nmrData.proc.history)
        nmrData.proc.history = entry;
    else
        nmrData.proc.history(end+1) = entry;
    end
end
