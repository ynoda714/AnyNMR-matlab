function nmrData = pickPeaks(nmrData, varargin)
% nmr.processing.pickPeaks - Detect peaks in a 1D NMR spectrum
%
% Usage:
%   nmrData = nmr.processing.pickPeaks(nmrData);
%   nmrData = nmr.processing.pickPeaks(nmrData, 'minProm', 0.05);
%   nmrData = nmr.processing.pickPeaks(nmrData, 'minHeight', 1e4);
%
% Options (Name-Value):
%   'minHeight'  (numeric, []) - absolute minimum peak height.
%                Default: none (0 threshold applied).
%   'minProm'    (numeric in (0,1), default 0.02)
%                Minimum peak prominence as a fraction of the spectral maximum.
%   'maxWidth'   (numeric, []) - maximum peak width in ppm; no limit by default.
%
% Output fields added to nmrData.peaks:
%   .ppm     (Kx1) - peak positions in ppm
%   .hz      (Kx1) - peak positions in Hz
%   .height  (Kx1) - peak heights (real part amplitude)
%   .width   (Kx1) - approximate full-width at half-maximum in ppm
%
% Notes:
%   - Requires proc.isFT = true
%   - Operates on real(spec.data); complex/imaginary part is ignored
%   - ppm axis is monotonically decreasing (high ppm at index 1), which is
%     standard NMR convention; findpeaks works on array indices so direction
%     does not affect peak detection
%   - Calls Signal Processing Toolbox findpeaks

    if ~nmrData.proc.isFT
        error('nmr:processing:pickPeaks:notFT', ...
            'pickPeaks requires proc.isFT = true. Call doFFT first.');
    end

    p = inputParser;
    addParameter(p, 'minHeight', [],   @(x) isempty(x) || (isnumeric(x) && isscalar(x)));
    addParameter(p, 'minProm',   0.02, @(x) isnumeric(x) && x > 0);
    addParameter(p, 'maxWidth',  [],   @(x) isempty(x) || (isnumeric(x) && isscalar(x)));
    parse(p, varargin{:});
    minHeight = p.Results.minHeight;
    minProm   = p.Results.minProm;
    maxWidth  = p.Results.maxWidth;

    ppm  = nmrData.spec.ppm(:);
    sRe  = real(nmrData.spec.data(:));
    N    = numel(sRe);

    maxVal = max(sRe);
    if maxVal <= 0
        nmr.util.log.warn('pickPeaks: no positive signal in real spectrum; no peaks found');
        nmrData.peaks = struct('ppm', zeros(0,1), 'hz', zeros(0,1), ...
                               'height', zeros(0,1), 'width', zeros(0,1));
        return;
    end

    %% Build findpeaks argument list
    fpArgs = {'MinPeakProminence', minProm * maxVal};

    if ~isempty(minHeight)
        fpArgs = [fpArgs, {'MinPeakHeight', minHeight}];
    end

    % Convert ppm width to samples (ppm spacing is uniform but decreasing)
    dppm = abs(ppm(2) - ppm(1));   % ppm per sample (positive)
    if ~isempty(maxWidth)
        fpArgs = [fpArgs, {'MaxPeakWidth', maxWidth / dppm}];
    end

    %% Detect peaks
    [heights, idx, widths_pts] = findpeaks(sRe, fpArgs{:});

    %% Store results
    nmrData.peaks.ppm    = ppm(idx);
    nmrData.peaks.hz     = nmrData.spec.hz(idx);
    nmrData.peaks.height = heights;
    nmrData.peaks.width  = widths_pts(:) .* dppm;   % convert samples -> ppm

    %% Append history
    K = numel(idx);
    entry.operation = 'pickPeaks';
    entry.params    = struct('nPeaks', K, 'minProm', minProm);
    entry.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS');
    if ~isfield(nmrData.proc, 'history') || isempty(nmrData.proc.history)
        nmrData.proc.history = entry;
    else
        nmrData.proc.history(end+1) = entry;
    end

    nmr.util.log.info('pickPeaks: %d peak(s) detected', K);
end
