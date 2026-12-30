function [fig, ax] = plotDOSY(nmrData, varargin)
% nmr.visualization.plotDOSY  2D DOSY map visualization (ADR-030)
%
% Plots a pseudo-2D DOSY map: chemical shift ppm (X) vs log10(D) (Y).
% Each ppm point with a valid fitted D value contributes a Gaussian
% stripe at log10(D), with height proportional to I0 (extrapolated b=0
% intensity). Peaks separated by diffusion coefficient appear at different
% Y positions, giving the characteristic DOSY map appearance.
%
% Usage:
%   fig = nmr.visualization.plotDOSY(nmrData)
%   fig = nmr.visualization.plotDOSY(nmrData, 'DRange', [1e-11 1e-8])
%   fig = nmr.visualization.plotDOSY(nmrData, 'Parent', ax)
%
% Arguments:
%   nmrData : nmrData struct with:
%     nmrData.dosy   - set by nmr.relax.attachDosy (fields: .D, .I0, .signalMask)
%     nmrData.spec.ppm  - chemical shift axis (ppm)
%
% Name-Value Options:
%   'DRange'    [1x2 double] D range (m^2/s) for log10(D) axis.
%               Default: auto from the 2nd-98th percentile of the fitted D values
%               (D >= 1e-13), extended by 1 decade on each side.
%   'nLogD'     integer >= 32, number of log10(D) axis points (default: 256)
%   'SigmaLogD' double > 0, Gaussian width in log10(D) units (default: 0.05)
%   'Parent'    axes handle; omit to create new figure
%   'Visible'   'on'|'off' (default: 'on'). Ignored when Parent is given.
%   'Title'     char - plot title (default: 'DOSY Map')
%   'Colormap'  char - MATLAB colormap name (default: 'hot')
%
% Output:
%   fig : figure handle
%   ax  : axes handle
%
% Example:
%   b       = nmr.relax.computeDosyB(nmrData);
%   result  = nmr.relax.fitDOSY(b, real(nmrData.spec.data));
%   nmrData = nmr.relax.attachDosy(nmrData, result);
%   fig     = nmr.visualization.plotDOSY(nmrData);
%
% See also: nmr.relax.fitDOSY, nmr.relax.attachDosy, nmr.relax.computeDosyB

    % --- Input validation ---
    if ~isstruct(nmrData)
        error('nmr:visualization:plotDOSY:badInput', 'nmrData must be a struct.');
    end
    if ~isfield(nmrData, 'dosy') || ~isfield(nmrData.dosy, 'D')
        error('nmr:visualization:plotDOSY:noDosyResult', ...
            'nmrData.dosy not found. Run nmr.relax.fitDOSY and nmr.relax.attachDosy first.');
    end
    if ~isfield(nmrData, 'spec') || ~isfield(nmrData.spec, 'ppm')
        error('nmr:visualization:plotDOSY:noPpm', ...
            'nmrData.spec.ppm not found. Run doFFT first.');
    end

    % --- Parse Name-Value ---
    p = inputParser;
    p.FunctionName = 'nmr.visualization.plotDOSY';
    addParameter(p, 'DRange',    [],        @(x) isempty(x) || (isnumeric(x) && numel(x)==2 && all(x>0)));
    addParameter(p, 'nLogD',     256,       @(x) isnumeric(x) && isscalar(x) && x >= 32);
    addParameter(p, 'SigmaLogD', 0.05,      @(x) isnumeric(x) && isscalar(x) && x > 0);
    addParameter(p, 'Parent',    [],        @(x) isempty(x) || isgraphics(x, 'axes'));
    addParameter(p, 'Visible',   'on',      @(x) ismember(lower(char(x)), {'on','off'}));
    addParameter(p, 'Title',     'DOSY Map', @ischar);
    addParameter(p, 'Colormap',  'hot',     @ischar);
    parse(p, varargin{:});

    dRange    = p.Results.DRange;
    nLogD     = round(p.Results.nLogD);
    sigmaLogD = p.Results.SigmaLogD;
    parentAx  = p.Results.Parent;
    visible   = p.Results.Visible;
    titleStr  = p.Results.Title;
    cmapName  = p.Results.Colormap;

    % --- Extract DOSY result fields ---
    D    = nmrData.dosy.D(:);           % [nPts x 1]
    I0   = nmrData.dosy.I0(:);          % [nPts x 1]
    mask = nmrData.dosy.signalMask(:);  % [nPts x 1] logical

    ppm  = nmrData.spec.ppm(:);         % [nPts x 1]
    nPts = numel(ppm);

    if numel(D) ~= nPts
        error('nmr:visualization:plotDOSY:sizeMismatch', ...
            'nmrData.dosy.D length (%d) != nmrData.spec.ppm length (%d).', ...
            numel(D), nPts);
    end

    % --- Determine log10(D) axis range ---
    validD = D(mask & isfinite(D) & D > 0);
    if isempty(validD)
        error('nmr:visualization:plotDOSY:noDvalues', ...
            'No valid D values found (all NaN or SNR below MinSNR). Cannot plot DOSY map.');
    end

    if isempty(dRange)
        % Use robust percentile-based range to avoid outlier-driven axis collapse.
        % Single outliers (e.g. D=1e-24 from noisy fits) would otherwise expand
        % the log10 axis to 25+ decades, compressing all real signal into one pixel.
        % Apply physical lower bound first (D < 1e-13 m²/s is unrealistic in solution NMR).
        D_PHYS_MIN = 1e-13;
        validD_range = validD(validD >= D_PHYS_MIN);
        if numel(validD_range) < 5
            validD_range = validD;  % fallback: too few points in physical range
        end
        logD_vals = log10(validD_range);
        logD_p2   = prctile(logD_vals, 2);
        logD_p98  = prctile(logD_vals, 98);
        logD_min = floor(logD_p2  - 1.0);
        logD_max = ceil(logD_p98  + 1.0);
        % Ensure reasonable range (at least 1 decade)
        if logD_max - logD_min < 1
            mid = (logD_min + logD_max) / 2;
            logD_min = mid - 0.5;
            logD_max = mid + 0.5;
        end
    else
        logD_min = log10(dRange(1));
        logD_max = log10(dRange(2));
    end

    logD_axis = linspace(logD_min, logD_max, nLogD)';  % [nLogD x 1]

    % --- Build 2D DOSY map --------------------------------------------------
    % dosyMap(i_logD, j_ppm): Gaussian contribution from each masked ppm point
    dosyMap = zeros(nLogD, nPts);
    for j = 1:nPts
        if mask(j) && isfinite(D(j)) && D(j) > 0 && I0(j) > 0
            logDj   = log10(D(j));
            dosyMap(:, j) = I0(j) * ...
                exp(-0.5 * ((logD_axis - logDj) / sigmaLogD).^2);
        end
    end

    % Normalize to [0, 1] using robust percentile to preserve contrast
    % when I0 has outliers (linear max normalization would compress all
    % real signals into near-zero when a single outlier dominates).
    nonzero = dosyMap(dosyMap > 0);
    if ~isempty(nonzero)
        mapRef = prctile(nonzero, 98);
        if mapRef > 0
            dosyMap = min(dosyMap / mapRef, 1.0);
        end
    end

    % --- Create or reuse axes ---
    if isempty(parentAx)
        fig = figure('Visible', visible);
        ax  = axes(fig);                %#ok<LAXES>
    else
        ax  = parentAx;
        fig = ax.Parent;
        while ~isa(fig, 'matlab.ui.Figure')
            fig = fig.Parent;
        end
    end

    % --- Render map ---------------------------------------------------------
    % imagesc: X = ppm index -> we set XData manually, Y = logD_axis
    imagesc(ax, ppm, logD_axis, dosyMap);
    colormap(ax, cmapName);

    % NMR convention: high ppm on left
    ax.XDir = 'reverse';
    % Large diffusion coefficient (fast, small molecule) at top
    ax.YDir = 'normal';

    % Y axis: log10(D) ticks at neat decade intervals
    decadeMin = ceil(logD_min);
    decadeMax = floor(logD_max);
    if decadeMax >= decadeMin
        yTicks = decadeMin:decadeMax;
        set(ax, 'YTick', yTicks, 'YTickLabel', arrayfun(@(v) sprintf('10^{%d}', v), yTicks, 'UniformOutput', false));
    end

    xlabel(ax, '\delta (ppm)');
    ylabel(ax, 'D (m^2 s^{-1})');
    title(ax, titleStr);

    nmr.util.log.info('plotDOSY: map %d x %d (nLogD x nPpm), %d valid D points, D=[%.1e, %.1e] m^2/s', ...
        nLogD, nPts, sum(mask & isfinite(D) & D > 0), 10^logD_min, 10^logD_max);
end
