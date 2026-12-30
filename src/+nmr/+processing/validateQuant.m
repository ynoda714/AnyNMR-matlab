function nmrData = validateQuant(nmrData, varargin)
% nmr.processing.validateQuant  Validate qNMR acquisition conditions
%
%   nmrData = nmr.processing.validateQuant(nmrData)
%   nmrData = nmr.processing.validateQuant(nmrData, Name, Value)
%
% Name-Value options:
%   'd1'        (double, unit: s)     - Recycle delay. Auto-fetched from params if available.
%   't1max'     (double, unit: s)     - Estimated longest T1 (NaN if unknown).
%   'snr'       (double)              - Signal-to-noise ratio. Auto-fetched from nmrData.proc.snr.
%   'Integrals' ([nxM double])        - n repetitions x M regions integral matrix for RSD check.
%   'temp'      (double, unit: K)     - Measurement temperature. Auto-fetched from params.
%
% Validation criteria (this tool's guideline values):
%   Status    | Condition                        | Meaning
%   safe      | d1 >= 7*T1  and  S/N >= 200     | Green: suitable for quantification
%   warning   | 5*T1 <= d1 < 7*T1               | Yellow: acceptable but caution advised
%   critical  | d1 < 5*T1                        | Red: risk of quantification error
%   unchecked | d1 or T1 unknown                 | --: cannot check
%
% RSD check (ADR-015):
%   safe      | max RSD < 1%                     | Good reproducibility [OK]
%   warning   | 1% <= max RSD < 5%               | Reproducibility warning
%   critical  | max RSD >= 5%                    | Insufficient reproducibility
%   unchecked | Integrals not provided or n < 2  | No repeat measurements
%
% Temperature check (ADR-015):
%   safe      | 200 <= temp <= 360 K             | Practical measurement range [OK]
%   warning   | Out of range                     | Possible temperature anomaly
%   unchecked | Not available                    | Does not affect status
%
% Output: updates nmrData.quant.validation
%   .status          (char)        - 'safe' | 'warning' | 'critical' | 'unchecked'
%   .messages        (cellstr)     - Result messages for each check
%   .d1              (double)      - d1 value used (s)
%   .t1max           (double)      - T1 value used (s)
%   .snr             (double)      - S/N value used
%   .flip_angle      (double)      - Flip angle used (deg). NaN if unavailable.
%   .pw              (double)      - Pulse width used (us). NaN if unavailable.
%   .integrals_rsd   ([1xM double])- RSD per region (%). [] if not computed.
%   .temp            (double)      - Temperature used (K). NaN if unavailable.
%
% Examples:
%   nmrData = nmr.processing.validateQuant(nmrData, 'd1', 5.0, 't1max', 0.8);
%   nmrData = nmr.processing.validateQuant(nmrData, 'Integrals', intMat, 'temp', 298.0);
%
% See also: nmr.processing.quantify

    % --- Precondition check ---
    if ~isfield(nmrData, 'quant')
        nmrData.quant = struct();
    end

    % --- Option parsing ---
    p = inputParser();
    p.addParameter('d1',        NaN, @(x) isnumeric(x) && isscalar(x));
    p.addParameter('t1max',     NaN, @(x) isnumeric(x) && isscalar(x));
    p.addParameter('snr',       NaN, @(x) isnumeric(x) && isscalar(x));
    p.addParameter('Integrals', [],  @(x) isempty(x) || (isnumeric(x) && ismatrix(x)));
    p.addParameter('temp',      NaN, @(x) isnumeric(x) && isscalar(x));
    p.parse(varargin{:});

    d1         = p.Results.d1;
    t1         = p.Results.t1max;
    snr        = p.Results.snr;
    integrals  = p.Results.Integrals;
    tempVal    = p.Results.temp;

    % --- Auto-fetch d1 from params (Bruker: D(2)=D[1], Varian: d1, JEOL: relaxDelay) ---
    % Bruker acqus D array is 0-indexed: D[0]=d0(~3us), D[1]=d1(recycle delay)
    % MATLAB 1-indexed: D(1)=D[0], D(2)=D[1]=d1
    if isnan(d1) && isfield(nmrData, 'params')
        par = nmrData.params;
        if isfield(par, 'd1')
            d1 = par.d1;
        elseif isfield(par, 'orig_header')
            hdr = par.orig_header;
            if isfield(hdr, 'D') && numel(hdr.D) >= 2
                d1 = hdr.D(2);  % Bruker D[1]=d1 (MATLAB 1-indexed)
            elseif isfield(hdr, 'd1')
                d1 = hdr.d1;
            end
        end
    end

    % Also try nmrData.info.orig_header (for cases where loadBruker expanded it directly)
    if isnan(d1) && isfield(nmrData, 'info') && isfield(nmrData.info, 'orig_header')
        hdr = nmrData.info.orig_header;
        if isfield(hdr, 'D') && numel(hdr.D) >= 2
            d1 = hdr.D(2);  % Bruker D[1]=d1 (MATLAB 1-indexed)
        elseif isfield(hdr, 'd1')
            d1 = hdr.d1;
        elseif isfield(hdr, 'relaxDelay')
            d1 = hdr.relaxDelay;
        end
    end

    % --- Auto-fetch S/N from proc.snr ---
    if isnan(snr) && isfield(nmrData, 'proc') && isfield(nmrData.proc, 'snr')
        snr = nmrData.proc.snr;
    end

    % --- Auto-fetch temperature from params.temp (ADR-015) ---
    if isnan(tempVal) && isfield(nmrData, 'params') && isfield(nmrData.params, 'temp')
        tempVal = nmrData.params.temp;
    end

    % --- Validation ---
    messages = {};
    statusList = {};  % status of each check

    % --- d1 / T1 check ---
    if isnan(d1)
        messages{end+1} = 'd1 unknown: cannot verify recycle delay.';
        statusList{end+1} = 'unchecked';
    elseif isnan(t1)
        messages{end+1} = sprintf('d1 = %.2f s (T1 unknown; cannot compare d1/T1 ratio)', d1);
        statusList{end+1} = 'unchecked';
    else
        ratio = d1 / t1;
        if ratio >= 7
            messages{end+1} = sprintf('d1 = %.2f s >= 7xT1 (T1 = %.2f s): quantification condition [OK]', d1, t1);
            statusList{end+1} = 'safe';
        elseif ratio >= 5
            messages{end+1} = sprintf('d1 = %.2f s in [5xT1, 7xT1) (T1 = %.2f s): acceptable range [WARNING]', d1, t1);
            statusList{end+1} = 'warning';
        else
            messages{end+1} = sprintf('d1 = %.2f s < 5xT1 (T1 = %.2f s): quantification error risk [CRITICAL]', d1, t1);
            statusList{end+1} = 'critical';
        end
    end

    % --- S/N check (guideline: S/N >= 200) ---
    if isnan(snr)
        messages{end+1} = 'S/N unknown: recommend running estimateSNR first.';
        statusList{end+1} = 'unchecked';
    elseif snr >= 200
        messages{end+1} = sprintf('S/N = %.1f >= 200: quantification condition [OK]', snr);
        statusList{end+1} = 'safe';
    elseif snr >= 50
        messages{end+1} = sprintf('S/N = %.1f below 200: insufficient S/N [WARNING]', snr);
        statusList{end+1} = 'warning';
    else
        messages{end+1} = sprintf('S/N = %.1f below 50: unsuitable for quantification [CRITICAL]', snr);
        statusList{end+1} = 'critical';
    end

    % --- Integral region check (if integrate was already executed) ---
    if isfield(nmrData.quant, 'regions') && ~isempty(nmrData.quant.regions)
        nReg = numel(nmrData.quant.regions);
        nZero = sum([nmrData.quant.regions.integral] <= 0);
        if nZero > 0
            messages{end+1} = sprintf('%d / %d integral region(s) have non-positive integral [WARNING]', nZero, nReg);
            statusList{end+1} = 'warning';
        else
            messages{end+1} = sprintf('All %d integral region(s) have positive integrals [OK]', nReg);
            statusList{end+1} = 'safe';
        end
    end

    % --- D-3 Phase 1: Pulse angle check (ADR-014) ---
    % params.flip_angle: Varian only (pw/pw90*90)
    % params.pw: Bruker/Varian (us). Bruker has no flip_angle, so heuristic check.
    flipAngle = NaN;
    pw = NaN;
    if isfield(nmrData, 'params')
        if isfield(nmrData.params, 'flip_angle')
            flipAngle = nmrData.params.flip_angle;
        end
        if isfield(nmrData.params, 'pw')
            pw = nmrData.params.pw;
        end
    end

    if ~isnan(flipAngle)
        % Varian: exact flip angle check (85-95 deg)
        if flipAngle >= 85 && flipAngle <= 95
            messages{end+1} = sprintf('Flip angle = %.1f deg: 90 deg pulse condition [OK]', flipAngle);
            statusList{end+1} = 'safe';
        else
            messages{end+1} = sprintf('Flip angle = %.1f deg is outside 85-95 deg range: check pulse angle [WARNING]', flipAngle);
            statusList{end+1} = 'warning';
        end
    elseif ~isnan(pw)
        % Bruker: no pw90 calibration, so heuristic check (5-30 us @ 400-600 MHz typical)
        if pw >= 5 && pw <= 30
            messages{end+1} = sprintf('Excitation pulse width pw = %.1f us: within reasonable range [OK]', pw);
            statusList{end+1} = 'safe';
        else
            messages{end+1} = sprintf('Excitation pulse width pw = %.1f us outside 5-30 us range: check pulse width [WARNING]', pw);
            statusList{end+1} = 'warning';
        end
    else
        % JEOL or params unavailable: does not affect status (informational only)
        messages{end+1} = 'Pulse angle/width unknown: not available from parser (unchecked)';
        % do not add to statusList -- unavailable does not affect status
    end

    % --- D-3 Phase 2: Repeat integral RSD check (ADR-015) ---
    integrals_rsd = [];  % empty if not computed
    if isempty(integrals)
        messages{end+1} = 'No repeat integrals: RSD check not possible (unchecked)';
        % do not add to statusList -- no measurements does not affect status
    elseif size(integrals, 1) < 2
        messages{end+1} = 'Repeat integrals n < 2: RSD check not possible (unchecked)';
        % do not add to statusList
    else
        % Compute RSD per column
        means = mean(integrals, 1);
        stds  = std(integrals, 0, 1);
        % Guard against divide-by-zero: regions with mean <= 0 get RSD = Inf
        rsd_pct = zeros(1, size(integrals, 2));
        for j = 1:size(integrals, 2)
            if means(j) > 0
                rsd_pct(j) = stds(j) / means(j) * 100;
            else
                rsd_pct(j) = Inf;
            end
        end
        integrals_rsd = rsd_pct;
        maxRsd = max(rsd_pct);
        if maxRsd < 1
            messages{end+1} = sprintf('Repeat integral RSD = %.2f%% (max): good reproducibility [OK]', maxRsd);
            statusList{end+1} = 'safe';
        elseif maxRsd < 5
            messages{end+1} = sprintf('Repeat integral RSD = %.2f%% (max): reproducibility warning [WARNING]', maxRsd);
            statusList{end+1} = 'warning';
        else
            messages{end+1} = sprintf('Repeat integral RSD = %.2f%% (max): insufficient reproducibility [CRITICAL]', maxRsd);
            statusList{end+1} = 'critical';
        end
    end

    % --- D-3 Phase 2: Temperature check (ADR-015) ---
    if isnan(tempVal)
        messages{end+1} = 'Measurement temperature unknown: temperature check not possible (unchecked)';
        % do not add to statusList
    elseif tempVal >= 200 && tempVal <= 360
        messages{end+1} = sprintf('Measurement temperature = %.1f K: within reasonable range [OK]', tempVal);
        statusList{end+1} = 'safe';
    else
        messages{end+1} = sprintf('Measurement temperature = %.1f K outside 200-360 K range: possible temperature anomaly [WARNING]', tempVal);
        statusList{end+1} = 'warning';
    end

    % --- D-3 Phase 1: NOE/decoupling warning (ADR-014) ---
    % Warn when a 13C experiment uses non-uniform NOE sequences (DEPT, JMOD, etc.)
    nucleus = '';
    experiment = '';
    if isfield(nmrData, 'params') && isfield(nmrData.params, 'nucleus')
        nucleus = nmrData.params.nucleus;
    end
    if isfield(nmrData, 'info') && isfield(nmrData.info, 'experiment')
        experiment = lower(nmrData.info.experiment);
    end
    is13C = strcmpi(nucleus, '13C');
    % Non-uniform NOE sequences: dept, jmod, bilevel, apt, inept (non-uniform inversion)
    noeNonUniformKeywords = {'dept', 'jmod', 'bilevel', 'apt', 'inept'};
    isNoeNonUniform = false;
    for ki = 1:numel(noeNonUniformKeywords)
        if contains(experiment, noeNonUniformKeywords{ki})
            isNoeNonUniform = true;
            break;
        end
    end
    if is13C && isNoeNonUniform
        messages{end+1} = sprintf('13C qNMR: experiment sequence "%s" has non-uniform NOE enhancement. Use an NOE-suppressed sequence (e.g. zgig) for quantification [WARNING]', nmrData.info.experiment);
        statusList{end+1} = 'warning';
    end

    % --- Overall status (worst-case priority) ---
    overallStatus = aggregateStatus(statusList);

    % --- Store in nmrData.quant.validation ---
    nmrData.quant.validation.status         = overallStatus;
    nmrData.quant.validation.messages       = messages;
    nmrData.quant.validation.d1             = d1;
    nmrData.quant.validation.t1max          = t1;
    nmrData.quant.validation.snr            = snr;
    nmrData.quant.validation.flip_angle     = flipAngle;
    nmrData.quant.validation.pw             = pw;
    nmrData.quant.validation.integrals_rsd  = integrals_rsd;
    nmrData.quant.validation.temp           = tempVal;

    % --- Log output ---
    switch overallStatus
        case 'safe'
            nmr.util.log.info('validateQuant: overall status = SAFE');
        case 'warning'
            nmr.util.log.warn('validateQuant: overall status = WARNING');
        case 'critical'
            nmr.util.log.warn('validateQuant: overall status = CRITICAL');
        otherwise
            nmr.util.log.info('validateQuant: overall status = UNCHECKED');
    end
    for i = 1:numel(messages)
        nmr.util.log.info('  [%d] %s', i, messages{i});
    end

    % --- Processing history ---
    h = struct();
    h.operation = 'validateQuant';
    h.params    = struct('status', overallStatus, 'd1', d1, 't1max', t1, 'snr', snr, 'temp', tempVal);
    h.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS'); %#ok<DATST,TNOW1>
    if isfield(nmrData.proc, 'history') && ~isempty(nmrData.proc.history)
        nmrData.proc.history(end+1) = h;
    else
        nmrData.proc.history = h;
    end
end

% =========================================================
function status = aggregateStatus(statusList)
% Determine overall status with priority: critical > warning > unchecked > safe
    priority = struct('critical', 4, 'warning', 3, 'unchecked', 2, 'safe', 1);
    maxPri = 0;
    status = 'safe';
    for k = 1:numel(statusList)
        s = statusList{k};
        if isfield(priority, s) && priority.(s) > maxPri
            maxPri = priority.(s);
            status = s;
        end
    end
    if maxPri == 0
        status = 'unchecked';
    end
end
