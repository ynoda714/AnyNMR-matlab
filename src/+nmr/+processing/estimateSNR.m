function nmrData = estimateSNR(nmrData, varargin)
% nmr.processing.estimateSNR - Estimate signal-to-noise ratio of a 1D NMR spectrum
%
% SNR = max_peak_height / sigma_noise
% where sigma_noise is the standard deviation of a noise-only region at both
% ends of the spectrum (default: outermost 5% on each side).
%
% Usage:
%   nmrData = nmr.processing.estimateSNR(nmrData);
%   nmrData = nmr.processing.estimateSNR(nmrData, 'noiseFrac', 0.08);
%   nmrData = nmr.processing.estimateSNR(nmrData, 'noiseRegion', [10 12]);
%
% Options (Name-Value):
%   'noiseFrac'    (scalar in (0,0.5), default 0.05)
%                  Fraction of spectrum length used as noise region on EACH side.
%   'noiseRegion'  (1x2 double, ppm range [lo hi]) - override automatic noise
%                  region with an explicit ppm window (both ends merged if needed).
%   'threshold'    (numeric scalar, default: auto from nucleus)
%                  SNR below this value triggers a WARNING. When omitted, the
%                  nucleus-aware default is used (1H: 10, 13C: 5, others: 3).
%
% Output:
%   nmrData.proc.snr           - scalar SNR estimate
%   nmrData.proc.snr_sigma     - noise sigma used in the estimate
%   nmrData.proc.snr_threshold - threshold used for the warning (nucleus-aware)
%
% Notes:
%   - Requires proc.isFT = true
%   - Operates on real(spec.data)
%   - SNR threshold is nucleus-aware: 1H=10, 13C=5, others=3
%   - proc.snr is for diagnostic use only (not amplitude-normalised)
%
% See also: nmr.processing.estimateSNR2D, nmr.processing.estimateT2starFid

    if ~nmrData.proc.isFT
        error('nmr:processing:estimateSNR:notFT', ...
            'estimateSNR requires proc.isFT = true. Call doFFT first.');
    end
    if isfield(nmrData.spec, 'ppm_f1') && size(nmrData.spec.data, 2) > 1
        error('nmr:processing:estimateSNR:not1D', ...
            'estimateSNR does not support 2-D spectra.');
    end

    p = inputParser;
    addParameter(p, 'noiseFrac',   0.05, ...
        @(x) isnumeric(x) && isscalar(x) && x > 0 && x < 0.5);
    addParameter(p, 'noiseRegion', [],   ...
        @(x) isempty(x) || (isnumeric(x) && numel(x) == 2));
    addParameter(p, 'threshold',   [],   ...
        @(x) isempty(x) || (isnumeric(x) && isscalar(x) && x > 0));
    parse(p, varargin{:});
    noiseFrac   = p.Results.noiseFrac;
    noiseRegion = p.Results.noiseRegion;
    thrOverride = p.Results.threshold;

    % --- Nucleus-aware SNR threshold ---
    if isempty(thrOverride)
        nucleus = '';
        if isfield(nmrData, 'params') && isfield(nmrData.params, 'nucleus')
            nucleus = lower(strtrim(nmrData.params.nucleus));
        end
        switch nucleus
            case '1h'
                snrThreshold = 10;
            case '13c'
                snrThreshold = 5;
            otherwise
                snrThreshold = 3;
        end
    else
        snrThreshold = thrOverride;
    end

    sRe = real(nmrData.spec.data(:));
    N   = numel(sRe);
    ppm = nmrData.spec.ppm(:);

    %% Build noise mask
    if isempty(noiseRegion)
        % Automatic: outermost noiseFrac on each end (array-index based)
        nPts = max(1, round(N * noiseFrac));
        noiseMask = false(N, 1);
        noiseMask(1:nPts)         = true;  % ppm-high end
        noiseMask(end-nPts+1:end) = true;  % ppm-low end

        % B-3: Exclude known solvent ppm ranges from the noise region (ADR-013)
        nucleus = lower(strtrim(nmrData.params.nucleus));
        solventExclude = i_solventExcludeRanges(nucleus);
        if ~isempty(solventExclude)
            for kEx = 1:size(solventExclude, 1)
                noiseMask = noiseMask & ...
                    ~(ppm >= solventExclude(kEx,1) & ppm <= solventExclude(kEx,2));
            end
        end

        % Fall back to original mask if solvent exclusion removed too many points
        if sum(noiseMask) < 4
            noiseMask = false(N, 1);
            noiseMask(1:nPts)         = true;
            noiseMask(end-nPts+1:end) = true;
            nmr.util.log.warn( ...
                'estimateSNR: solvent exclusion left < 4 noise pts; reverting to raw end-fraction');
        end
    else
        ppmLo = min(noiseRegion);
        ppmHi = max(noiseRegion);
        noiseMask = (ppm >= ppmLo) & (ppm <= ppmHi);
        if sum(noiseMask) < 4
            error('nmr:processing:estimateSNR:badNoiseRegion', ...
                'noiseRegion [%.2f %.2f] ppm contains fewer than 4 points.', ...
                ppmLo, ppmHi);
        end
    end

    % B-3: MAD-based outlier exclusion from noise region (suppress signal contamination)
    noiseRaw = sRe(noiseMask);
    med      = median(noiseRaw);
    mad_val  = median(abs(noiseRaw - med));
    sigma_mad = mad_val / 0.6745;  % convert MAD to equivalent Gaussian sigma
    if sigma_mad > 0
        outlierMask      = abs(noiseRaw - med) > 3 * sigma_mad;
        noiseRaw_clean   = noiseRaw(~outlierMask);
        if numel(noiseRaw_clean) >= 4
            % Apply outlier exclusion back to index mask
            noiseIdx       = find(noiseMask);
            removedIdx     = noiseIdx(outlierMask);
            noiseMask(removedIdx) = false;
        end
    end

    noiseData = sRe(noiseMask);
    sigma     = std(noiseData);

    if sigma == 0
        nmr.util.log.warn('estimateSNR: noise sigma = 0 (all-zero noise region); SNR set to Inf');
        snr = Inf;
    else
        snr = max(sRe) / sigma;
    end

    if snr < snrThreshold
        nmr.util.log.warn('estimateSNR: SNR=%.1f < threshold=%.0f (nucleus=%s)', ...
            snr, snrThreshold, nmrData.params.nucleus);
    end

    nmrData.proc.snr           = snr;
    nmrData.proc.snr_sigma     = sigma;
    nmrData.proc.snr_threshold = snrThreshold;

    % B-3: Record noise region used (ADR-013)
    nmrData.proc.snr_noise_region = struct( ...
        'ppm_min',  min(ppm(noiseMask)), ...
        'ppm_max',  max(ppm(noiseMask)), ...
        'n_points', sum(noiseMask));

    %% ---- History ----
    entry.operation = 'estimateSNR';
    entry.params    = struct('noiseFrac', noiseFrac, 'snr', snr, ...
        'n_points', nmrData.proc.snr_noise_region.n_points);
    entry.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS'); %#ok<TNOW1,DATST>
    if isfield(nmrData.proc, 'history') && ~isempty(nmrData.proc.history)
        nmrData.proc.history(end+1) = entry;
    else
        nmrData.proc.history = entry;
    end

    nmr.util.log.info('estimateSNR: SNR=%.1f (sigma=%.4g, maxPeak=%.4g, threshold=%.0f, noiseRegion=[%.2f,%.2f] %dpts)', ...
        snr, sigma, max(sRe), snrThreshold, ...
        nmrData.proc.snr_noise_region.ppm_min, ...
        nmrData.proc.snr_noise_region.ppm_max, ...
        nmrData.proc.snr_noise_region.n_points);
end

% -------------------------------------------------------------------------
% B-3 helper: solvent ppm exclusion ranges by nucleus
% -------------------------------------------------------------------------
function ranges = i_solventExcludeRanges(nucleus)
% Returns an Mx2 matrix of [lo hi] ppm ranges to exclude from noise region.
% Covers common deuterated solvents residual signals by nucleus type.
    switch nucleus
        case '1h'
            ranges = [ ...
                -0.3,  0.3;   % TMS
                 2.45, 2.55;  % DMSO-d6 residual
                 3.28, 3.35;  % CD3OD residual
                 4.50, 5.10;  % HDO / H2O / D2O residual
                 7.20, 7.30;  % CHCl3 residual in CDCl3
                 7.52, 7.58]; % DMSO-d6 water overtone (rare)
        case '13c'
            ranges = [ ...
                 38.5, 40.0;  % DMSO-d6 septet
                 49.0, 50.5;  % CD3OD
                 76.5, 77.5]; % CDCl3 triplet
        otherwise
            ranges = zeros(0, 2);
    end
end
