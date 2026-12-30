function result = optimizeMatchedLbScale(nmrData, varargin)
% nmr.processing.optimizeMatchedLbScale - Auto-search matched_lb_scale by objective score
%
% Usage:
%   result = nmr.processing.optimizeMatchedLbScale(nmrData, 't2star', 0.08);
%   result = nmr.processing.optimizeMatchedLbScale(nmrData, ...
%       't2star', 0.08, 'lbCandidates', [0.5 0.75 1.0 1.25 1.5], ...
%       'zeroFillFactor', 2, 'autoPhase', false);
%
% Options (Name-Value):
%   't2star'         (required, scalar > 0)   T2* estimate used by matched filter
%   'lbCandidates'   (numeric vector, default [0.5 0.75 1 1.25 1.5 2.0])
%   'zeroFillFactor' (scalar >= 1, default 1)
%   'firstPointCorr' (logical, default true) - passed to doFFT only when given;
%                    otherwise doFFT's own rule applies, so data with
%                    proc.first_point_corr_skip keeps its first point
%   'autoPhase'      (logical, default false)
%   'noiseFrac'      (scalar in (0,0.5), default 0.05)
%   'noiseRegion'    (1x2 double, default [])
%   'objective'      ('snr' | 'snr_lw', default 'snr_lw')
%   'lwPenaltyWeight' (scalar >= 0, default 0.5)
%   'lwRefHz'        (scalar > 0, default 2.5)
%
% Output:
%   result.best_lb_scale   - chosen candidate (max score)
%   result.best_snr        - best SNR
%   result.best_score      - best objective score
%   result.lb_candidates   - candidate vector used
%   result.snr_values      - SNR per candidate (NaN on failed candidate)
%   result.linewidth_hz_values - apparent linewidth (Hz) per candidate
%   result.score_values    - objective score per candidate
%   result.t2star          - T2* used for scan
%   result.n_valid         - number of successful candidates
%
% Notes:
%   - Uses a copy of nmrData for each candidate (no in-place mutation)
%   - Search path per candidate: applyWindow(matched) -> zeroFill(optional)
%     -> doFFT -> autoPhase(optional) -> estimateSNR
%   - objective='snr_lw': multiplicative penalty
%       score = snr / (1 + lwPenaltyWeight * max(0, lwHz/lwRefHz - 1))
%     Calibrated defaults (2026-03-27, N=5 real 1H spectra):
%       Natural LW at lb=1.0: median=2.20 Hz, range=[1.0, 2.9] Hz
%       lwRefHz=2.5 (natural-LW p50 * 1.15), lwPenaltyWeight=0.5 (50%% SNR
%       reduction when lw reaches 2*lwRefHz). Additive form was scale-
%       dependent (w=0.5 << typical SNR 2000-20000) and effectively inert.
%
% See also: nmr.processing.applyWindow, nmr.processing.estimateT2starFid,
%           nmr.processing.fitPeaks

    p = inputParser;
    addParameter(p, 't2star', [], @(x) isnumeric(x) && isscalar(x) && isfinite(x) && x > 0);
    addParameter(p, 'lbCandidates', [0.5 0.75 1.0 1.25 1.5 2.0], ...
        @(x) isnumeric(x) && isvector(x) && ~isempty(x));
    addParameter(p, 'zeroFillFactor', 1, @(x) isnumeric(x) && isscalar(x) && isfinite(x) && x >= 1);
    addParameter(p, 'firstPointCorr', true, @islogical);
    addParameter(p, 'autoPhase', false, @islogical);
    addParameter(p, 'noiseFrac', 0.05, @(x) isnumeric(x) && isscalar(x) && x > 0 && x < 0.5);
    addParameter(p, 'noiseRegion', [], @(x) isempty(x) || (isnumeric(x) && numel(x) == 2));
    addParameter(p, 'objective', 'snr_lw', @(x) ischar(x) || isstring(x));
    addParameter(p, 'lwPenaltyWeight', 0.5, @(x) isnumeric(x) && isscalar(x) && isfinite(x) && x >= 0);
    addParameter(p, 'lwRefHz', 2.5, @(x) isnumeric(x) && isscalar(x) && isfinite(x) && x > 0);
    parse(p, varargin{:});

    t2star = p.Results.t2star;
    if isempty(t2star)
        error('nmr:processing:optimizeMatchedLbScale:missingT2star', ...
            't2star is required for matched_lb_scale optimization.');
    end

    lbCandidates = i_validateCandidateGrid_(p.Results.lbCandidates);

    zfFactor       = p.Results.zeroFillFactor;
    % Forward only an explicit choice, so that doFFT can honour
    % proc.first_point_corr_skip (ADR-013 B-4 rev.1).
    fftArgs = {};
    if ~ismember('firstPointCorr', p.UsingDefaults)
        fftArgs = {'firstPointCorr', p.Results.firstPointCorr};
    end
    doAutoPhase    = p.Results.autoPhase;
    noiseFrac      = p.Results.noiseFrac;
    noiseRegion    = p.Results.noiseRegion;
    objective      = lower(string(p.Results.objective));
    lwPenaltyW     = p.Results.lwPenaltyWeight;
    lwRefHz        = p.Results.lwRefHz;

    if ~ismember(objective, ["snr", "snr_lw"])
        error('nmr:processing:optimizeMatchedLbScale:badObjective', ...
            'objective must be ''snr'' or ''snr_lw''.');
    end

    nCand = numel(lbCandidates);
    snrValues = NaN(1, nCand);
    lwHzValues = NaN(1, nCand);
    scoreValues = NaN(1, nCand);

    for i = 1:nCand
        lbScale = lbCandidates(i);
        try
            d = nmrData;
            d = nmr.processing.applyWindow(d, 'matched', 't2star', t2star, 'lbScale', lbScale);
            if zfFactor > 1
                d = nmr.processing.zeroFill(d, 'factor', zfFactor);
            end
            d = nmr.processing.doFFT(d, fftArgs{:});
            if doAutoPhase
                d = nmr.processing.autoPhase(d);
            end

            if isempty(noiseRegion)
                d = nmr.processing.estimateSNR(d, 'noiseFrac', noiseFrac);
            else
                d = nmr.processing.estimateSNR(d, 'noiseRegion', noiseRegion);
            end
            snrValues(i) = d.proc.snr;
            lwHzValues(i) = i_estimateLinewidthHz_(d);

            if objective == "snr"
                scoreValues(i) = snrValues(i);
            else
                % Multiplicative penalty: score = snr / (1 + w * max(0, lw/lwRef - 1))
                % Additive form (score = snr - w*penalty) becomes invalid at w=0.5 for
                % real-world SNR values (2000-20000) (calibration experiment 2026-03-27).
                % Multiplicative form is scale-invariant with respect to SNR.
                penalty = max(0, lwHzValues(i) / lwRefHz - 1);
                scoreValues(i) = snrValues(i) / (1.0 + lwPenaltyW * penalty);
            end
        catch ME
            nmr.util.log.warn('optimizeMatchedLbScale: candidate %.4g failed: %s', lbScale, ME.message);
        end
    end

    validMask = isfinite(scoreValues);
    if ~any(validMask)
        error('nmr:processing:optimizeMatchedLbScale:noValidCandidate', ...
            'All lbCandidates failed during objective evaluation.');
    end

    scoreValid = scoreValues;
    scoreValid(~validMask) = -Inf;
    [bestScore, iBest] = max(scoreValid);

    result = struct();
    result.best_lb_scale = lbCandidates(iBest);
    result.best_snr      = snrValues(iBest);
    result.best_score    = bestScore;
    result.lb_candidates = lbCandidates;
    result.snr_values    = snrValues;
    result.linewidth_hz_values = lwHzValues;
    result.score_values  = scoreValues;
    result.t2star        = t2star;
    result.n_valid       = sum(validMask);
    result.objective     = char(objective);
    result.lw_penalty_weight  = lwPenaltyW;
    result.lw_ref_hz          = lwRefHz;
    result.penalty_formula    = 'multiplicative: score = snr / (1 + w * max(0, lw/lwRef - 1))';

    nmr.util.log.info('optimizeMatchedLbScale: best_lb_scale=%.4g, bestScore=%.3f, bestSNR=%.3f (%d/%d valid)', ...
        result.best_lb_scale, result.best_score, result.best_snr, result.n_valid, nCand);
end

function lbCandidates = i_validateCandidateGrid_(rawCandidates)
    lbCandidates = rawCandidates(:).';
    lbCandidates = lbCandidates(isfinite(lbCandidates) & lbCandidates > 0);
    lbCandidates = unique(lbCandidates, 'stable');

    if numel(lbCandidates) < 3
        error('nmr:processing:optimizeMatchedLbScale:badCandidates', ...
            'lbCandidates must contain at least 3 finite positive unique values.');
    end

    if ~issorted(lbCandidates)
        nmr.util.log.warn('optimizeMatchedLbScale: lbCandidates were not sorted; sorting ascending.');
        lbCandidates = sort(lbCandidates, 'ascend');
    end

    if ~any(abs(lbCandidates - 1.0) < 1e-12)
        lbCandidates(end+1) = 1.0;
        lbCandidates = sort(unique(lbCandidates), 'ascend');
        nmr.util.log.warn('optimizeMatchedLbScale: lbCandidates did not include 1.0; inserted baseline candidate.');
    end

    spanRatio = max(lbCandidates) / min(lbCandidates);
    if spanRatio < 1.2
        nmr.util.log.warn('optimizeMatchedLbScale: candidate grid span is narrow (max/min=%.3f).', spanRatio);
    end
end

function lwHz = i_estimateLinewidthHz_(nmrData)
    y = real(nmrData.spec.data(:));
    xHz = nmrData.spec.hz(:);

    [peakVal, iPk] = max(y);
    if ~isfinite(peakVal) || peakVal <= 0 || iPk <= 1 || iPk >= numel(y)
        lwHz = NaN;
        return;
    end

    halfVal = 0.5 * peakVal;

    iL = iPk;
    while iL > 1 && y(iL) > halfVal
        iL = iL - 1;
    end
    if iL == iPk || iL == numel(y)
        lwHz = NaN;
        return;
    end

    iR = iPk;
    while iR < numel(y) && y(iR) > halfVal
        iR = iR + 1;
    end
    if iR == iPk || iR == 1
        lwHz = NaN;
        return;
    end

    xL = i_interpXAtY_(xHz(iL), xHz(iL+1), y(iL), y(iL+1), halfVal);
    xR = i_interpXAtY_(xHz(iR-1), xHz(iR), y(iR-1), y(iR), halfVal);
    lwHz = abs(xR - xL);
end

function x = i_interpXAtY_(x1, x2, y1, y2, yTarget)
    dy = y2 - y1;
    if abs(dy) < eps
        x = 0.5 * (x1 + x2);
    else
        t = (yTarget - y1) / dy;
        x = x1 + t * (x2 - x1);
    end
end
