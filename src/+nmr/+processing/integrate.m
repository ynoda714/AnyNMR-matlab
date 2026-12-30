function nmrData = integrate(nmrData, regions, varargin)
% nmr.processing.integrate  Numerical integration over specified ppm ranges
%
%   nmrData = nmr.processing.integrate(nmrData, regions)
%   nmrData = nmr.processing.integrate(nmrData, regions, Name, Value)
%
%   regions : Mx2 numeric [ppm_start, ppm_end], or
%             1xM struct array (fields: ppm_start, ppm_end, nH, label)
%
% Name-Value options:
%   'nH'          (1xM numeric)  - number of protons per region (for integral ratio normalisation)
%   'label'       (1xM cellstr)  - label for each region
%   'method'      ('trapz'|'simpson')
%                                - numerical integration method. Default 'trapz'.
%                                  'simpson': composite Simpson 1/3 rule (higher order accuracy).
%                                  Best for FFT spectra with uniformly spaced (linspace) ppm axis.
%   'baselineCorr' (logical)     - linear baseline correction connecting the two endpoints of the region.
%                                  Default false. When true, correction is applied before integration
%                                  and the uncorrected value is stored in .integral_raw.
%   'sensitivity'  (logical)     - sensitivity analysis with +/-0.01 ppm region width variation.
%                                  Default false. When true, a .sensitivity sub-struct is added.
%
% Output: appended to nmrData.quant.regions
%   .ppm_start          - integration start ppm
%   .ppm_end            - integration end ppm
%   .integral           - numerical integral (real part; baseline-corrected when baselineCorr=true)
%   .nH                 - number of protons (defaults to 1 if not specified)
%   .label              - label (defaults to 'region_K' if not specified)
%   .method             - integration method used ('trapz' or 'simpson')
%   .baseline_corrected - boolean flag for baseline correction
%   .integral_raw       - integral before baseline correction (only when baselineCorr=true)
%   .sensitivity        - sensitivity analysis result (only when sensitivity=true):
%                           .delta_ppm    - width variation (0.01 ppm)
%                           .integral_lo  - integral of the narrowed region
%                           .integral_hi  - integral of the widened region
%                           .rel_variation - (I_hi - I_lo) / I_nominal
%
% Example:
%   nmrData = nmr.processing.integrate(nmrData, [3.3 3.5; 7.2 7.6], ...
%                                       'nH', [3, 5], ...
%                                       'label', {'TMS', 'ArH'});
%   % Simpson rule + baseline correction + sensitivity analysis
%   nmrData = nmr.processing.integrate(nmrData, [3.3 3.5], ...
%                                       'method', 'simpson', ...
%                                       'baselineCorr', true, ...
%                                       'sensitivity', true);
%
% See also: nmr.processing.quantify, nmr.processing.pickPeaks

    % --- Precondition check ---
    if ~nmrData.proc.isFT
        error('nmr:processing:integrate:notFT', ...
              'FFT has not been applied. Run doFFT first.');
    end
    if isfield(nmrData.spec, 'ppm_f1') && size(nmrData.spec.data, 2) > 1
        error('nmr:processing:integrate:not1D', ...
            'integrate does not support 2-D spectra.');
    end
    if isempty(nmrData.spec.ppm)
        error('nmr:processing:integrate:noPpm', ...
              'spec.ppm is empty. Run doFFT first.');
    end

    % --- Normalise regions to struct array ---
    if isnumeric(regions)
        % Mx2 matrix -> struct array
        validateattributes(regions, {'numeric'}, {'2d', 'ncols', 2, 'real', 'finite'}, ...
                           'integrate', 'regions');
        nReg = size(regions, 1);
        regStructs = struct('ppm_start', num2cell(regions(:,1)), ...
                            'ppm_end',   num2cell(regions(:,2)), ...
                            'integral',  {[]}, ...
                            'nH',        {1}, ...
                            'label',     {''});
    elseif isstruct(regions)
        nReg = numel(regions);
        regStructs = regions;
        % confirm required fields
        if ~isfield(regStructs, 'ppm_start') || ~isfield(regStructs, 'ppm_end')
            error('nmr:processing:integrate:missingField', ...
                  'regions struct must have ppm_start and ppm_end fields.');
        end
        % fill optional fields with defaults
        if ~isfield(regStructs, 'nH')
            [regStructs.nH] = deal(1);
        end
        if ~isfield(regStructs, 'label')
            [regStructs.label] = deal('');
        end
        if ~isfield(regStructs, 'integral')
            [regStructs.integral] = deal([]);
        end
    else
        error('nmr:processing:integrate:invalidRegions', ...
              'regions must be an Mx2 numeric matrix or a struct array.');
    end

    % --- Options parsing ---
    p = inputParser();
    p.addParameter('nH',          ones(1, nReg),         @(x) isnumeric(x) && numel(x) == nReg);
    p.addParameter('label',       repmat({''}, 1, nReg), @(x) iscellstr(x) && numel(x) == nReg); %#ok<ISCLSTR>
    p.addParameter('method',      'trapz',               @(x) (ischar(x) || isstring(x)) && ismember(lower(char(x)), {'trapz','simpson'}));
    p.addParameter('baselineCorr', false,                @(x) (islogical(x) || isnumeric(x)) && isscalar(x));
    p.addParameter('sensitivity',  false,                @(x) (islogical(x) || isnumeric(x)) && isscalar(x));
    p.parse(varargin{:});
    nHVec         = p.Results.nH;
    labelVec      = p.Results.label;
    integMethod   = lower(p.Results.method);
    doBaselineCorr = logical(p.Results.baselineCorr);
    doSensitivity  = logical(p.Results.sensitivity);

    % Write option values into struct (don't override defaults when struct was provided)
    for k = 1:nReg
        if nHVec(k) ~= 1 || ~isstruct(regions)
            regStructs(k).nH = nHVec(k);
        end
        if ~isempty(labelVec{k})
            regStructs(k).label = labelVec{k};
        end
        if isempty(regStructs(k).label)
            regStructs(k).label = sprintf('region_%d', k);
        end
    end

    % --- ppm axis (descending: high ppm -> low ppm by convention) ---
    ppm  = nmrData.spec.ppm(:);    % column vector
    spec = real(nmrData.spec.data(:));

    % --- Integrate each region ---
    deltaPpm = 0.01;   % ppm width variation for sensitivity analysis
    for k = 1:nReg
        p1 = max(regStructs(k).ppm_start, regStructs(k).ppm_end);
        p2 = min(regStructs(k).ppm_start, regStructs(k).ppm_end);

        % ppm axis is descending so condition is reversed
        mask = (ppm <= p1) & (ppm >= p2);
        if nnz(mask) < 2
            % A region needs two points to have a width
            nmr.util.log.warn('integrate: fewer than 2 data points in region [%.3f, %.3f] ppm.', p1, p2);
            regStructs(k).integral          = 0;
            regStructs(k).method            = integMethod;
            regStructs(k).baseline_corrected = false;
            continue;
        end

        ppmSeg  = ppm(mask);
        specSeg = spec(mask);

        % --- In-region baseline correction ---
        % Subtract a straight line connecting the high-ppm end (ppmSeg(1)) and
        % the low-ppm end (ppmSeg(end)) of the region.
        if doBaselineCorr
            integRaw = iIntegrateSegment(ppmSeg, specSeg, integMethod);
            % ppmSeg is assumed descending (NMR convention).
            % endpoints: (ppmSeg(1), specSeg(1)) and (ppmSeg(end), specSeg(end))
            baseline = specSeg(1) + (specSeg(end) - specSeg(1)) .* ...
                       (ppmSeg - ppmSeg(1)) ./ (ppmSeg(end) - ppmSeg(1));
            specSeg  = specSeg - baseline;
            regStructs(k).integral_raw = integRaw;
        end

        regStructs(k).integral          = iIntegrateSegment(ppmSeg, specSeg, integMethod);
        regStructs(k).method            = integMethod;
        regStructs(k).baseline_corrected = doBaselineCorr;

        % --- Sensitivity analysis (+/-deltaPpm) ---
        if doSensitivity
            nomInt = regStructs(k).integral;

            % Narrowed region: shift each endpoint inward by deltaPpm
            p1lo = p1 - deltaPpm;   p2lo = p2 + deltaPpm;
            maskLo = (ppm <= p1lo) & (ppm >= p2lo);
            if any(maskLo) && (p1lo > p2lo)
                sLo = spec(maskLo);
                if doBaselineCorr
                    xLo = ppm(maskLo);
                    bl  = sLo(1) + (sLo(end)-sLo(1)).*(xLo-xLo(1))./(xLo(end)-xLo(1));
                    sLo = sLo - bl;
                end
                integLo = iIntegrateSegment(ppm(maskLo), sLo, integMethod);
            else
                integLo = 0;
            end

            % Widened region: shift each endpoint outward by deltaPpm
            p1hi = p1 + deltaPpm;   p2hi = p2 - deltaPpm;
            maskHi = (ppm <= p1hi) & (ppm >= p2hi);
            if any(maskHi)
                sHi = spec(maskHi);
                if doBaselineCorr
                    xHi = ppm(maskHi);
                    bl  = sHi(1) + (sHi(end)-sHi(1)).*(xHi-xHi(1))./(xHi(end)-xHi(1));
                    sHi = sHi - bl;
                end
                integHi = iIntegrateSegment(ppm(maskHi), sHi, integMethod);
            else
                integHi = 0;
            end

            if nomInt ~= 0
                relVar = (integHi - integLo) / nomInt;
            else
                relVar = 0;
            end
            regStructs(k).sensitivity = struct( ...
                'delta_ppm',    deltaPpm, ...
                'integral_lo',  integLo, ...
                'integral_hi',  integHi, ...
                'rel_variation', relVar);
        end
    end

    % --- Store in nmrData.quant.regions ---
    if ~isfield(nmrData, 'quant') || isempty(nmrData.quant)
        nmrData.quant = struct();
        nmrData.quant.regions   = regStructs;
        nmrData.quant.reference = struct();
        nmrData.quant.results   = struct([]);
        nmrData.quant.method    = 'internal_standard';
        nmrData.quant.validation = struct('status', 'unchecked', 'messages', {{}});
    else
        % append to existing regions
        if isfield(nmrData.quant, 'regions') && ~isempty(nmrData.quant.regions)
            nmrData.quant.regions = [nmrData.quant.regions(:); regStructs(:)];
        else
            nmrData.quant.regions = regStructs;
        end
    end

    % --- Processing history ---
    h = struct();
    h.operation = 'integrate';
    h.params    = struct('nRegions', nReg, ...
                         'ppm_ranges', regions, ...
                         'method',    integMethod, ...
                         'baselineCorr', doBaselineCorr);
    h.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS'); %#ok<TNOW1,DATST>
    if isfield(nmrData.proc, 'history') && ~isempty(nmrData.proc.history)
        nmrData.proc.history(end+1) = h;
    else
        nmrData.proc.history = h;
    end

    nmr.util.log.info('integrate: %d regions integrated (%s).', nReg, integMethod);
end

% ===== Local functions =====

function I = iIntegrateSegment(ppmSeg, specSeg, method)
% Numerically integrate ppmSeg (descending) and specSeg; returns positive integral.
    if numel(ppmSeg) < 2
        % trapz would read a scalar second argument as a dimension
        I = 0;
        return;
    end
    switch method
        case 'simpson'
            I = abs(iSimpson(ppmSeg, specSeg));
        otherwise  % 'trapz'
            I = abs(trapz(ppmSeg, specSeg));
    end
end

function I = iSimpson(x, y)
% Composite Simpson 1/3 rule. x may be either ascending or descending.
% Assumes a uniformly spaced (linspace-derived) ppm axis for NMR spectra.
%
% If the number of intervals n is odd, the last interval is handled by the trapezoidal rule.
    % Unify to ascending order (to match the sign convention of trapz)
    if x(1) > x(end)
        x = x(end:-1:1);
        y = y(end:-1:1);
    end

    n = numel(x) - 1;   % number of intervals
    if n < 2
        I = trapz(x, y);
        return;
    end

    if mod(n, 2) == 1
        % odd number of intervals -> handle last interval with trapezoidal rule, rest with Simpson
        I = iSimpson(x(1:end-1), y(1:end-1)) + trapz(x(end-1:end), y(end-1:end));
        return;
    end

    % Composite Simpson 1/3 rule (uniform spacing)
    %   h/3 * [f0 + 4*f1 + 2*f2 + 4*f3 + ... + 4*f_{n-1} + f_n]
    %   weights w: 1, 4, 2, 4, 2, ..., 4, 1
    h = (x(end) - x(1)) / n;
    w          = ones(1, n + 1);
    w(2:2:n)   = 4;     % even indices (interior)
    w(3:2:n-1) = 2;     % odd indices (interior)
    I = h / 3 * (w * y(:));
end
