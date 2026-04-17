function ax = plotSpectrum1D(nmrData, varargin)
% nmr.visualization.plotSpectrum1D  Plot a 1D NMR spectrum
%
% Usage:
%   ax = nmr.visualization.plotSpectrum1D(nmrData)
%   ax = nmr.visualization.plotSpectrum1D(nmrData, 'Visible', 'off')
%   ax = nmr.visualization.plotSpectrum1D(nmrData, 'Parent', uiAx)
%
% Name-Value Options:
%   'Parent'             - axes handle to plot into; default creates a new figure
%   'Visible'            - figure visibility 'on'|'off'; default 'on'
%                          Ignored when 'Parent' is supplied
%   'Title'              - title string; default ''
%   'PeakAnnot'          - logical, show peak labels; default true when peaks field exists
%   'PeakAnnotMaxN'      - max number of peak labels to show (tallest first);
%                          default 10. Set 0 to disable, Inf to show all.
%   'PeakAnnotMinSpacing'- minimum ppm gap between adjacent peak labels;
%                          labels closer than this are suppressed. Default 0.05 ppm.
%   'XLim'               - [lo hi] ppm range override; default covers full spec.ppm
%   'YLimFraction'       - scalar in (0, 1]; sets the y-axis upper limit to the
%                          YLimFraction-quantile of the spectral intensity within the
%                          visible ppm window, scaled up by 1.1. Useful for water-
%                          suppressed spectra where a dominant solvent peak hides
%                          metabolite signals. Default [] (auto, no percentile clamp).
%                          Example: 0.999 clips the top 0.1% of intensities.
%   'YLimExcludeRegions' - Nx2 matrix of [ppmLo ppmHi] regions excluded when
%                          computing the YLimFraction percentile. Only used when
%                          YLimFraction is set. Default [] (no exclusion).
%                          Example: [4.2 5.2] excludes the water peak region.
%   'Style'              - 'default'|'publication'; 'publication' applies Arial 10pt /
%                          spectrum 1.0pt / axes 1.5pt / grid off. Default 'default'.
%
% Returns:
%   ax - axes handle
%
% See also: nmr.visualization.plotFid, nmr.visualization.overlaySpectra,
%           nmr.visualization.plotContour2D, nmr.visualization.exportFigure

    if ~nmrData.proc.isFT
        error('nmr:visualization:plotSpectrum1D:notFT', ...
            'plotSpectrum1D requires proc.isFT = true. Call doFFT first.');
    end

    p = inputParser;
    addParameter(p, 'Parent',              [],          @(x) isempty(x) || isgraphics(x));
    addParameter(p, 'Visible',             'on',        @(x) ismember(x, {'on', 'off'}));
    addParameter(p, 'Title',               '',          @ischar);
    addParameter(p, 'PeakAnnot',           [],          @(x) isempty(x) || (islogical(x) && isscalar(x)));
    addParameter(p, 'PeakAnnotMaxN',       10,          @(x) isnumeric(x) && isscalar(x) && x >= 0);
    addParameter(p, 'PeakAnnotMinSpacing', 0.05,        @(x) isnumeric(x) && isscalar(x) && x >= 0);
    addParameter(p, 'XLim',               [],          @(x) isempty(x) || (isnumeric(x) && numel(x) == 2));
    addParameter(p, 'YLimFraction',        [],          @(x) isempty(x) || (isnumeric(x) && isscalar(x) && x > 0 && x <= 1));
    addParameter(p, 'YLimExcludeRegions',  [],          @(x) isempty(x) || (isnumeric(x) && size(x,2) == 2));
    addParameter(p, 'Style',              'default',   @(x) ismember(lower(x), {'default','publication'}));
    parse(p, varargin{:});

    parentAx      = p.Results.Parent;
    visible       = p.Results.Visible;
    titleStr      = p.Results.Title;
    peakAnnot     = p.Results.PeakAnnot;
    annotMaxN     = p.Results.PeakAnnotMaxN;
    annotMinSpc   = p.Results.PeakAnnotMinSpacing;
    xlimOvr       = p.Results.XLim;
    ylimFrac      = p.Results.YLimFraction;
    ylimExcl      = p.Results.YLimExcludeRegions;
    isPub         = strcmpi(p.Results.Style, 'publication');
    specLW      = 0.8;
    axLW        = 1.5;
    fSz         = 9;
    if isPub
        specLW = 1.0;
        fSz    = 10;
    end

    %% Create or reuse axes
    if isempty(parentAx)
        fig = figure('Visible', visible);
        ax  = axes(fig);
    else
        ax = parentAx;
    end

    %% Extract data
    ppm  = nmrData.spec.ppm(:);
    spec = real(nmrData.spec.data(:));

    %% Plot spectrum line
    plot(ax, ppm, spec, 'k-', 'LineWidth', specLW);

    %% NMR axis conventions: high ppm on left (reversed X)
    ax.XDir      = 'reverse';
    ax.LineWidth = axLW;
    ax.XGrid     = 'off';
    ax.YGrid     = 'off';
    if isPub
        ax.FontName = 'Arial';
        ax.FontSize = fSz;
    end
    xlabel(ax, 'Chemical Shift (ppm)');
    ylabel(ax, 'Intensity (a.u.)');
    if ~isempty(titleStr)
        title(ax, titleStr, 'FontSize', fSz);
    end
    box(ax, 'off');

    %% X limits -- set explicitly to avoid MATLAB auto-padding
    if ~isempty(xlimOvr)
        xlim(ax, sort(xlimOvr));          % accept [hi lo] NMR convention or [lo hi]
    else
        xlim(ax, [min(ppm), max(ppm)]);
    end

    %% Y limits -- optional percentile clamp (YLimFraction)
    if ~isempty(ylimFrac)
        % Determine the visible ppm window
        visXLim = xlim(ax);
        visLo   = min(visXLim);
        visHi   = max(visXLim);
        inView  = ppm >= visLo & ppm <= visHi;

        % Build exclusion mask
        exclMask = false(size(ppm));
        if ~isempty(ylimExcl)
            for rr = 1:size(ylimExcl, 1)
                rLo = min(ylimExcl(rr,:));
                rHi = max(ylimExcl(rr,:));
                exclMask = exclMask | (ppm >= rLo & ppm <= rHi);
            end
        end

        useMask = inView & ~exclMask;
        if sum(useMask) < 10
            % Fallback: use full visible region if exclusion left too few pts
            useMask = inView;
        end

        if any(useMask)
            yMax = quantile(spec(useMask), ylimFrac) * 1.1;
            yMin = min(spec(useMask));
            if yMax > yMin
                ylim(ax, [yMin, yMax]);
                nmr.util.log.debug( ...
                    'plotSpectrum1D: YLimFraction=%.4f => ylim=[%.3g, %.3g]', ...
                    ylimFrac, yMin, yMax);
            end
        end
    end
    %% Peak annotations
    if isempty(peakAnnot)
        peakAnnot = isfield(nmrData, 'peaks') && ~isempty(nmrData.peaks.ppm);
    end

    if peakAnnot && isfield(nmrData, 'peaks') && ~isempty(nmrData.peaks.ppm)
        hold(ax, 'on');
        pkPpm = nmrData.peaks.ppm(:);
        pkHt  = nmrData.peaks.height(:);

        %% Filter 1: keep top-N by height
        nAll = numel(pkPpm);
        if isfinite(annotMaxN) && annotMaxN < nAll
            [~, sortIdx] = sort(pkHt, 'descend');
            keepIdx = sortIdx(1:round(annotMaxN));
        else
            keepIdx = (1:nAll)';
        end
        pkPpm = pkPpm(keepIdx);
        pkHt  = pkHt(keepIdx);

        %% Filter 2: suppress labels closer than annotMinSpacing
        % Re-sort by ppm for spacing check, then restore height order
        [pkPpmSrt, srtOrd] = sort(pkPpm);
        pkHtSrt   = pkHt(srtOrd);
        showMask  = true(numel(pkPpmSrt), 1);
        for k = 2:numel(pkPpmSrt)
            if showMask(k-1) && abs(pkPpmSrt(k) - pkPpmSrt(k-1)) < annotMinSpc
                % suppress the shorter of the two
                if pkHtSrt(k) >= pkHtSrt(k-1)
                    showMask(k-1) = false;
                else
                    showMask(k)   = false;
                end
            end
        end
        pkPpmFinal = pkPpmSrt(showMask);
        pkHtFinal  = pkHtSrt(showMask);

        for k = 1:numel(pkPpmFinal)
            text(ax, pkPpmFinal(k), pkHtFinal(k), ...
                sprintf('%.2f', pkPpmFinal(k)), ...
                'HorizontalAlignment', 'center', ...
                'VerticalAlignment',   'bottom', ...
                'FontSize', 9, ...
                'Rotation', 90, ...
                'Tag',      'peakLabel');
        end
        hold(ax, 'off');

        nShown = numel(pkPpmFinal);
        if nShown < nAll
            nmr.util.log.debug('plotSpectrum1D: showing %d/%d peak labels (PeakAnnotMaxN=%d, MinSpacing=%.3f ppm)', ...
                nShown, nAll, annotMaxN, annotMinSpc);
        end
    end

    nmr.util.log.info('plotSpectrum1D: plotted %d pts, vendor=%s', numel(ppm), nmrData.info.vendor);
end
