function ax = overlaySpectra(nmrDataArray, varargin)
% nmr.visualization.overlaySpectra  Overlay multiple 1D NMR spectra
%
% Usage:
%   ax = nmr.visualization.overlaySpectra(nmrDataArray)
%   ax = nmr.visualization.overlaySpectra(nmrDataArray, 'Visible', 'off')
%   ax = nmr.visualization.overlaySpectra(nmrDataArray, 'Parent', uiAx)
%
% Inputs:
%   nmrDataArray - cell array of nmrData structs (all must have proc.isFT = true)
%
% Name-Value Options:
%   'Parent'    - axes handle to plot into; default creates a new figure
%   'Visible'   - figure visibility 'on'|'off'; default 'on'
%                 Ignored when 'Parent' is supplied
%   'Title'     - title string; default ''
%   'Labels'    - cell array of legend labels; default {'1','2',...}
%   'XLim'      - [lo hi] ppm range override; default covers union of all spec.ppm
%   'Colors'    - Nx3 matrix or cell array of color specs; default use Color order
%   'Normalize'     - logical, normalize each spectrum using 99th-percentile
%                     peak height; default false
%   'NormExclude'   - Rx2 matrix of [lo hi] ppm regions to exclude when
%                     computing the normalization peak (e.g. residual water).
%                     Default: [] (use full spectrum)
%   'YLimFraction'  - scalar (0,1], clip Y axis to this fraction of the
%                     tallest spectrum peak (post-normalization).
%                     Useful to suppress residual water spikes.
%                     Default: [] (no clipping)
%
% Returns:
%   ax - axes handle
%
% See also: nmr.visualization.plotSpectrum1D, nmr.visualization.exportFigure

    if ~iscell(nmrDataArray)
        error('nmr:visualization:overlaySpectra:badInput', ...
            'nmrDataArray must be a cell array of nmrData structs.');
    end
    if isempty(nmrDataArray)
        error('nmr:visualization:overlaySpectra:emptyInput', ...
            'nmrDataArray must contain at least one element.');
    end

    n = numel(nmrDataArray);

    p = inputParser;
    addParameter(p, 'Parent',    [],    @(x) isempty(x) || isgraphics(x));
    addParameter(p, 'Visible',   'on',  @(x) ismember(x, {'on', 'off'}));
    addParameter(p, 'Title',     '',    @ischar);
    addParameter(p, 'Labels',    {},    @iscell);
    addParameter(p, 'XLim',      [],    @(x) isempty(x) || (isnumeric(x) && numel(x) == 2));
    addParameter(p, 'Colors',       [],    @(x) isempty(x) || isnumeric(x) || iscell(x));
    addParameter(p, 'Normalize',    false, @(x) islogical(x) && isscalar(x));
    addParameter(p, 'NormExclude',  [],    @(x) isempty(x) || (isnumeric(x) && size(x,2)==2));
    addParameter(p, 'YLimFraction', [],    @(x) isempty(x) || (isnumeric(x) && isscalar(x) && x > 0 && x <= 1));
    parse(p, varargin{:});

    parentAx   = p.Results.Parent;
    visible    = p.Results.Visible;
    titleStr   = p.Results.Title;
    labels     = p.Results.Labels;
    xlimOvr    = p.Results.XLim;
    colors     = p.Results.Colors;
    doNorm     = p.Results.Normalize;
    normExcl   = p.Results.NormExclude;
    ylimFrac   = p.Results.YLimFraction;

    %% Validate all data are FT
    for k = 1:n
        d = nmrDataArray{k};
        if ~d.proc.isFT
            error('nmr:visualization:overlaySpectra:notFT', ...
                'Element %d is not FT-processed. Call doFFT first.', k);
        end
    end

    %% Fill default labels
    if isempty(labels)
        labels = arrayfun(@(k) num2str(k), 1:n, 'UniformOutput', false);
    end
    if numel(labels) < n
        for k = numel(labels)+1:n
            labels{k} = num2str(k);
        end
    end

    %% Create or reuse axes
    if isempty(parentAx)
        fig = figure('Visible', visible);
        ax  = axes(fig);
    else
        ax = parentAx;
    end

    %% Default color order from axes (cycle if more spectra than colors)
    defaultColors = ax.ColorOrder;
    nDefault      = size(defaultColors, 1);

    hold(ax, 'on');
    allPpm = [];

    for k = 1:n
        d    = nmrDataArray{k};
        ppm  = d.spec.ppm(:);
        spec = real(d.spec.data(:));

        if doNorm
            % Build inclusion mask (exclude specified ppm regions from peak calc)
            if isempty(normExcl)
                mask = true(size(ppm));
            else
                mask = true(size(ppm));
                for ri = 1:size(normExcl, 1)
                    lo = min(normExcl(ri,:));  hi = max(normExcl(ri,:));
                    mask = mask & ~(ppm >= lo & ppm <= hi);
                end
            end
            spec_for_norm = spec(mask);
            sorted_abs = sort(abs(spec_for_norm), 'descend');
            idx99 = max(1, round(numel(sorted_abs) * 0.01));
            pk = sorted_abs(idx99);
            if pk > 0
                spec = spec / pk;
            end
        end

        %% Determine color for this trace
        if isempty(colors)
            c = defaultColors(mod(k-1, nDefault) + 1, :);
        elseif iscell(colors)
            c = colors{mod(k-1, numel(colors)) + 1};
        else
            % Numeric matrix: each row is a color
            nRows = size(colors, 1);
            c = colors(mod(k-1, nRows) + 1, :);
        end

        plot(ax, ppm, spec, '-', 'Color', c, 'LineWidth', 0.8, ...
            'DisplayName', labels{k});

        allPpm = [allPpm; ppm]; %#ok<AGROW>
    end

    hold(ax, 'off');

    %% NMR conventions
    ax.XDir = 'reverse';
    xlabel(ax, 'Chemical Shift (ppm)');
    ylabel(ax, 'Intensity (a.u.)');

    if ~isempty(titleStr)
        title(ax, titleStr);
    end
    box(ax, 'off');

    %% Legend
    legend(ax, 'Location', 'best');

    %% X limits
    if ~isempty(xlimOvr)
        xlim(ax, sort(xlimOvr));
    else
        xlim(ax, [min(allPpm), max(allPpm)]);
    end

    %% Y limits (optional fraction-based clipping)
    if ~isempty(ylimFrac)
        % Compute the tallest peak height from plotted data (99th pct over all
        % spectra), then set YLimFraction * peak as the upper clip limit.
        ch = ax.Children;
        all_ypos = [];
        for ci = 1:numel(ch)
            if isprop(ch(ci), 'YData')
                ydata = double(ch(ci).YData(:));
                all_ypos = [all_ypos; ydata(isfinite(ydata))]; %#ok<AGROW>
            end
        end
        if ~isempty(all_ypos)
            sorted_y  = sort(all_ypos(all_ypos > 0), 'descend');
            if ~isempty(sorted_y)
                idx_p1    = max(1, round(numel(sorted_y) * 0.010)); % 99th pct
                peak_val  = sorted_y(idx_p1);
                ymax_clip = ylimFrac * peak_val;
                yl        = ylim(ax);
                ylim(ax, [max(yl(1), -ymax_clip * 0.2), ymax_clip]);
            end
        end
    end

    nmr.util.log.info('overlaySpectra: plotted %d spectra', n);
end
