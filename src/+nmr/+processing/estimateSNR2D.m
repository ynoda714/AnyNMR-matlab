function nmrData = estimateSNR2D(nmrData, varargin)
% nmr.processing.estimateSNR2D - Estimate SNR of a 2D NMR spectrum
%
% SNR = max_peak_height / sigma_noise
% where sigma_noise is the standard deviation of four corner tiles of the
% 2D spectrum (outermost noiseFrac in both F2 and F1 directions).
%
% Usage:
%   nmrData = nmr.processing.estimateSNR2D(nmrData);
%   nmrData = nmr.processing.estimateSNR2D(nmrData, 'noiseFrac', 0.08);
%   nmrData = nmr.processing.estimateSNR2D(nmrData, ...
%       'noiseRegion', [8 10], 'noiseRegion_f1', [8 10]);
%
% Options (Name-Value):
%   'noiseFrac'       (scalar in (0,0.45), default 0.05)
%                     Fraction of each dimension used as the noise border
%                     on EACH side. Applied to both F2 and F1.
%   'noiseRegion'     (1x2 double, ppm range [lo hi] in F2)
%                     Override automatic F2 noise region with explicit range.
%   'noiseRegion_f1'  (1x2 double, ppm range [lo hi] in F1)
%                     Override automatic F1 noise region with explicit range.
%                     If 'noiseRegion' is given but this is empty, all F1
%                     indices are used (F2 stripe instead of corner).
%   'threshold'       (numeric scalar)
%                     SNR warning threshold override. When omitted, the
%                     nucleus-aware default is used (1H: 10, 13C: 5, others: 3).
%
% Output:
%   nmrData.proc.snr             - scalar SNR estimate
%   nmrData.proc.snr_sigma       - noise sigma used
%   nmrData.proc.snr_threshold   - threshold used for warning
%   nmrData.proc.snr_noise_region - struct with fields:
%       .ppm_min, .ppm_max       - F2 ppm range of noise region
%       .ppm_min_f1, .ppm_max_f1 - F1 ppm range of noise region
%       .n_points                - total noise points used
%
% Notes:
%   - Requires proc.isFT = true and raw.dim = 2
%   - Operates on real(spec.data)
%   - spec.data dimensions: [nF2, nF1] (rows = F2, columns = F1)
%   - SNR threshold is nucleus-aware (F2 nucleus): 1H=10, 13C=5, others=3
%
% See also: nmr.processing.estimateSNR

    % --- Validate state ---
    if ~nmrData.proc.isFT
        error('nmr:processing:estimateSNR2D:notFT', ...
            'estimateSNR2D requires proc.isFT = true. Call doFFT2D first.');
    end
    if nmrData.raw.dim ~= 2
        error('nmr:processing:estimateSNR2D:not2D', ...
            'estimateSNR2D requires raw.dim = 2. Use estimateSNR for 1D data.');
    end

    % --- Parse options ---
    p = inputParser;
    addParameter(p, 'noiseFrac',      0.05, ...
        @(x) isnumeric(x) && isscalar(x) && x > 0 && x < 0.45);
    addParameter(p, 'noiseRegion',    [], ...
        @(x) isempty(x) || (isnumeric(x) && numel(x) == 2));
    addParameter(p, 'noiseRegion_f1', [], ...
        @(x) isempty(x) || (isnumeric(x) && numel(x) == 2));
    addParameter(p, 'threshold',      [], ...
        @(x) isempty(x) || (isnumeric(x) && isscalar(x) && x > 0));
    parse(p, varargin{:});
    noiseFrac      = p.Results.noiseFrac;
    noiseRegion    = p.Results.noiseRegion;
    noiseRegion_f1 = p.Results.noiseRegion_f1;
    thrOverride    = p.Results.threshold;

    % --- Nucleus-aware threshold (F2 nucleus) ---
    if isempty(thrOverride)
        nucleus = '';
        if isfield(nmrData, 'params') && isfield(nmrData.params, 'nucleus')
            nucleus = lower(strtrim(nmrData.params.nucleus));
        end
        switch nucleus
            case '1h';  snrThreshold = 10;
            case '13c'; snrThreshold = 5;
            otherwise;  snrThreshold = 3;
        end
    else
        snrThreshold = thrOverride;
    end

    sRe   = real(nmrData.spec.data);   % [nF2 x nF1]
    ppmF2 = nmrData.spec.ppm(:);       % nF2 x 1
    ppmF1 = nmrData.spec.ppm_f1(:);    % nF1 x 1
    [nF2, nF1] = size(sRe);

    % --- Build F2 row mask ---
    if isempty(noiseRegion)
        nPtsF2 = max(1, round(nF2 * noiseFrac));
        rowMask = false(nF2, 1);
        rowMask(1:nPtsF2)             = true;
        rowMask(end-nPtsF2+1:end)     = true;
    else
        lo = min(noiseRegion); hi = max(noiseRegion);
        rowMask = (ppmF2 >= lo) & (ppmF2 <= hi);
        if sum(rowMask) < 2
            error('nmr:processing:estimateSNR2D:badNoiseRegion', ...
                'noiseRegion [%.2f %.2f] ppm (F2) contains fewer than 2 rows.', lo, hi);
        end
    end

    % --- Build F1 column mask ---
    if isempty(noiseRegion_f1)
        nPtsF1 = max(1, round(nF1 * noiseFrac));
        colMask = false(nF1, 1);
        colMask(1:nPtsF1)             = true;
        colMask(end-nPtsF1+1:end)     = true;
    else
        lo1 = min(noiseRegion_f1); hi1 = max(noiseRegion_f1);
        colMask = (ppmF1 >= lo1) & (ppmF1 <= hi1);
        if sum(colMask) < 2
            error('nmr:processing:estimateSNR2D:badNoiseRegionF1', ...
                'noiseRegion_f1 [%.2f %.2f] ppm (F1) contains fewer than 2 columns.', lo1, hi1);
        end
    end

    % --- Extract noise corner elements ---
    noiseRaw = sRe(rowMask, colMask);
    noiseRaw = noiseRaw(:);

    if numel(noiseRaw) < 4
        error('nmr:processing:estimateSNR2D:tooFewNoisePoints', ...
            'Corner noise region contains fewer than 4 points (%d). Increase noiseFrac.', ...
            numel(noiseRaw));
    end

    % --- MAD-based outlier exclusion (consistent with estimateSNR) ---
    med      = median(noiseRaw);
    mad_val  = median(abs(noiseRaw - med));
    sigma_mad = mad_val / 0.6745;
    if sigma_mad > 0
        outlier = abs(noiseRaw - med) > 3 * sigma_mad;
        if sum(~outlier) >= 4
            noiseRaw = noiseRaw(~outlier);
        end
    end

    sigma = std(noiseRaw);

    if sigma == 0
        nmr.util.log.warn('estimateSNR2D: noise sigma = 0 (all-zero corner region); SNR set to Inf');
        snr = Inf;
    else
        snr = max(sRe(:)) / sigma;
    end

    if snr < snrThreshold
        nmr.util.log.warn('estimateSNR2D: SNR=%.1f < threshold=%.0f (nucleus=%s)', ...
            snr, snrThreshold, nmrData.params.nucleus);
    end

    % --- Store results ---
    nmrData.proc.snr           = snr;
    nmrData.proc.snr_sigma     = sigma;
    nmrData.proc.snr_threshold = snrThreshold;

    noiseRowIdx = find(rowMask);
    noiseColIdx = find(colMask);
    nmrData.proc.snr_noise_region = struct( ...
        'ppm_min',     min(ppmF2(noiseRowIdx)), ...
        'ppm_max',     max(ppmF2(noiseRowIdx)), ...
        'ppm_min_f1',  min(ppmF1(noiseColIdx)), ...
        'ppm_max_f1',  max(ppmF1(noiseColIdx)), ...
        'n_points',    numel(noiseRaw));

    %% ---- History ----
    entry.operation = 'estimateSNR2D';
    entry.params    = struct('noiseFrac', noiseFrac, 'snr', snr, ...
        'n_points', nmrData.proc.snr_noise_region.n_points);
    entry.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS'); %#ok<TNOW1,DATST>
    if isfield(nmrData.proc, 'history') && ~isempty(nmrData.proc.history)
        nmrData.proc.history(end+1) = entry;
    else
        nmrData.proc.history = entry;
    end

    nmr.util.log.info( ...
        'estimateSNR2D: SNR=%.1f (sigma=%.4g, maxPeak=%.4g, threshold=%.0f, F2=[%.2f,%.2f] F1=[%.2f,%.2f] %dpts)', ...
        snr, sigma, max(sRe(:)), snrThreshold, ...
        nmrData.proc.snr_noise_region.ppm_min, ...
        nmrData.proc.snr_noise_region.ppm_max, ...
        nmrData.proc.snr_noise_region.ppm_min_f1, ...
        nmrData.proc.snr_noise_region.ppm_max_f1, ...
        nmrData.proc.snr_noise_region.n_points);
end
