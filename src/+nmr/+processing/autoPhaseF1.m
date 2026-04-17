function nmrData = autoPhaseF1(nmrData, varargin)
% nmr.processing.autoPhaseF1 - Automatic F1 phase correction for 2D spectra
%
% Usage:
%   nmrData = nmr.processing.autoPhaseF1(nmrData);
%   nmrData = nmr.processing.autoPhaseF1(nmrData, 'order', 0);
%   nmrData = nmr.processing.autoPhaseF1(nmrData, 'method', 'abs', 'nStart', 4);
%
% Options (Name-Value):
%   'order'     (0 or 1, default 1)  - correction order (0 = ph0 only, 1 = ph0+ph1)
%   'ph0_init'  (numeric, default 0) - initial ph0_f1 estimate (degrees)
%   'ph1_init'  (numeric, default 0) - initial ph1_f1 estimate (degrees)
%   'penalty'   (numeric, default 1) - weight on negativity penalty term
%   'method'    ('deriv'|'abs', default 'deriv') -- cost function:
%                'deriv': entropy of |diff(real(s))| -- original Chen 2002
%                'abs':   entropy of |real(s)| -- smoother landscape, more robust
%   'nStart'    (int >= 1, default 1) -- multi-start count. When > 1, seeds ph0
%               uniformly over [-180, 180) in addition to ph0_init.
%               For phase errors > 90deg, nStart >= 4 is recommended (ADR-024).
%
% Algorithm:
%   1. Compute F2-integrated F1 projection: proj = sum(spec.data, 1)  [1 x nF1]
%   2. Apply entropy minimization (Chen 2002) on the projection to find ph0/ph1
%   3. Apply found phase uniformly to all F2 rows via correctPhaseF1
%   4. Compute proc.phase_quality_f1 on the corrected projection
%
%   The F2-integration projection is the standard approach for F1 phase estimation
%   (TopSpin / MestReNova default): integrating along F2 improves SNR and yields
%   a representative 1D F1 trace (ADR-024).
%
% Notes:
%   - Requires proc.isFT = true and raw.dim == 2
%   - FnMODE-agnostic: operates on spec.data after doFFT2D regardless of FnMODE
%   - Sets proc.phase_quality_f1 (same structure as proc.phase_quality, ADR-013/024)
%   - Sets proc.isPhasedF1 = true via correctPhaseF1
%   - History entry is recorded as 'autoPhaseF1' (ADR-024)
%
% See also: nmr.processing.autoPhase, nmr.processing.correctPhaseF1,
%           nmr.processing.doFFT2D

    if ~nmrData.proc.isFT
        error('nmr:processing:autoPhaseF1:notFT', ...
            'autoPhaseF1 requires proc.isFT = true. Call doFFT2D first.');
    end
    if nmrData.raw.dim ~= 2
        error('nmr:processing:autoPhaseF1:not2D', ...
            'autoPhaseF1 requires raw.dim == 2 (got %d).', nmrData.raw.dim);
    end

    p = inputParser;
    addParameter(p, 'order',    1,       @(x) isnumeric(x) && (x == 0 || x == 1));
    addParameter(p, 'ph0_init', 0,       @isnumeric);
    addParameter(p, 'ph1_init', 0,       @isnumeric);
    addParameter(p, 'penalty',  1,       @isnumeric);
    addParameter(p, 'method',   'deriv', @(x) any(strcmp(x, {'deriv', 'abs'})));
    addParameter(p, 'nStart',   1,       @(x) isnumeric(x) && x >= 1);
    parse(p, varargin{:});
    order    = p.Results.order;
    ph0_init = p.Results.ph0_init;
    ph1_init = p.Results.ph1_init;
    lambda   = p.Results.penalty;
    method   = p.Results.method;
    nStart   = max(1, round(p.Results.nStart));

    % F2-integrated F1 projection (standard approach, ADR-024)
    f1_proj = sum(nmrData.spec.data, 1);   % 1 x nF1 complex
    spec0   = f1_proj(:);                   % nF1 x 1 column vector
    N       = numel(spec0);

    % Build ph0 candidate seeds for multi-start
    if nStart == 1
        ph0_cands = ph0_init;
    else
        grid_tmp  = linspace(-180, 180, nStart + 1);
        ph0_cands = unique([ph0_init, grid_tmp(1:end-1)]);
    end

    % Optimization (multi-start: keep global minimum)
    opts = optimset('Display', 'off', 'TolX', 1e-4, 'TolFun', 1e-6, ...
                    'MaxIter', 3000, 'MaxFunEvals', 10000);

    if order == 0
        x0_base = @(ph0_c) ph0_c;
    else
        x0_base = @(ph0_c) [ph0_c, ph1_init];
    end

    best_cost = Inf;
    x_opt     = x0_base(ph0_init);
    exitflag  = -1;

    for k_start = 1:numel(ph0_cands)
        x0_k = x0_base(ph0_cands(k_start));
        [x_k, c_k, f_k] = fminsearch(@phaseCost, x0_k, opts);
        if c_k < best_cost
            best_cost = c_k;
            x_opt     = x_k;
            exitflag  = f_k;
        end
    end

    if exitflag <= 0
        nmr.util.log.warn('autoPhaseF1: fminsearch did not converge (exitflag=%d)', exitflag);
    end

    ph0_opt = x_opt(1);
    ph1_opt = 0;
    if numel(x_opt) > 1
        ph1_opt = x_opt(2);
    end

    if abs(ph0_opt) > 360
        nmr.util.log.warn('autoPhaseF1: |ph0_f1|=%.1fdeg > 360deg -- verify result', ph0_opt);
    end
    if abs(ph1_opt) > 500
        nmr.util.log.warn('autoPhaseF1: |ph1_f1|=%.1fdeg > 500deg -- large ph1 artifact', ph1_opt);
    end

    % Apply correction (sets proc.ph0_f1, proc.ph1_f1, proc.isPhasedF1)
    nmrData = nmr.processing.correctPhaseF1(nmrData, ph0_opt, ph1_opt, 'pivot', 0.5);

    % Relabel the last history entry so callers see 'autoPhaseF1' (ADR-024)
    nmrData.proc.history(end).operation = 'autoPhaseF1';
    nmrData.proc.history(end).params    = struct( ...
        'ph0_f1', ph0_opt, 'ph1_f1', ph1_opt, 'pivot', 0.5, ...
        'order', order, 'exitflag', exitflag, ...
        'method', method, 'nStart', nStart);

    nmr.util.log.info('autoPhaseF1: ph0_f1=%.2fdeg, ph1_f1=%.2fdeg (exitflag=%d, method=%s)', ...
        ph0_opt, ph1_opt, exitflag, method);

    % --- ADR-024: Compute F1 phase quality on corrected F2 projection ---
    f1_corrected = sum(nmrData.spec.data, 1);
    sPhased      = real(f1_corrected(:));
    Np           = numel(sPhased);

    neg_mask           = sPhased < 0;
    neg_fraction       = sum(neg_mask) / Np;
    total_integral     = sum(abs(sPhased));
    if total_integral > 0
        neg_integral_ratio = abs(sum(sPhased(neg_mask))) / total_integral;
    else
        neg_integral_ratio = 0;
    end
    maxPos = max(sPhased);
    if maxPos > 0
        largest_neg_peak = abs(min(sPhased)) / maxPos;
    else
        largest_neg_peak = 0;
    end

    nmrData.proc.phase_quality_f1 = struct( ...
        'negative_fraction',       neg_fraction, ...
        'negative_integral_ratio', neg_integral_ratio, ...
        'largest_negative_peak',   largest_neg_peak);

    if neg_integral_ratio > 0.10
        nmr.util.log.warn( ...
            'autoPhaseF1: F1 negative_integral_ratio=%.3f > 0.10 -- F1 phase may be suboptimal', ...
            neg_integral_ratio);
    end
    nmr.util.log.info( ...
        'autoPhaseF1: phase_quality_f1: neg_frac=%.3f  neg_int_ratio=%.3f  largest_neg=%.3f', ...
        neg_fraction, neg_integral_ratio, largest_neg_peak);

    % ----------------------------------------------------------------
    % Nested objective function -- captures spec0, N, lambda, method
    % ----------------------------------------------------------------
    function cost = phaseCost(params)
        ph0_c = params(1);
        ph1_c = 0;
        if numel(params) > 1
            ph1_c = params(2);
        end
        n_c = (0:N-1)';
        phi = (ph0_c + ph1_c .* (n_c/N - 0.5)) .* (pi/180);
        s   = real(spec0 .* exp(1i .* phi));

        if strcmp(method, 'abs')
            s_use = abs(s);
        else
            s_use = abs(diff(s));
        end

        s_tot = sum(s_use);
        if s_tot < eps
            cost = Inf;
            return;
        end
        p_n           = s_use ./ s_tot;
        p_n(p_n <= 0) = eps;
        H             = -sum(p_n .* log(p_n));

        neg_penalty = sum(min(s, 0).^2) / N;
        cost = H + lambda * neg_penalty;
    end
end
