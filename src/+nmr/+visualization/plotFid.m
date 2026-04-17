function ax = plotFid(nmrData, varargin)
% nmr.visualization.plotFid  Plot FID time-domain signal
%
% Usage:
%   ax = nmr.visualization.plotFid(nmrData)
%   ax = nmr.visualization.plotFid(nmrData, 'Part', 'both', 'Visible', 'off')
%   ax = nmr.visualization.plotFid(nmrData, 'Parent', uiAx)
%
% Name-Value Options:
%   'Parent'  - axes handle to plot into; default creates a new figure
%   'Visible' - figure visibility 'on'|'off'; default 'on'
%                Ignored when 'Parent' is supplied
%   'Part'    - which component to plot: 'real'|'imag'|'abs'|'both'; default 'real'
%   'Title'   - title string; default ''
%
% FID source priority: proc.fid (windowed/ZF) > raw.fid
%
% Returns:
%   ax - axes handle
%
% See also: nmr.visualization.plotSpectrum1D, nmr.visualization.exportFigure

    p = inputParser;
    addParameter(p, 'Parent',  [],      @(x) isempty(x) || isgraphics(x));
    addParameter(p, 'Visible', 'on',   @(x) ismember(x, {'on', 'off'}));
    addParameter(p, 'Part',    'real', @(x) ismember(x, {'real', 'imag', 'abs', 'both'}));
    addParameter(p, 'Title',   '',     @ischar);
    parse(p, varargin{:});

    parentAx = p.Results.Parent;
    visible  = p.Results.Visible;
    part     = p.Results.Part;
    titleStr = p.Results.Title;

    %% Select FID source: windowed/ZF version takes priority over raw
    if isfield(nmrData.proc, 'fid') && ~isempty(nmrData.proc.fid)
        fid = nmrData.proc.fid;
    else
        fid = nmrData.raw.fid;
    end
    t = nmrData.raw.time(:);
    fid = fid(:);

    % If proc.fid was zero-filled, extend time axis to match
    if numel(fid) ~= numel(t) && numel(t) >= 2
        dt = t(2) - t(1);
        t  = t(1) + (0:numel(fid)-1)' * dt;
    end

    %% Create or reuse axes
    if isempty(parentAx)
        fig = figure('Visible', visible);
        ax  = axes(fig);
    else
        ax = parentAx;
    end

    %% Plot
    switch part
        case 'real'
            plot(ax, t, real(fid), 'b-', 'LineWidth', 0.8);

        case 'imag'
            plot(ax, t, imag(fid), 'r-', 'LineWidth', 0.8);

        case 'abs'
            plot(ax, t, abs(fid),  'm-', 'LineWidth', 0.8);

        case 'both'
            hold(ax, 'on');
            plot(ax, t, real(fid), 'b-', 'LineWidth', 0.8);
            plot(ax, t, imag(fid), 'r-', 'LineWidth', 0.8);
            hold(ax, 'off');
            legend(ax, 'Real', 'Imag');
    end

    xlabel(ax, 'Time (s)');
    ylabel(ax, 'Amplitude (a.u.)');
    if ~isempty(titleStr)
        title(ax, titleStr);
    end
    box(ax, 'off');

    nmr.util.log.info('plotFid: plotted %d pts (%s), vendor=%s', numel(t), part, nmrData.info.vendor);
end
