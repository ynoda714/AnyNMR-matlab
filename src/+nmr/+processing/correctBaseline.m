function nmrData = correctBaseline(nmrData, varargin)
% nmr.processing.correctBaseline - Polynomial / ALS / SNIP baseline correction
%
% Usage:
%   nmrData = nmr.processing.correctBaseline(nmrData);
%   nmrData = nmr.processing.correctBaseline(nmrData, 'degree', 2);
%   nmrData = nmr.processing.correctBaseline(nmrData, 'regions', [-2 -1; 12 15]);
%   nmrData = nmr.processing.correctBaseline(nmrData, 'method', 'als');
%   nmrData = nmr.processing.correctBaseline(nmrData, 'method', 'als', 'lambda', 1e5, 'niter', 15);
%   nmrData = nmr.processing.correctBaseline(nmrData, 'method', 'snip', 'niter', 50);
%
% Method 'poly' Options (default, backward-compatible):
%   'degree'     (integer >= 0, default 2) - polynomial degree
%   'regions'    (Mx2 numeric)             - ppm ranges [[lo1 hi1]; [lo2 hi2]; ...]
%                defining windows to use as baseline reference.
%                Default: auto-detect via signal threshold.
%   'threshold'  (numeric in (0,1), default 0.05)
%                Fraction of max |real(spec)| below which a point is
%                considered baseline (used only when 'regions' is not given).
%
% Method 'als' Options (Eilers & Boelens 2005, Anal. Chem.):
%   'lambda'     (scalar > 0, default 1e6)      - smoothness (larger = smoother)
%   'p_asym'     (scalar in (0,1), default 0.01) - asymmetry (smaller = lower envelope)
%   'niter'      (integer >= 1, default 10)      - weight update iterations
%
% Method 'snip' Options (Ryan et al. 1988, Nucl. Instr. Meth.):
%   'niter'      (integer >= 1, default 50) - iterations = max window half-width (pts)
%
% Notes:
%   - Requires proc.isFT = true
%   - Subtracts the estimated baseline from the REAL part of spec.data
%     (imaginary part is unchanged)
%   - 'regions' is used as quality-evaluation mask for all methods;
%     for 'poly' it also selects the fitting points
%   - 'poly': skipped with a warning when too few baseline points are found

    if ~nmrData.proc.isFT
        error('nmr:processing:correctBaseline:notFT', ...
            'correctBaseline requires proc.isFT = true. Call doFFT first.');
    end

    p = inputParser;
    addParameter(p, 'method',    'poly', @(x) ischar(x) || isstring(x));
    addParameter(p, 'degree',    2,   @(x) isnumeric(x) && x >= 0 && x == round(x));
    addParameter(p, 'regions',   [],  @(x) isempty(x) || ...
                                           (isnumeric(x) && ismatrix(x) && size(x,2) == 2));
    addParameter(p, 'threshold', 0.05, @(x) isnumeric(x) && x > 0 && x < 1);
    addParameter(p, 'lambda',    1e6,  @(x) isnumeric(x) && isscalar(x) && x > 0);
    addParameter(p, 'p_asym',    0.01, @(x) isnumeric(x) && isscalar(x) && x > 0 && x < 1);
    addParameter(p, 'niter',     0,    @(x) isnumeric(x) && isscalar(x) && x >= 0 && x == round(x));
    parse(p, varargin{:});
    method    = lower(char(p.Results.method));
    degree    = p.Results.degree;
    regions   = p.Results.regions;
    threshold = p.Results.threshold;
    lambda    = p.Results.lambda;
    p_asym    = p.Results.p_asym;
    niter     = p.Results.niter;

    ppm  = nmrData.spec.ppm(:);
    spec = nmrData.spec.data(:);
    N    = numel(ppm);

    %% Build baseline reference mask (quality evaluation + 'poly' fitting points)
    if isempty(regions)
        % Auto-detect: points where |real(spec)| is below threshold x peak
        maxVal     = max(abs(real(spec)));
        isBaseline = abs(real(spec)) < threshold * maxVal;
    else
        isBaseline = false(N, 1);
        for k = 1:size(regions, 1)
            lo = min(regions(k, :));
            hi = max(regions(k, :));
            isBaseline = isBaseline | (ppm >= lo & ppm <= hi);
        end
    end

    nBL = sum(isBaseline);

    %% Compute baseline based on method
    switch method
        case 'poly'
            if nBL < degree + 1
                nmr.util.log.warn( ...
                    'correctBaseline: only %d baseline pts found (need >= %d for degree %d); skipping', ...
                    nBL, degree + 1, degree);
                return;
            end
            ppmBL  = ppm(isBaseline);
            specBL = real(spec(isBaseline));
            % polyfit may issue conditioning warnings for high degrees; suppress cleanly
            warnState = warning('off', 'MATLAB:polyfit:RepeatedPointsOrRescale');
            coeffs    = polyfit(ppmBL, specBL, degree);
            warning(warnState);
            baseline = polyval(coeffs, ppm);  % real-valued column vector

        case 'als'
            % Asymmetric Least Squares Smoothing (Eilers & Boelens 2005)
            if niter == 0, niter = 10; end
            baseline = computeALS_(real(spec), lambda, p_asym, niter);

        case 'snip'
            % Statistics-sensitive Non-linear Iterative Peak-clipping (Ryan et al. 1988)
            if niter == 0, niter = 50; end
            baseline = computeSNIP_(real(spec), niter);

        otherwise
            error('nmr:processing:correctBaseline:unknownMethod', ...
                'Unknown method ''%s''. Use ''poly'', ''als'', or ''snip''.', method);
    end

    % Subtracting a real vector from a complex vector affects only the real part
    nmrData.spec.data = nmrData.spec.data - baseline;

    %% B-2: Compute baseline quality metrics (ADR-013)
    % Evaluate residual on the baseline reference region after subtraction
    specAfter = real(nmrData.spec.data(:));
    if nBL > 0
        residuals = specAfter(isBaseline);
        res_mean  = mean(residuals);
        res_std   = std(residuals);
    else
        res_mean = 0;
        res_std  = 0;
    end

    % Noise sigma: prefer proc.snr_sigma if available, else fall back to res_std
    if isfield(nmrData.proc, 'snr_sigma') && nmrData.proc.snr_sigma > 0
        noise_sigma = nmrData.proc.snr_sigma;
    elseif res_std > 0
        noise_sigma = res_std;
    else
        noise_sigma = 1;  % avoid divide-by-zero
    end
    offset_ratio = abs(res_mean) / noise_sigma;

    nmrData.proc.baseline_quality = struct( ...
        'residual_mean', res_mean, ...
        'residual_std',  res_std, ...
        'offset_ratio',  offset_ratio);

    if offset_ratio >= 1.0
        nmr.util.log.warn( ...
            'correctBaseline: offset_ratio=%.2f >= 1.0 -- residual baseline offset detected', ...
            offset_ratio);
    end
    nmr.util.log.info( ...
        'correctBaseline: method=%s  baseline_quality: res_mean=%.4g  res_std=%.4g  offset_ratio=%.3f', ...
        method, res_mean, res_std, offset_ratio);

    %% Append history
    entry.operation = 'correctBaseline';
    switch method
        case 'poly'
            entry.params = struct('method', method, 'degree', degree, ...
                                  'nBaselinePts', nBL, 'threshold', threshold);
        case 'als'
            entry.params = struct('method', method, 'lambda', lambda, ...
                                  'p_asym', p_asym, 'niter', niter);
        case 'snip'
            entry.params = struct('method', method, 'niter', niter);
    end
    entry.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS');
    if ~isfield(nmrData.proc, 'history') || isempty(nmrData.proc.history)
        nmrData.proc.history = entry;
    else
        nmrData.proc.history(end+1) = entry;
    end

    switch method
        case 'poly'
            nmr.util.log.info('correctBaseline: degree-%d polynomial, %d baseline pts', degree, nBL);
        case 'als'
            nmr.util.log.info('correctBaseline: ALS  lambda=%.1g  p_asym=%.3f  niter=%d', ...
                lambda, p_asym, niter);
        case 'snip'
            nmr.util.log.info('correctBaseline: SNIP niter=%d', niter);
    end
end

% ----------------------------------------------------------------
% Local helper: Asymmetric Least Squares (Eilers & Boelens 2005)
% ----------------------------------------------------------------
function z = computeALS_(y, lambda, p, niter)
% ALS baseline estimation via weighted penalised least squares.
% y     : real spectrum (column vector, length N)
% lambda: smoothness parameter (>0; larger => smoother baseline)
% p     : asymmetry parameter in (0,1); smaller => follows lower envelope
% niter : number of weight-update iterations (5-20 typically sufficient)
%
% Minimises: w'*(y-z).^2 + lambda * ||D^2 z||^2
% where weights are updated asymmetrically at each iteration.
%
% Early exit: terminates when the relative change in baseline drops below
% 1e-6 (convergence tolerance), saving computation for large spectra.
    N = numel(y);
    y = y(:);
    D = diff(speye(N), 2);   % (N-2) x N second-difference operator
    w = ones(N, 1);
    z = y;
    for k = 1:niter  %#ok<FXUP>
        W     = spdiags(w, 0, N, N);
        z_new = (W + lambda * (D' * D)) \ (W * y);
        % Convergence check: stop early when relative change is negligible
        if norm(z_new - z) < 1e-6 * (norm(z_new) + 1e-15)
            z = z_new;
            break;
        end
        z = z_new;
        w = p * double(y > z) + (1 - p) * double(y <= z);
    end
end

% ----------------------------------------------------------------
% Local helper: SNIP (Ryan et al. 1988)
% ----------------------------------------------------------------
function z = computeSNIP_(y, niter)
% SNIP baseline estimation by iterative peak clipping.
% y    : real spectrum (column vector, length N)
% niter: number of iterations (= maximum window half-width in points)
%        Should exceed the peak half-width in data points for full clipping.
%        Default 50 is safe for typical 1H peaks (<10 pts wide at 1024 pts).
%
% At each iteration m=1..niter:
%   z(i) = min( z(i), ( z(i-m) + z(i+m) ) / 2 )
% Boundary: padded with the edge value of the current vector.
    N = numel(y);
    v = y(:);
    for m = 1:niter
        v_lo = [v(1)*ones(m, 1); v(1:N-m)];   % right-shift by m (left-boundary pad)
        v_hi = [v(m+1:N);        v(N)*ones(m, 1)];  % left-shift  by m (right-boundary pad)
        v    = min(v, (v_lo + v_hi) * 0.5);
    end
    z = v;
end
