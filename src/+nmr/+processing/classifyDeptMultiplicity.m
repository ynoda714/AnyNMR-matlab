function result = classifyDeptMultiplicity(dept45, dept90, dept135, varargin)
% nmr.processing.classifyDeptMultiplicity - Classify CH/CH2/CH3/quaternary carbons from 3-point DEPT
%
% Usage:
%   result = nmr.processing.classifyDeptMultiplicity(dept45, dept90, dept135);
%   result = nmr.processing.classifyDeptMultiplicity(dept45, dept90, dept135, ...
%               'MinHeight', 0.02, 'PpmTol', 0.1);
%
% Inputs:
%   dept45  - nmrData struct: DEPT-45 spectrum (nmrData.proc.isFT must be true)
%   dept90  - nmrData struct: DEPT-90 spectrum
%   dept135 - nmrData struct: DEPT-135 spectrum
%
% Options (Name-Value):
%   'MinHeight' (double in (0,1), default 0.02)
%               Fraction of the spectral maximum; peaks below this threshold are ignored.
%               Normalised to the dept45 maximum.
%   'PpmTol'    (double > 0, default 0.1)
%               ppm tolerance for matching peaks across DEPT experiments (ppm).
%               Used to associate dept45 peaks with dept90/dept135 peak positions.
%
% Output:
%   result - struct array (one entry per carbon signal)
%     .ppm          (double) - peak position (ppm), referenced to dept45
%     .multiplicity (char)   - 'CH' | 'CH2' | 'CH3' | 'quat' | 'unknown'
%     .intensity_45 (double) - DEPT-45 normalised intensity (0-1)
%     .intensity_90 (double) - DEPT-90 normalised intensity (signed, -1 to 1)
%     .intensity_135(double) - DEPT-135 normalised intensity (signed, -1 to 1)
%
% Algorithm (DEPT multiplicity rules):
%   DEPT45  = A_CH + A_CH2 + A_CH3          (sin(45) ≈ 0.707 proportional)
%   DEPT90  = A_CH                           (sin(90°) = 1, CH only)
%   DEPT135 = A_CH - A_CH2 + A_CH3          (sin(135°): CH/CH3 positive, CH2 negative)
%
%   Classification rules (after normalising to dept45 maximum):
%     CH   : d90 >=  MinHeight
%     CH2  : d90 <   MinHeight  AND  d135 <= -MinHeight
%     CH3  : d90 <   MinHeight  AND  d135 >=  MinHeight
%     Quaternary carbons are not classified: they give no DEPT signal.
%
% Notes:
%   - All inputs must have proc.isFT == true and raw.dim == 1 (1D)
%   - The three nmrData structs must be from the same compound and field strength
%   - Quaternary carbons (quat) are absent in DEPT; a standard 13C spectrum is needed to detect them
%   - This function performs standalone DEPT classification (Option A).
%     Attaching multiplicity to HSQC correlations is handled by the future editHsqcWithDept (ADR-023 rev.2 plan B)
%
% See also: nmr.processing.detectCorrelations (ADR-023)

    %% ---- 事前条件チェック ----
    validateDeptInput_(dept45,  'dept45');
    validateDeptInput_(dept90,  'dept90');
    validateDeptInput_(dept135, 'dept135');

    %% ---- オプション解析 ----
    p = inputParser;
    addParameter(p, 'MinHeight', 0.02, ...
        @(x) isnumeric(x) && isscalar(x) && x > 0 && x < 1);
    addParameter(p, 'PpmTol', 0.1, ...
        @(x) isnumeric(x) && isscalar(x) && x > 0);
    parse(p, varargin{:});

    minHeight = p.Results.MinHeight;
    ppmTol    = p.Results.PpmTol;

    %% ---- スペクトル取得 (実部) ----
    spec45  = real(dept45.spec.data(:));
    spec90  = real(dept90.spec.data(:));
    spec135 = real(dept135.spec.data(:));
    ppm45   = dept45.spec.ppm(:);

    % ppm 軸の再サンプリング (dept90/135 が dept45 と異なる場合に補間)
    spec90  = interpSpectrum_(spec90,  dept90.spec.ppm(:),  ppm45);
    spec135 = interpSpectrum_(spec135, dept135.spec.ppm(:), ppm45);

    %% ---- 正規化 (dept45 の絶対最大値で統一) ----
    maxVal45 = max(abs(spec45));
    if maxVal45 <= 0
        error('nmr:processing:classifyDeptMultiplicity:zeroDept45', ...
            'DEPT-45 spectrum has no signal (max=0). Cannot classify.');
    end

    norm45  = spec45  / maxVal45;   % 0-1 範囲 (DEPT45 は常に正)
    norm90  = spec90  / maxVal45;   % signed
    norm135 = spec135 / maxVal45;   % signed

    %% ---- DEPT-45 ピーク位置を起点とする ----
    % DEPT-45 で見えているピーク = CH + CH2 + CH3 の合計。
    % 局所最大値を検出し、各ピーク位置で 90/135 の値を比較する。
    peakIdx = localMax1D_(norm45, 3);
    peakIdx = peakIdx(norm45(peakIdx) >= minHeight);

    nPeaks = numel(peakIdx);

    if nPeaks == 0
        nmr.util.log.warn('classifyDeptMultiplicity: DEPT-45 に閾値以上のピークなし (MinHeight=%.3f)', minHeight);
        result = buildEmptyResult_();
        return;
    end

    %% ---- 各ピーク位置でのマルチプレット判定 ----
    result(nPeaks) = struct('ppm', 0, 'multiplicity', '', ...
        'intensity_45', 0, 'intensity_90', 0, 'intensity_135', 0);

    for k = 1:nPeaks
        idx = peakIdx(k);

        % 近傍ウィンドウで平均値を取る (ppmTol 相当のインデックス幅)
        dppm = abs(ppm45(2) - ppm45(1));                      % ppm/point
        winH = max(1, round(ppmTol / dppm / 2));
        i1   = max(1, idx - winH);
        i2   = min(numel(ppm45), idx + winH);

        d45  = max(norm45(i1:i2));                            % DEPT45: 常に正 → max
        d90  = norm90(idx);                                   % DEPT90: signed
        d135 = norm135(idx);                                  % DEPT135: signed

        % 分類規則 (ADR-023 rev.2)
        if d90 >= minHeight
            mult = 'CH';
        elseif d135 <= -minHeight
            mult = 'CH2';
        elseif d135 >= minHeight
            mult = 'CH3';
        else
            mult = 'unknown';
        end

        result(k).ppm           = ppm45(idx);
        result(k).multiplicity  = mult;
        result(k).intensity_45  = d45;
        result(k).intensity_90  = d90;
        result(k).intensity_135 = d135;
    end

    nmr.util.log.info('classifyDeptMultiplicity: %d ピーク分類完了 (CH=%d, CH2=%d, CH3=%d, unknown=%d)', ...
        nPeaks, ...
        sum(strcmp({result.multiplicity}, 'CH')), ...
        sum(strcmp({result.multiplicity}, 'CH2')), ...
        sum(strcmp({result.multiplicity}, 'CH3')), ...
        sum(strcmp({result.multiplicity}, 'unknown')));

end

% ========================================================================
%  Local functions
% ========================================================================

function validateDeptInput_(nmrData, varname)
    if ~isstruct(nmrData)
        error('nmr:processing:classifyDeptMultiplicity:invalidInput', ...
            '%s must be an nmrData struct.', varname);
    end
    if ~isfield(nmrData, 'proc') || ~isfield(nmrData.proc, 'isFT') || ~nmrData.proc.isFT
        error('nmr:processing:classifyDeptMultiplicity:notFT', ...
            '%s requires proc.isFT=true. Call doFFT first.', varname);
    end
    if ~isfield(nmrData, 'raw') || ~isfield(nmrData.raw, 'dim') || nmrData.raw.dim ~= 1
        error('nmr:processing:classifyDeptMultiplicity:not1D', ...
            '%s must be 1D (raw.dim=1).', varname);
    end
    if ~isfield(nmrData, 'spec') || ~isfield(nmrData.spec, 'data') || isempty(nmrData.spec.data)
        error('nmr:processing:classifyDeptMultiplicity:noSpecData', ...
            '%s: spec.data is missing or empty.', varname);
    end
    if ~isfield(nmrData.spec, 'ppm') || isempty(nmrData.spec.ppm)
        error('nmr:processing:classifyDeptMultiplicity:noPpm', ...
            '%s: spec.ppm is missing or empty.', varname);
    end
end

function specOut = interpSpectrum_(specIn, ppmIn, ppmOut)
% ppmIn から ppmOut に線形補間。軸が同じなら恒等変換。
    if numel(specIn) == numel(ppmOut) && max(abs(ppmIn - ppmOut)) < 1e-9
        specOut = specIn;
        return;
    end
    specOut = interp1(ppmIn, specIn, ppmOut, 'linear', 0);
end

function idx = localMax1D_(x, halfWin)
% 1D 局所最大値インデックスを返す (Signal Processing Toolbox 不要)
    n   = numel(x);
    idx = false(n, 1);
    for i = 1:n
        i1 = max(1, i - halfWin);
        i2 = min(n, i + halfWin);
        if x(i) == max(x(i1:i2)) && x(i) > 0
            idx(i) = true;
        end
    end
    idx = find(idx);
end

function result = buildEmptyResult_()
    result = struct('ppm', {}, 'multiplicity', {}, ...
        'intensity_45', {}, 'intensity_90', {}, 'intensity_135', {});
end
