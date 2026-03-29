function nmrData = fitPeaks(nmrData, varargin)
% nmr.processing.fitPeaks - Fit Lorentzian or pseudo-Voigt profiles to detected peaks
%
% Requires proc.isFT = true and nmrData.peaks populated by pickPeaks.
%
% Usage:
%   nmrData = nmr.processing.fitPeaks(nmrData);
%   nmrData = nmr.processing.fitPeaks(nmrData, 'model', 'voigt');
%   nmrData = nmr.processing.fitPeaks(nmrData, 'model', 'lorentzian', 'fitRange', 0.1);
%   nmrData = nmr.processing.fitPeaks(nmrData, 'fitMode', 'individual');
%   nmrData = nmr.processing.fitPeaks(nmrData, 'baselineModel', 'none');
%
% Options (Name-Value):
%   'model'     ('lorentzian' | 'voigt', default 'lorentzian')
%               Lorentzian: L(x) = A*(g/2)^2 / ((x-x0)^2 + (g/2)^2)
%               pseudo-Voigt: PV(x) = A*[eta*L_norm(x) + (1-eta)*G_norm(x)]
%               where g = common FWHM, eta in [0,1] (Lorentzian fraction).
%   'fitRange'  (double > 0, ppm, default [])
%               Half-width of fitting window per peak.
%               Default: max(5 * peak.width, 0.05) ppm.
%   'fitMode'   ('auto' | 'individual', default 'auto')
%               'auto': overlapping windows are merged and fitted simultaneously.
%               'individual': each detected peak is fitted independently.
%   'baselineModel' ('none' | 'constant' | 'linear', default 'linear')
%               Local baseline terms fitted together with the line shape model.
%
% Output fields added to nmrData.peaks:
%   .fit_model     char        Model used: 'lorentzian' or 'voigt'
%   .fit_center    (Kx1)       Fitted peak centres (ppm)
%   .fit_height    (Kx1)       Fitted amplitudes
%   .fit_fwhm_ppm  (Kx1)       Fitted FWHM (ppm)
%   .fit_fwhm_hz   (Kx1)       Fitted FWHM (Hz) = fit_fwhm_ppm * bf
%   .fit_t2star    (Kx1)       Estimated T2* (s)  = 1/(pi * fit_fwhm_hz)
%   .fit_r2        (Kx1)       R^2 per peak
%   .fit_area      (Kx1)       Analytical area under fitted peak (ppm units)
%   .fit_residuals {Kx1 cell}  Residuals vector per peak
%   .fit_eta       (Kx1)       Voigt mixing parameter eta (voigt model only)
%   .fit_group     (Kx1)       Group id for simultaneous fit windows
%   .fit_baseline_offset (Kx1) Constant baseline term per peak/group
%   .fit_baseline_slope  (Kx1) Linear baseline slope per peak/group
%
% T2* connection with nmr.relax.fitRelaxation:
%   fit_t2star = 1/(pi * fit_fwhm_hz) is the effective T2 from linewidth.
%   It can serve as an initial estimate for T2_CPMG fitting.
%   Note: T2* (linewidth) <= T2 (CPMG) because T2* includes inhomogeneous broadening.
%
% Requires: Curve Fitting Toolbox (fittype, fit).
% See also: nmr.processing.pickPeaks, nmr.relax.fitRelaxation, ADR-022.

    %% Input validation
    if ~nmrData.proc.isFT
        error('nmr:processing:fitPeaks:notFT', ...
            'fitPeaks requires proc.isFT = true. Call doFFT first.');
    end
    if ~isfield(nmrData, 'peaks') || ~isfield(nmrData.peaks, 'ppm') || ...
            isempty(nmrData.peaks.ppm)
        error('nmr:processing:fitPeaks:noPeaks', ...
            'fitPeaks requires peaks to be detected. Call pickPeaks first.');
    end

    %% Parse options
    p = inputParser;
    addParameter(p, 'model',    'lorentzian', ...
        @(x) ismember(lower(x), {'lorentzian', 'voigt'}));
    addParameter(p, 'fitRange', [], ...
        @(x) isempty(x) || (isnumeric(x) && isscalar(x) && x > 0));
    addParameter(p, 'fitMode', 'auto', ...
        @(x) ismember(lower(x), {'auto', 'individual'}));
    addParameter(p, 'baselineModel', 'linear', ...
        @(x) ismember(lower(x), {'none', 'constant', 'linear'}));
    parse(p, varargin{:});
    model         = lower(p.Results.model);
    fitRangeIn    = p.Results.fitRange;
    fitMode       = lower(p.Results.fitMode);
    baselineModel = lower(p.Results.baselineModel);

    %% Spectrum data
    ppm  = nmrData.spec.ppm(:);        % column, decreasing (ADR-006)
    sRe  = real(nmrData.spec.data(:)); % column
    bf   = nmrData.params.bf;

    peakPpm    = nmrData.peaks.ppm(:);
    peakWidth  = nmrData.peaks.width(:);
    peakHeight = nmrData.peaks.height(:);
    K = numel(peakPpm);

    %% Preallocate outputs
    fit_center   = zeros(K, 1);
    fit_height   = zeros(K, 1);
    fit_fwhm_ppm = zeros(K, 1);
    fit_fwhm_hz  = zeros(K, 1);
    fit_t2star   = zeros(K, 1);
    fit_r2       = zeros(K, 1);
    fit_area     = zeros(K, 1);
    fit_eta      = NaN(K, 1);          % filled for voigt; stays NaN for lorentzian
    fit_residuals = cell(K, 1);
    fit_group            = zeros(K, 1);
    fit_baseline_offset  = zeros(K, 1);
    fit_baseline_slope   = zeros(K, 1);

    %% Determine fitting windows and overlapping groups
    if isempty(fitRangeIn)
        halfWin = max(5 * peakWidth, 0.05);
    else
        halfWin = repmat(fitRangeIn, K, 1);
    end
    groupIdx = assignGroups_(peakPpm, halfWin, fitMode);
    nGroups = max(groupIdx);

    peakInfo = struct('ppm', peakPpm, 'width', peakWidth, 'height', peakHeight);

    %% Fit each peak group
    for g = 1:nGroups
        members = find(groupIdx == g);
        result = fitGroup_(ppm, sRe, bf, peakInfo, members, halfWin, model, baselineModel);
        if ~result.success && numel(members) > 1
            for i = 1:numel(members)
                singleMember = members(i);
                singleResult = fitGroup_(ppm, sRe, bf, peakInfo, singleMember, halfWin, model, baselineModel);
                [fit_center, fit_height, fit_fwhm_ppm, fit_fwhm_hz, fit_t2star, fit_r2, fit_area, fit_eta, fit_residuals, fit_group, fit_baseline_offset, fit_baseline_slope] = ...
                    assignGroupResult_(singleResult, g + i - 1, fit_center, fit_height, fit_fwhm_ppm, fit_fwhm_hz, fit_t2star, fit_r2, fit_area, fit_eta, fit_residuals, fit_group, fit_baseline_offset, fit_baseline_slope);
            end
            continue;
        end

        [fit_center, fit_height, fit_fwhm_ppm, fit_fwhm_hz, fit_t2star, fit_r2, fit_area, fit_eta, fit_residuals, fit_group, fit_baseline_offset, fit_baseline_slope] = ...
            assignGroupResult_(result, g, fit_center, fit_height, fit_fwhm_ppm, fit_fwhm_hz, fit_t2star, fit_r2, fit_area, fit_eta, fit_residuals, fit_group, fit_baseline_offset, fit_baseline_slope);
    end

    %% Store results in nmrData.peaks
    nmrData.peaks.fit_model     = model;
    nmrData.peaks.fit_center    = fit_center;
    nmrData.peaks.fit_height    = fit_height;
    nmrData.peaks.fit_fwhm_ppm  = fit_fwhm_ppm;
    nmrData.peaks.fit_fwhm_hz   = fit_fwhm_hz;
    nmrData.peaks.fit_t2star    = fit_t2star;
    nmrData.peaks.fit_r2        = fit_r2;
    nmrData.peaks.fit_area      = fit_area;
    nmrData.peaks.fit_residuals = fit_residuals;
    nmrData.peaks.fit_group = fit_group;
    nmrData.peaks.fit_baseline_offset = fit_baseline_offset;
    nmrData.peaks.fit_baseline_slope  = fit_baseline_slope;
    if strcmp(model, 'voigt')
        nmrData.peaks.fit_eta = fit_eta;
    end

    actualGroups = max(fit_group);

    %% History
    entry.operation        = 'fitPeaks';
    entry.params.model     = model;
    entry.params.fitRange  = fitRangeIn;
    entry.params.nPeaks    = K;
    entry.params.fitMode   = fitMode;
    entry.params.baselineModel = baselineModel;
    entry.params.nGroups   = actualGroups;
    entry.timestamp        = datestr(now, 'yyyy-mm-dd HH:MM:SS'); %#ok<TNOW1,DATST>
    nmrData.proc.history(end+1) = entry;

    nmr.util.log.info('fitPeaks: fitted %d peak(s) in %d group(s) with model=''%s'', baseline=''%s''', ...
        K, actualGroups, model, baselineModel);
end

function groupIdx = assignGroups_(peakPpm, halfWin, fitMode)
    K = numel(peakPpm);
    if strcmp(fitMode, 'individual') || K <= 1
        groupIdx = (1:K)';
        return;
    end

    [ppmSorted, order] = sort(peakPpm(:));
    halfWinSorted = halfWin(order);
    starts = ppmSorted - halfWinSorted;
    ends   = ppmSorted + halfWinSorted;

    groupSorted = zeros(K, 1);
    groupNo = 1;
    groupSorted(1) = groupNo;
    currentEnd = ends(1);
    for i = 2:K
        if starts(i) <= currentEnd
            groupSorted(i) = groupNo;
            currentEnd = max(currentEnd, ends(i));
        else
            groupNo = groupNo + 1;
            groupSorted(i) = groupNo;
            currentEnd = ends(i);
        end
    end

    groupIdx = zeros(K, 1);
    groupIdx(order) = groupSorted;
end

function result = fitGroup_(ppm, sRe, bf, peakInfo, members, halfWin, model, baselineModel)
    members = members(:);
    [~, order] = sort(peakInfo.ppm(members));
    members = members(order);

    windowMin = min(peakInfo.ppm(members) - halfWin(members));
    windowMax = max(peakInfo.ppm(members) + halfWin(members));
    mask = (ppm >= windowMin) & (ppm <= windowMax);
    ppmWin = ppm(mask);
    sReWin = sRe(mask);

    nBaselineCoeffs = getBaselineCoeffCount_(baselineModel);
    nShapeCoeffs = numel(members) * (3 + double(strcmp(model, 'voigt')));
    minPts = max(4, nBaselineCoeffs + nShapeCoeffs + 1);

    if numel(ppmWin) < minPts
        expandedHalfWin = max(20 * max(peakInfo.width(members), 0.005), 0.1);
        windowMin = min(peakInfo.ppm(members) - expandedHalfWin);
        windowMax = max(peakInfo.ppm(members) + expandedHalfWin);
        mask = (ppm >= windowMin) & (ppm <= windowMax);
        ppmWin = ppm(mask);
        sReWin = sRe(mask);
    end

    if numel(ppmWin) < minPts
        result = makeFallbackResult_(peakInfo, members, bf, model, baselineModel);
        return;
    end

    [ppmSorted, si] = sort(ppmWin);
    sReSorted = sReWin(si);

    try
        spec = buildFitSpec_(ppmSorted, sReSorted, peakInfo, members, windowMin, windowMax, model, baselineModel);
        fitObj = fit(ppmSorted, sReSorted, spec.fitFcn, ...
            'StartPoint', spec.startPoint, ...
            'Lower', spec.lower, ...
            'Upper', spec.upper);

        yFit = feval(fitObj, ppmSorted);
        residuals = sReSorted - yFit;
        ssRes = sum(residuals .^ 2);
        ssTot = sum((sReSorted - mean(sReSorted)) .^ 2);
        if ssTot < eps
            r2 = 1.0;
        else
            r2 = max(0, 1 - ssRes / ssTot);
        end

        [baselineOffset, baselineSlope] = extractBaseline_(fitObj, baselineModel);

        M = numel(members);
        center = zeros(M, 1);
        height = zeros(M, 1);
        fwhmPpm = zeros(M, 1);
        fwhmHz = zeros(M, 1);
        t2star = zeros(M, 1);
        area = zeros(M, 1);
        eta = NaN(M, 1);
        residualCells = repmat({residuals}, M, 1);
        baselineOffsetVec = repmat(baselineOffset, M, 1);
        baselineSlopeVec = repmat(baselineSlope, M, 1);
        r2Vec = repmat(r2, M, 1);

        for j = 1:M
            A = fitObj.(sprintf('A%d', j));
            x0 = fitObj.(sprintf('x0%d', j));
            g = abs(fitObj.(sprintf('g%d', j)));
            if strcmp(model, 'voigt')
                eta(j) = fitObj.(sprintf('eta%d', j));
            end

            center(j) = x0;
            height(j) = A;
            fwhmPpm(j) = g;
            fwhmHz(j) = g * bf;
            t2star(j) = 1 / (pi * fwhmHz(j));
            area(j) = computeArea_(A, g, eta(j), model);
        end

        result = struct( ...
            'success', true, ...
            'members', members, ...
            'center', center, ...
            'height', height, ...
            'fwhm_ppm', fwhmPpm, ...
            'fwhm_hz', fwhmHz, ...
            't2star', t2star, ...
            'r2', r2Vec, ...
            'area', area, ...
            'eta', eta, ...
            'residuals', {residualCells}, ...
            'baselineOffset', baselineOffsetVec, ...
            'baselineSlope', baselineSlopeVec);
    catch ME
        if numel(members) > 1
            nmr.util.log.warn('fitPeaks: group fit failed for %d overlapping peaks: %s', numel(members), ME.message);
        else
            nmr.util.log.warn('fitPeaks: peak %d (%.4f ppm) fit failed: %s', ...
                members(1), peakInfo.ppm(members(1)), ME.message);
        end
        result = makeFallbackResult_(peakInfo, members, bf, model, baselineModel);
    end
end

function spec = buildFitSpec_(ppmSorted, sReSorted, peakInfo, members, windowMin, windowMax, model, baselineModel)
    exprParts = {};
    coeffNames = {};
    startPoint = [];
    lower = [];
    upper = [];

    [b0Start, b1Start, b0Lower, b0Upper, b1Abs] = baselineGuess_(ppmSorted, sReSorted);
    switch baselineModel
        case 'constant'
            exprParts{end+1} = 'b0'; %#ok<AGROW>
            coeffNames{end+1} = 'b0'; %#ok<AGROW>
            startPoint(end+1) = b0Start; %#ok<AGROW>
            lower(end+1) = b0Lower; %#ok<AGROW>
            upper(end+1) = b0Upper; %#ok<AGROW>
        case 'linear'
            exprParts{end+1} = 'b0'; %#ok<AGROW>
            exprParts{end+1} = 'b1*x'; %#ok<AGROW>
            coeffNames = [coeffNames, {'b0', 'b1'}]; %#ok<AGROW>
            startPoint = [startPoint, b0Start, b1Start]; %#ok<AGROW>
            lower = [lower, b0Lower, -b1Abs]; %#ok<AGROW>
            upper = [upper, b0Upper, b1Abs]; %#ok<AGROW>
    end

    localCenters = peakInfo.ppm(members);
    localWidths = max(peakInfo.width(members), 1e-6);
    localHeights = max(peakInfo.height(members), eps);
    M = numel(members);
    spanPpm = max(ppmSorted) - min(ppmSorted);
    if spanPpm <= 0
        spanPpm = 1e-6;
    end

    for j = 1:M
        prevCenter = windowMin;
        nextCenter = windowMax;
        if j > 1
            prevCenter = 0.5 * (localCenters(j - 1) + localCenters(j));
        end
        if j < M
            nextCenter = 0.5 * (localCenters(j) + localCenters(j + 1));
        end
        if prevCenter >= nextCenter
            prevCenter = max(windowMin, localCenters(j) - max(localWidths(j), spanPpm / 10));
            nextCenter = min(windowMax, localCenters(j) + max(localWidths(j), spanPpm / 10));
        end

        Aupper = max(10 * localHeights(j), 2 * max(sReSorted) - min(sReSorted));
        gUpper = max(2 * spanPpm, 5 * localWidths(j));

        if strcmp(model, 'lorentzian')
            exprParts{end+1} = sprintf('A%d*(g%d/2)^2/((x-x0%d)^2+(g%d/2)^2)', j, j, j, j); %#ok<AGROW>
            coeffNames = [coeffNames, {sprintf('A%d', j), sprintf('x0%d', j), sprintf('g%d', j)}]; %#ok<AGROW>
            startPoint = [startPoint, localHeights(j), localCenters(j), max(localWidths(j), spanPpm / 20)]; %#ok<AGROW>
            lower = [lower, 0, prevCenter, 1e-7]; %#ok<AGROW>
            upper = [upper, Aupper, nextCenter, gUpper]; %#ok<AGROW>
        else
            exprParts{end+1} = sprintf(['A%d*(eta%d*(g%d/2)^2/((x-x0%d)^2+(g%d/2)^2)' ...
                '+(1-eta%d)*exp(-4*log(2)*(x-x0%d)^2/g%d^2))'], ...
                j, j, j, j, j, j, j, j); %#ok<AGROW>
            coeffNames = [coeffNames, {sprintf('A%d', j), sprintf('x0%d', j), sprintf('g%d', j), sprintf('eta%d', j)}]; %#ok<AGROW>
            startPoint = [startPoint, localHeights(j), localCenters(j), max(localWidths(j), spanPpm / 20), 0.5]; %#ok<AGROW>
            lower = [lower, 0, prevCenter, 1e-7, 0]; %#ok<AGROW>
            upper = [upper, Aupper, nextCenter, gUpper, 1]; %#ok<AGROW>
        end
    end

    expr = strjoin(exprParts, ' + ');
    spec = struct();
    spec.fitFcn = fittype(expr, 'independent', 'x', 'coefficients', coeffNames);
    spec.startPoint = startPoint;
    spec.lower = lower;
    spec.upper = upper;
end

function [b0Start, b1Start, b0Lower, b0Upper, b1Abs] = baselineGuess_(ppmSorted, sReSorted)
    edgeCount = min(3, numel(ppmSorted));
    leftMed = median(sReSorted(1:edgeCount));
    rightMed = median(sReSorted(end-edgeCount+1:end));
    spanPpm = max(ppmSorted) - min(ppmSorted);
    if spanPpm <= 0
        spanPpm = 1e-6;
    end
    yRange = max(sReSorted) - min(sReSorted);
    if yRange <= 0
        yRange = max(abs(sReSorted)) + 1;
    end

    b1Start = (rightMed - leftMed) / spanPpm;
    b0Start = mean([leftMed - b1Start * ppmSorted(1), rightMed - b1Start * ppmSorted(end)]);
    b0Lower = min(sReSorted) - 2 * yRange;
    b0Upper = max(sReSorted) + 2 * yRange;
    b1Abs = 10 * yRange / spanPpm + eps;
end

function [baselineOffset, baselineSlope] = extractBaseline_(fitObj, baselineModel)
    baselineOffset = 0;
    baselineSlope = 0;
    switch baselineModel
        case 'constant'
            baselineOffset = fitObj.b0;
        case 'linear'
            baselineOffset = fitObj.b0;
            baselineSlope = fitObj.b1;
    end
end

function area = computeArea_(height, fwhmPpm, eta, model)
    if strcmp(model, 'lorentzian') || isnan(eta)
        area = height * pi * fwhmPpm / 2;
    else
        area = height * fwhmPpm / 2 * (eta * pi + (1 - eta) * sqrt(pi / log(2)));
    end
end

function nCoeffs = getBaselineCoeffCount_(baselineModel)
    switch baselineModel
        case 'none'
            nCoeffs = 0;
        case 'constant'
            nCoeffs = 1;
        otherwise
            nCoeffs = 2;
    end
end

function result = makeFallbackResult_(peakInfo, members, bf, model, baselineModel)
    members = members(:);
    M = numel(members);
    center = peakInfo.ppm(members);
    height = peakInfo.height(members);
    fwhmPpm = max(peakInfo.width(members), 1e-6);
    fwhmHz = fwhmPpm * bf;
    t2star = 1 ./ (pi * fwhmHz);
    r2 = NaN(M, 1);
    eta = NaN(M, 1);
    area = zeros(M, 1);
    for j = 1:M
        if strcmp(model, 'voigt')
            eta(j) = 0.5;
        end
        area(j) = computeArea_(height(j), fwhmPpm(j), eta(j), model);
    end

    baselineOffset = zeros(M, 1);
    baselineSlope = zeros(M, 1);
    if strcmp(baselineModel, 'constant') || strcmp(baselineModel, 'linear')
        baselineOffset = zeros(M, 1);
    end
    if strcmp(baselineModel, 'linear')
        baselineSlope = zeros(M, 1);
    end

    result = struct( ...
        'success', false, ...
        'members', members, ...
        'center', center, ...
        'height', height, ...
        'fwhm_ppm', fwhmPpm, ...
        'fwhm_hz', fwhmHz, ...
        't2star', t2star, ...
        'r2', r2, ...
        'area', area, ...
        'eta', eta, ...
        'residuals', {repmat({[]}, M, 1)}, ...
        'baselineOffset', baselineOffset, ...
        'baselineSlope', baselineSlope);
end

function [fit_center, fit_height, fit_fwhm_ppm, fit_fwhm_hz, fit_t2star, fit_r2, fit_area, fit_eta, fit_residuals, fit_group, fit_baseline_offset, fit_baseline_slope] = ...
    assignGroupResult_(result, groupNo, fit_center, fit_height, fit_fwhm_ppm, fit_fwhm_hz, fit_t2star, fit_r2, fit_area, fit_eta, fit_residuals, fit_group, fit_baseline_offset, fit_baseline_slope)

    idx = result.members;
    fit_center(idx) = result.center;
    fit_height(idx) = result.height;
    fit_fwhm_ppm(idx) = result.fwhm_ppm;
    fit_fwhm_hz(idx) = result.fwhm_hz;
    fit_t2star(idx) = result.t2star;
    fit_r2(idx) = result.r2;
    fit_area(idx) = result.area;
    fit_eta(idx) = result.eta;
    fit_residuals(idx) = result.residuals;
    fit_group(idx) = groupNo;
    fit_baseline_offset(idx) = result.baselineOffset;
    fit_baseline_slope(idx) = result.baselineSlope;
end
