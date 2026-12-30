function t2star = estimateT2starFid(nmrData, varargin)
% nmr.processing.estimateT2starFid - Estimate T2* by direct FID exponential fitting
%
% Estimates T2* by fitting A*exp(-t/T2*) to the magnitude of the time-domain
% FID. The fit describes the whole FID: with several components the result is a
% mixture of their decays, not the T2* of one peak.
%
% This avoids the spectral FWHM bias introduced by shimming imperfections,
% eddy currents, and baseline/overlap artefacts in the frequency domain,
% which can cause fitPeaks-based T2* to be underestimated.
%
% Usage:
%   t2star = nmr.processing.estimateT2starFid(nmrData);
%   t2star = nmr.processing.estimateT2starFid(nmrData, 'peakPpm', 0.0);
%   t2star = nmr.processing.estimateT2starFid(nmrData, 'noiseFrac', 0.15);
%
% Options (Name-Value):
%   'peakPpm'     (scalar, [])     Accepted for compatibility; it does not
%                                  change the result (see Algorithm, step 3).
%   'noiseFrac'   (scalar 0<x<0.5, default 0.10)
%                                  Fraction of FID end points used to
%                                  estimate the noise floor.
%   'snrThreshold' (scalar >1, default 3.0)
%                                  Fitting region ends when the normalized
%                                  envelope drops below this threshold.
%
% Output:
%   t2star   Estimated T2* in seconds (scalar). Returns NaN on failure
%            (e.g., zero FID, too few points, non-monotonic decay).
%
% Algorithm:
%   1. Quick internal FFT to find the dominant peak index.
%   2. Convert peak index to exact FFT-bin frequency (avoids linspace offset).
%   3. Demodulate: fid_demod = raw.fid .* exp(-1i*2*pi*f0*t).
%      |fid_demod| equals |raw.fid| for every f0 (since |exp(i*phi)|=1), so
%      demodulation does not isolate a peak and f0 does not affect the fit.
%   4. Noise floor estimated from the last noiseFrac of the FID.
%   5. Log-linear regression (toolbox-free) on the fitting region.
%
% Notes:
%   - Uses raw.fid and raw.time (unprocessed FID; proc.isFT may be true or false).
%   - For 2D FID matrices, only the first column is used.
%   - Does not modify nmrData.
%   - proc.isFT state is not checked -- can be called at any stage.
%
% See also: nmr.processing.fitPeaks (spectrum-domain FWHM-based T2*),
%           nmr.processing.applyWindow (matched filter uses T2*),
%           nmr.processing.optimizeMatchedLbScale.
% Referenced by: ADR-022 (E-3a).

    %% Input parsing
    p = inputParser;
    addParameter(p, 'peakPpm',     [],  @(x) isempty(x) || ...
        (isnumeric(x) && isscalar(x) && isfinite(x)));
    addParameter(p, 'noiseFrac',   0.10, ...
        @(x) isnumeric(x) && isscalar(x) && x > 0 && x < 0.5);
    addParameter(p, 'snrThreshold', 3.0, ...
        @(x) isnumeric(x) && isscalar(x) && isfinite(x) && x > 1);
    parse(p, varargin{:});
    peakPpm  = p.Results.peakPpm;
    noiseFrac = p.Results.noiseFrac;
    snrThr    = p.Results.snrThreshold;

    %% Validate data
    if ~isfield(nmrData, 'raw') || ~isfield(nmrData.raw, 'fid') || ...
            isempty(nmrData.raw.fid)
        t2star = NaN;
        return;
    end

    % Use first column only (handles 2D FID matrices)
    fid = nmrData.raw.fid(:, 1);
    N   = numel(fid);

    if N < 16
        t2star = NaN;
        return;
    end

    sw = nmrData.params.sw_hz;
    t  = nmrData.raw.time(:);
    if numel(t) ~= N
        % Reconstruct time axis from sw if raw.time has wrong size
        t = (0:N-1)' / sw;
    end

    %% Determine demodulation frequency f0_hz
    if ~isempty(peakPpm)
        % User-specified peak: ppm -> Hz in the rotating frame
        % spec.hz = (ppm - ref_ppm) * bf  (from calcAxes)
        f0_hz = (peakPpm - nmrData.params.ref_ppm) * nmrData.params.bf;
    else
        % Auto-detect dominant peak from magnitude spectrum.
        % Use the same FFT convention as doFFT: flip(fftshift(fft(fid))).
        spec_mag = abs(flip(fftshift(fft(fid))));
        [~, kPeak] = max(spec_mag);

        % Convert flip+fftshift index to exact FFT-bin frequency.
        % flip(fftshift(X))(kPeak) came from fftshift(X)(N+1-kPeak):
        j     = N + 1 - kPeak;          % index in fftshift output (1-indexed)
        bin_0 = mod(j - 1 - floor(N/2), N);   % 0-indexed FFT bin
        % Frequency: k*sw/N for k=0..(N/2); (k-N)*sw/N for k>(N/2)
        if bin_0 <= N / 2
            f0_hz = double(bin_0) * sw / N;
        else
            f0_hz = double(bin_0 - N) * sw / N;
        end
    end

    %% Demodulate FID at f0_hz
    % After demodulation, the dominant component becomes near-DC:
    %   fid_demod = A*exp(-t/T2*)*exp(i*2*pi*delta_f*t) + ...
    % where delta_f = (true_freq - f0_hz) is tiny.
    % |fid_demod| ~= A*exp(-t/T2*) for isolated peaks.
    fid_demod = fid .* exp(-1i * 2 * pi * f0_hz .* t);
    fid_env   = abs(fid_demod);

    % Guard: all-zero FID
    if max(fid_env) <= 0
        t2star = NaN;
        return;
    end

    %% Estimate noise floor from the last noiseFrac of the FID
    nNoise = max(round(noiseFrac * N), 4);
    tail   = fid_env(end - nNoise + 1 : end);
    noise_mean = mean(tail);
    noise_std  = std(tail);
    noise_floor = noise_mean + noise_std;  % conservative estimate
    noise_floor = max(noise_floor, 1e-12 * max(fid_env));

    %% Find fitting region: points where SNR_env > snrThreshold
    snr_env = fid_env / noise_floor;
    iEnd = find(snr_env < snrThr, 1, 'first');
    if isempty(iEnd) || iEnd < 16
        iEnd = N;
    else
        iEnd = min(iEnd, N);
    end

    % Need at least 8 points for a meaningful fit
    if iEnd < 8
        t2star = NaN;
        return;
    end

    %% Subtract noise floor, ensure positive
    t_fit   = t(1:iEnd);
    env_fit = fid_env(1:iEnd) - noise_floor;
    env_fit = max(env_fit, eps * max(env_fit));

    %% Log-linear regression: log(env) = log(A) - (1/T2*) * t
    % Model: y = a + b*t  where a = log(A), b = -1/T2*
    % Toolbox-free: solve using the normal equations ([1, t] \ log(env))
    y_log = log(env_fit(:));
    t_col = t_fit(:);
    X = [ones(numel(t_col), 1), t_col];
    coeffs = X \ y_log;   % [a; b] by least-squares
    slope  = coeffs(2);   % b = -1/T2*

    % Validate: slope must be strictly negative (decaying signal)
    if slope >= 0 || ~isfinite(slope)
        t2star = NaN;
        return;
    end

    t2star = -1.0 / slope;

    % Final sanity check: T2* must be positive and within physical range
    % (upper bound: acquisition time; lower bound: 1/SW)
    aq = t(end);
    if ~isfinite(t2star) || t2star <= 1.0 / sw || t2star > 100 * aq
        t2star = NaN;
    end
end
