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
%   nmrData = nmr.processing.correctBaseline(nmrData, 'method', 'auto');   % nucleus-aware auto-select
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
% Method 'auto':
%   Selects the method automatically based on nmrData.params.nucleus:
%     nucleus='1H'   -> 'als'   (ALS — robust for dense 1H spectra)
%     all others     -> 'snip'  (SNIP — reliable for sparse 13C/19F/31P)
%   Use this when you do not know the best method for your data type.
%   All method-specific options (lambda, p_asym, niter) still apply.
%
% Method 'als' Options (Eilers & Boelens 2005, Anal. Chem.):
%   'lambda'     (scalar > 0, default 1e6)      - smoothness (larger = smoother)
%   'p_asym'     (scalar in (0,1), default 0.01) - asymmetry (smaller = lower envelope)
%                NOTE: p_asym=0.01 assumes all peaks are POSITIVE (absorption-mode).
%                Use 'poly' or 'snip' for spectra with inverted peaks
%                (e.g. DEPT, difference spectra, edited HSQC).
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
%
% See also: nmr.processing.pickPeaks, nmr.processing.applyPreset

    if ~nmrData.proc.isFT
        error('nmr:processing:correctBaseline:notFT', ...
            'correctBaseline requires proc.isFT = true. Call doFFT first.');
    end
    if isfield(nmrData.spec, 'ppm_f1') && size(nmrData.spec.data, 2) > 1
        error('nmr:processing:correctBaseline:not1D', ...
            'correctBaseline does not support 2-D spectra.');
    end

    p = inputParser;
    % NOTE: validation allows 'auto' — resolved to concrete method below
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

    %% Resolve 'auto' to a concrete method based on nucleus
    if strcmp(method, 'auto')
        nuc = '';
        if isfield(nmrData, 'params') && isfield(nmrData.params, 'nucleus')
            nuc = lower(strrep(char(nmrData.params.nucleus), ' ', ''));
        end
        if strcmp(nuc, '1h')
            method = 'als';
        else
            method = 'snip';
        end
        nmr.util.log.info('correctBaseline: ''auto'' selected ''%s'' (nucleus=''%s'')', method, nuc);
    end

    ppm  = nmrData.spec.ppm(:);
    % For multi-column data (e.g. DOSY arrays: nPts x nGrad), estimate the
    % baseline from column 1 (highest SNR: weakest gradient) and apply the
    % same baseline to all gradient steps.  A single baseline vector is
    % physically correct because the hardware DC offset is gradient-independent.
    isMultiCol = size(nmrData.spec.data, 2) > 1;
    if isMultiCol
        spec = nmrData.spec.data(:, 1);   % representative column
    else
        spec = nmrData.spec.data(:);
    end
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
                'Unknown method ''%s''. Use ''poly'', ''als'', ''snip'', or ''auto''.', method);
    end

    % Subtracting a real vector from a complex vector affects only the real part.
    % For multi-column data (DOSY), apply the same baseline to every column.
    if isMultiCol
        nmrData.spec.data = nmrData.spec.data - repmat(baseline, 1, size(nmrData.spec.data, 2));
    else
        nmrData.spec.data = nmrData.spec.data - baseline;
    end

    %% B-2: Compute baseline quality metrics (ADR-013)
    % Evaluate residual on the baseline reference region after subtraction.
    % For multi-column data, use column 1 (same column used for estimation).
    if isMultiCol
        specAfter = real(nmrData.spec.data(:, 1));
    else
        specAfter = real(nmrData.spec.data(:));
    end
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

    % Nucleus-aware warning threshold for offset_ratio:
    %   1H:     1.0  -- dense baseline reference regions; noise estimate is reliable
    %   sparse (13C/19F/31P/others): 3.0 -- broad, sparse baseline with few signal
    %     points makes noise estimation less reliable; S-04 measured 2.13 on a
    %     physically valid 13C acquisition (not a baseline correction failure).
    offset_thresh = 1.0;
    nuc_str_bl = '';
    if isfield(nmrData, 'params') && isfield(nmrData.params, 'nucleus')
        nuc_str_bl = lower(strrep(char(nmrData.params.nucleus), ' ', ''));
    end
    if ~strcmp(nuc_str_bl, '1h')
        offset_thresh = 3.0;
    end

    if offset_ratio >= offset_thresh
        nmr.util.log.warn( ...
            'correctBaseline: offset_ratio=%.2f >= %.1f (nucleus=%s) -- residual baseline offset detected', ...
            offset_ratio, offset_thresh, nuc_str_bl);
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
% lambda: smoothness parameter (>0; larger => smoother baseline).
%         Scale-invariant: internally normalised to max(|y|)=1 so the
%         same lambda works regardless of spectrum amplitude.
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

    % ---- Scale-normalisation ------------------------------------------
    % The optimisation mixes a data-fidelity term (scale ~ max|y|^2 * N)
    % and a smoothness term (scale ~ lambda).  Without normalisation the
    % two terms become unbalanced for large spectrum amplitudes (e.g. real
    % NMR data at O(1e7–1e9) vs synthetic tests at O(1)), causing the
    % baseline to track the signal rather than stay near the noise floor.
    % Normalising to unit peak amplitude makes lambda scale-invariant.
    scale = max(abs(y));
    if scale == 0
        z = zeros(N, 1);
        return;
    end
    y_n = y / scale;
    % -------------------------------------------------------------------

    D = diff(speye(N), 2);   % (N-2) x N second-difference operator
    w = ones(N, 1);
    z_n = y_n;
    for k = 1:niter  %#ok<FXUP>
        W     = spdiags(w, 0, N, N);
        z_new = (W + lambda * (D' * D)) \ (W * y_n);
        % Convergence check: stop early when relative change is negligible
        if norm(z_new - z_n) < 1e-6 * (norm(z_new) + 1e-15)
            z_n = z_new;
            break;
        end
        z_n = z_new;
        w = p * double(y_n > z_n) + (1 - p) * double(y_n <= z_n);
    end
    z = z_n * scale;   % denormalise back to original amplitude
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
    for m = 1:min(niter, N)   % a window wider than the spectrum adds nothing
        v_lo = [v(1)*ones(m, 1); v(1:N-m)];   % right-shift by m (left-boundary pad)
        v_hi = [v(m+1:N);        v(N)*ones(m, 1)];  % left-shift  by m (right-boundary pad)
        v    = min(v, (v_lo + v_hi) * 0.5);
    end
    z = v;
end
