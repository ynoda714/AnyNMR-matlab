function varargout = plotContour2D(nmrData, varargin)
% nmr.visualization.plotContour2D  Plot a 2D NMR spectrum with projections
%
% Usage:
%   axC = nmr.visualization.plotContour2D(nmrData)
%   axC = nmr.visualization.plotContour2D(nmrData, 'Visible', 'off')
%   [axC, hFig] = nmr.visualization.plotContour2D(nmrData, ...)
%
% Name-Value Options:
%   'Parent'      - figure handle to plot into; default creates new figure.
%                   Passing a UIAxes handle activates UIAxes fallback mode:
%                   contour is drawn directly into the UIAxes (no projections,
%                   no interactive features). Use with App Designer panels.
%   'Visible'     - 'on'|'off'; default 'on'
%   'Title'       - title string; default auto (vendor/nucleus)
%   'Mode'        - 'abs'|'real'; 'abs' = magnitude (recommended for unphased data);
%                   'real' = real part (for phase-corrected data). Default 'abs'.
%   'Base'        - contour base level; default auto (8 x noise estimate, from the median)
%   'Factor'      - geometric ratio between levels; default 1.2
%   'NLevels'     - number of positive contour levels; default 16
%   'ColorMode'   - 'standard'|'cbf'|'publication'; default 'standard'
%   'ShowNeg'     - logical, draw negative contours (only relevant for Mode='real');
%                   default true
%   'Interactive' - logical, enable crosshair + scroll-wheel level
%                   adjustment; default true (suppressed when Visible='off')
%   'Style'       - 'default'|'publication'; 'publication' applies Arial 10pt /
%                   tight line-weight spec (contour 0.5pt / projection 1.0pt /
%                   axes 1.5pt / grid off). Default 'default'.
%
% Returns:
%   axC  - handle to the central 2D contour axes
%   hFig - figure handle (optional second output)
%
% Layout:
%   +------------------+------------------------------+
%   |                  |   F2 top projection          |
%   |                  +------------------------------+
%   |  F1 left proj    |   2D contour (axC)           |
%   |   (intensity->)   |                              |
%   +------------------+------------------------------+
%
% Contour levels:
%   levPos = Base * Factor .^ (0:NLevels-1)   (positive, solid)
%   levNeg = -fliplr(levPos)                  (negative, dashed)
%
% Interactive controls (when Interactive=true and Visible='on'):
%   Mouse hover       - crosshair + HUD ppm read-out
%   Ctrl + Wheel      - adjust base contour level (^=higher, v=lower)
%   Shift + Wheel     - adjust geometric factor
%   Z                 - toggle rubber-band zoom (left-click drag to zoom in)
%   P                 - toggle pan mode (left-click drag to pan)
%   Escape            - exit zoom / pan, return to crosshair mode
%
% See also: nmr.visualization.plotSpectrum1D,
%           nmr.processing.detectCorrelations,
%           nmr.visualization.exportFigure

    %% Validate input
    if ~isfield(nmrData, 'raw') || nmrData.raw.dim ~= 2
        error('nmr:visualization:plotContour2D:not2D', ...
            'plotContour2D requires nmrData.raw.dim = 2.');
    end
    if ~nmrData.proc.isFT
        error('nmr:visualization:plotContour2D:notFT', ...
            'plotContour2D requires proc.isFT = true. Call doFFT2D first.');
    end
    if ~isfield(nmrData.spec, 'ppm_f1')
        error('nmr:visualization:plotContour2D:noPpmF1', ...
            'plotContour2D requires spec.ppm_f1 (F1 ppm axis). Run doFFT2D first.');
    end

    %% Parse arguments
    p = inputParser;
    addParameter(p, 'Parent',      [],          @(x) isempty(x) || isgraphics(x));
    addParameter(p, 'Visible',     'on',        @(x) ismember(lower(x), {'on','off'}));
    addParameter(p, 'Title',       '',          @ischar);
    addParameter(p, 'Mode',        'abs',       @(x) ismember(lower(x), {'abs','real'}));
    addParameter(p, 'Base',        [],          @(x) isempty(x) || ...
                                                    (isnumeric(x) && isscalar(x) && x > 0));
    addParameter(p, 'Factor',      1.2,         @(x) isnumeric(x) && isscalar(x) && x > 1);
    addParameter(p, 'NLevels',     16,          @(x) isnumeric(x) && isscalar(x) && x >= 1);
    addParameter(p, 'ColorMode',   'standard',  @(x) ismember(lower(x), ...
                                                    {'standard','cbf','publication'}));
    addParameter(p, 'ShowNeg',     true,        @(x) islogical(x) && isscalar(x));
    addParameter(p, 'Interactive', true,        @(x) islogical(x) && isscalar(x));
    addParameter(p, 'Style',       'default',   @(x) ismember(lower(x), {'default','publication'}));
    parse(p, varargin{:});
    opt = p.Results;
    opt.Mode  = lower(opt.Mode);
    opt.Style = lower(opt.Style);
    isPub = strcmp(opt.Style, 'publication');

    %% Extract data
    ppmF2 = nmrData.spec.ppm(:);     % F2 direct  [nF2 x 1]
    ppmF1 = nmrData.spec.ppm_f1(:);  % F1 indirect [nF1 x 1]
    if strcmp(opt.Mode, 'abs')
        Z = abs(nmrData.spec.data);  % magnitude -- recommended for unphased 2D
    else
        Z = real(nmrData.spec.data); % real part -- use after phase correction
    end

    %% Compute contour levels
    if isempty(opt.Base)
        opt.Base = i_estimateBase(Z);
    end
    levPos = opt.Base * opt.Factor .^ (0:opt.NLevels-1);
    levNeg = -fliplr(levPos);

    %% Color scheme
    [colPos, colNeg] = i_colorScheme(lower(opt.ColorMode));

    %% Detect UIAxes mode (App Designer)
    isUIAxes = ~isempty(opt.Parent) && isa(opt.Parent, 'matlab.ui.control.UIAxes');
    if isUIAxes
        opt.Interactive = false;  % crosshair / scroll not supported in UIAxes
    end

    %% UIAxes fallback mode: draw contour directly into UIAxes, skip panel layout
    if isUIAxes
        axC = opt.Parent;
        cla(axC);
        hold(axC, 'on');
        contour(axC, ppmF2, ppmF1, Z', levPos, ...
            'LineColor', colPos, 'LineWidth', 0.5);
        if opt.ShowNeg && any(Z(:) < 0)
            contour(axC, ppmF2, ppmF1, Z', levNeg, ...
                'LineColor', colNeg, 'LineWidth', 0.5, 'LineStyle', '--');
        end
        hold(axC, 'off');
        axC.XDir  = 'reverse';
        axC.YDir  = 'reverse';
        axC.XGrid = 'off';
        axC.YGrid = 'off';
        xlabel(axC, sprintf('F2 (%s) [ppm]', nmrData.params.nucleus));
        ylabel(axC, sprintf('F1 (%s) [ppm]', i_f1nucleus(nmrData)));
        xlim(axC, [min(ppmF2), max(ppmF2)]);
        ylim(axC, [min(ppmF1), max(ppmF1)]);
        if ~isempty(opt.Title)
            title(axC, opt.Title);
        else
            autoT = sprintf('%s  %s / %s', nmrData.info.vendor, ...
                nmrData.params.nucleus, i_f1nucleus(nmrData));
            title(axC, autoT);
        end
        hFig = ancestor(axC, 'figure');
        varargout{1} = axC;
        if nargout >= 2
            varargout{2} = hFig;
        end
        nmr.util.log.info( ...
            'plotContour2D: F2=%d pts, F1=%d pts, base=%.3g, vendor=%s (UIAxes)', ...
            numel(ppmF2), numel(ppmF1), opt.Base, nmrData.info.vendor);
        return;
    end

    %% Create / reuse figure
    if isempty(opt.Parent)
        hFig = figure('Visible', opt.Visible, ...
                       'Name', '2D NMR Spectrum', ...
                       'NumberTitle', 'off');
    else
        hFig = opt.Parent;
        clf(hFig);
    end

    %% Panel layout (normalised [left bottom width height])
    %  Outer margins
    mL = 0.14;   % left  (room for F1 proj + tick labels)
    mB = 0.10;   % bottom
    mR = 0.04;   % right
    mT = 0.07;   % top
    %  Internal gaps
    gH = 0.01;   % horiz gap between F1 proj and contour
    gV = 0.01;   % vert  gap between contour and F2 proj
    %  Projection panel dimensions
    projW = 0.12;  % F1 left projection width
    projH = 0.15;  % F2 top  projection height

    % Central contour axes
    cntL = mL + projW + gH;
    cntB = mB;
    cntW = 1 - cntL - mR;
    cntH = 1 - mT - projH - gV - mB;

    % F2 top projection axes
    f2L = cntL;
    f2B = mB + cntH + gV;
    f2W = cntW;
    f2H = projH;

    % F1 left projection axes
    f1L = mL;
    f1B = mB;
    f1W = projW;
    f1H = cntH;

    axC  = axes(hFig, 'Position', [cntL, cntB, cntW, cntH]);
    axF2 = axes(hFig, 'Position', [f2L,  f2B,  f2W,  f2H]);
    axF1 = axes(hFig, 'Position', [f1L,  f1B,  f1W,  f1H]);

    %% Draw 2D contour (central axes)
    %  contour(ax, X, Y, Z, v):
    %    X = col coords (F2 ppm, length nF2)  -> size(Z',2)
    %    Y = row coords (F1 ppm, length nF1)  -> size(Z',1)
    %    Z'= [nF1 x nF2]
    hold(axC, 'on');
    contour(axC, ppmF2, ppmF1, Z', levPos, ...
        'LineColor', colPos, 'LineWidth', 0.5);
    if opt.ShowNeg && any(Z(:) < 0)
        contour(axC, ppmF2, ppmF1, Z', levNeg, ...
            'LineColor', colNeg, 'LineWidth', 0.5, 'LineStyle', '--');
    end
    hold(axC, 'off');

    %% Line-weight spec : contour 0.5pt / projection 1.0pt / axes 1.5pt
    projLW = 1.0;          % projection linewidth
    axLW   = 1.5;          % axes linewidth
    fSz    = 9;            % default font size
    if isPub
        fSz  = 10;
    end

    axC.XDir      = 'reverse';
    axC.YDir      = 'reverse';
    axC.LineWidth = axLW;
    axC.XGrid     = 'off';
    axC.YGrid     = 'off';
    if isPub
        axC.FontName = 'Arial';
        axC.FontSize = fSz;
    end
    xlabel(axC, sprintf('F2 (%s) [ppm]', nmrData.params.nucleus));
    ylabel(axC, sprintf('F1 (%s) [ppm]', i_f1nucleus(nmrData)));
    box(axC, 'off');
    xlim(axC, [min(ppmF2), max(ppmF2)]);
    ylim(axC, [min(ppmF1), max(ppmF1)]);

    %% Draw F2 top projection (skyline along F1)
    projF2 = max(abs(Z), [], 2);   % [nF2 x 1]
    plot(axF2, ppmF2, projF2, 'k-', 'LineWidth', projLW);
    axF2.XDir      = 'reverse';
    axF2.XTickLabel = {};
    axF2.YTickLabel = {};
    axF2.LineWidth = axLW;
    axF2.XGrid     = 'off';
    axF2.YGrid     = 'off';
    if isPub
        axF2.FontName = 'Arial';
        axF2.FontSize = fSz;
    end
    box(axF2, 'off');
    xlim(axF2, [min(ppmF2), max(ppmF2)]);
    % Clip Y-axis to 98th-percentile so a dominant peak (TMS/solvent)
    % does not compress all other signals to invisibility.
    ylim(axF2, [0, max(prctile(projF2, 98) * 1.4, eps)]);

    %% Draw F1 left projection (skyline along F2, plotted as horizontal trace)
    %  Intensity on X (grows leftward -> XDir=reverse), F1 ppm on Y
    projF1 = max(abs(Z), [], 1)';  % [nF1 x 1]
    plot(axF1, projF1, ppmF1, 'k-', 'LineWidth', projLW);
    axF1.XDir      = 'reverse';   % intensity grows toward the left (away from axC)
    axF1.YDir      = 'reverse';   % matches axC Y direction
    axF1.XTickLabel = {};
    axF1.YTickLabel = {};
    axF1.Color     = 'none';      % transparent background: reveals axC Y-axis tick labels
    axF1.LineWidth = axLW;
    axF1.XGrid     = 'off';
    axF1.YGrid     = 'off';
    if isPub
        axF1.FontName = 'Arial';
        axF1.FontSize = fSz;
    end
    box(axF1, 'off');
    ylim(axF1, [min(ppmF1), max(ppmF1)]);
    % Clip X-axis (intensity) to 98th-percentile (same rationale as F2).
    xlim(axF1, [0, max(prctile(projF1, 98) * 1.4, eps)]);

    %% Title (on F2 projection panel)
    if ~isempty(opt.Title)
        title(axF2, opt.Title, 'FontSize', fSz);
    else
        autoT = sprintf('%s  %s / %s', nmrData.info.vendor, ...
            nmrData.params.nucleus, i_f1nucleus(nmrData));
        title(axF2, autoT, 'FontSize', fSz - 1);
    end

    %% Link axes for synchronized zoom/pan
    linkaxes([axC, axF2], 'x');   % F2 ppm axis
    linkaxes([axC, axF1], 'y');   % F1 ppm axis

    %% Interactive features
    % Only activated when visible (not for headless tests / batch)
    if opt.Interactive && strcmpi(opt.Visible, 'on')
        i_registerInteractivity(hFig, axC, axF2, axF1, ...
            ppmF2, ppmF1, Z, levPos, levNeg, colPos, colNeg, opt);
    end

    %% Outputs
    varargout{1} = axC;
    if nargout >= 2
        varargout{2} = hFig;
    end

    nmr.util.log.info('plotContour2D: F2=%d pts, F1=%d pts, base=%.3g, vendor=%s', ...
        numel(ppmF2), numel(ppmF1), opt.Base, nmrData.info.vendor);
end


% ======================================================================
%  Private helpers
% ======================================================================

function base = i_estimateBase(Z)
% Robust noise-floor estimator for 2D NMR contour base level.
%
% Strategy: median of all non-zero absolute values in Z.
%   - Non-zero filter removes exact-zero padding produced by digital
%     filters (JEOL / Bruker zero the spectrum outside the frequency
%     window).  Corner-MAD methods collapse to 0 in those regions.
%   - Median is unaffected by single dominant peaks (TMS / solvent):
%     they occupy only a tiny fraction of the matrix and cannot shift
%     the median when signal density < 50 %.
%   - For a noise-dominated FT matrix: median(|z|) ~= 0.6745*sigma_noise,
%     so  sigma_noise ~= median / 0.6745  (folded-normal identity).
%   - First contour at 8sigma sits well above baseline noise while
%     preserving genuine cross-peaks (typically 20-200 sigma in practice).
    Zabs = abs(Z(isfinite(Z(:))));
    if isempty(Zabs)
        base = eps;
        return;
    end
    Znz = Zabs(Zabs > 0);          % exclude exact-zero padding
    if isempty(Znz)
        base = eps;
        return;
    end
    % For |x| where x ~ N(0,sigma): median(|x|) = 0.6745*sigma
    sigmaRob = median(Znz) / 0.6745;
    base = 8 * sigmaRob;
    base = max(base, eps);
end


function [colPos, colNeg] = i_colorScheme(mode)
% Return RGB colours for positive and negative contours.
    switch mode
        case 'cbf'          % Okabe-Ito colour-blind-friendly palette
            colPos = [0.00  0.45  0.70];   % blue
            colNeg = [0.90  0.62  0.00];   % orange
        case 'publication'  % greyscale-safe
            colPos = [0.00  0.00  0.00];   % black
            colNeg = [0.40  0.40  0.40];   % grey
        otherwise           % standard (matplotlib-inspired blue/red)
            colPos = [0.12  0.47  0.71];
            colNeg = [0.84  0.15  0.16];
    end
end


function nuc = i_f1nucleus(nmrData)
% Extract F1 nucleus label from params.nucleus_f1, falling back to '?'.
    if isfield(nmrData, 'params') && isfield(nmrData.params, 'nucleus_f1')
        nuc = nmrData.params.nucleus_f1;
    else
        nuc = '?';
    end
end


function i_registerInteractivity(hFig, axC, axF2, axF1, ...
        ppmF2, ppmF1, Z, levPos, levNeg, colPos, colNeg, opt)
% Register crosshair and scroll-wheel callbacks on hFig.

    xl = axC.XLim;
    yl = axC.YLim;

    %% Crosshair lines in axC (initially at lower-left corner, invisible)
    hold(axC, 'on');
    hCurV = plot(axC, [xl(1) xl(1)], yl, ':', ...
        'Color', [0.5 0.5 0.5], 'LineWidth', 0.5, ...
        'HitTest', 'off', 'Tag', 'crosshair_v');
    hCurH = plot(axC, xl, [yl(1) yl(1)], ':', ...
        'Color', [0.5 0.5 0.5], 'LineWidth', 0.5, ...
        'HitTest', 'off', 'Tag', 'crosshair_h');
    hold(axC, 'off');

    %% Projection marker lines
    hold(axF2, 'on');
    hCurF2 = plot(axF2, [xl(1) xl(1)], axF2.YLim, ':', ...
        'Color', [0.5 0.5 0.5], 'LineWidth', 0.5, ...
        'HitTest', 'off', 'Tag', 'crosshair_f2');
    hold(axF2, 'off');

    hold(axF1, 'on');
    hCurF1 = plot(axF1, axF1.XLim, [yl(1) yl(1)], ':', ...
        'Color', [0.5 0.5 0.5], 'LineWidth', 0.5, ...
        'HitTest', 'off', 'Tag', 'crosshair_f1');
    hold(axF1, 'off');

    %% HUD text in axC
    hold(axC, 'on');
    hHUD = text(axC, xl(1), yl(1), '', ...
        'FontSize', 8, 'Color', [0.15 0.15 0.15], ...
        'BackgroundColor', [1 1 1 0.75], ...
        'HitTest', 'off', 'Clipping', 'on', ...
        'Tag', 'hud_text');
    hold(axC, 'off');

    %% Store state in figure AppData
    s.axC     = axC;
    s.axF2    = axF2;
    s.axF1    = axF1;
    s.hCurV   = hCurV;
    s.hCurH   = hCurH;
    s.hCurF2  = hCurF2;
    s.hCurF1  = hCurF1;
    s.hHUD    = hHUD;
    s.ppmF2   = ppmF2;
    s.ppmF1   = ppmF1;
    s.Z       = Z;
    s.levPos  = levPos;
    s.levNeg  = levNeg;
    s.colPos  = colPos;
    s.colNeg  = colNeg;
    s.showNeg = opt.ShowNeg;
    s.base    = opt.Base;
    s.factor  = opt.Factor;
    s.nLevels = opt.NLevels;
    s.isZoom  = false;
    s.isPan   = false;
    setappdata(hFig, 'plotContour2D', s);

    %% Register callbacks
    hFig.WindowButtonMotionFcn = @(src, ~) i_onMouseMove(src);
    hFig.WindowScrollWheelFcn  = @(src, evt) i_onScroll(src, evt);
    hFig.KeyPressFcn           = @(src, evt) i_onKeyPress(src, evt);

    %% Zoom / pan ActionPostCallback: recompute base from visible ROI
    %  Fires once per completed zoom/pan action (not continuously).
    hz = zoom(hFig);
    hz.ActionPostCallback = @(~, ~) i_onZoomComplete(hFig);
    hp = pan(hFig);
    hp.ActionPostCallback = @(~, ~) i_onZoomComplete(hFig);
end


function i_onMouseMove(hFig)
% Update crosshair position and HUD on mouse movement.
    s = getappdata(hFig, 'plotContour2D');
    if isempty(s) || ~isgraphics(s.axC, 'axes')
        return;
    end
    % Skip crosshair update when zoom or pan tool is active
    if s.isZoom || s.isPan
        return;
    end

    pt = s.axC.CurrentPoint;
    x  = pt(1, 1);
    y  = pt(1, 2);

    xl = s.axC.XLim;
    yl = s.axC.YLim;
    if x < min(xl) || x > max(xl) || y < min(yl) || y > max(yl)
        return;   % cursor outside contour axes -- skip
    end

    % Update crosshair in axC
    set(s.hCurV, 'XData', [x x],  'YData', yl);
    set(s.hCurH, 'XData', xl,     'YData', [y y]);

    % Update projection markers
    yl2 = s.axF2.YLim;
    set(s.hCurF2, 'XData', [x x], 'YData', yl2);
    xl1 = s.axF1.XLim;
    set(s.hCurF1, 'XData', xl1,   'YData', [y y]);

    % Update HUD (slight offset so it doesn't overlap the cursor)
    ppmRangeF2 = max(xl) - min(xl);
    hudX = x + 0.02 * ppmRangeF2;
    set(s.hHUD, 'Position', [hudX, y, 0], ...
        'String', sprintf('F2 %.3f  F1 %.3f ppm', x, y));

    drawnow limitrate;
end


function i_onScroll(hFig, evt)
% Adjust contour levels via Ctrl+Wheel (base) or Shift+Wheel (factor).
    s = getappdata(hFig, 'plotContour2D');
    if isempty(s) || ~isgraphics(s.axC, 'axes')
        return;
    end

    mod   = hFig.CurrentModifier;
    delta = evt.VerticalScrollCount;   % positive = scroll down

    if ismember('control', mod)
        % Ctrl + Wheel: raise/lower base level
        s.base = s.base * (1.15 ^ (-delta));
        s.base = max(s.base, eps);
    elseif ismember('shift', mod)
        % Shift + Wheel: tighten/loosen geometric factor
        s.factor = s.factor * (1.05 ^ (-delta));
        s.factor = max(s.factor, 1.01);
    else
        return;
    end

    % Recompute levels and redraw
    s.levPos = s.base * s.factor .^ (0 : s.nLevels - 1);
    s.levNeg = -fliplr(s.levPos);
    i_redrawContours(s);
    setappdata(hFig, 'plotContour2D', s);
end


function i_redrawContours(s)
% Delete existing contour objects in axC and redraw at updated levels.
    delete(findobj(s.axC, 'Type', 'contour'));

    hold(s.axC, 'on');
    contour(s.axC, s.ppmF2, s.ppmF1, s.Z', s.levPos, ...
        'LineColor', s.colPos, 'LineWidth', 0.5);
    if s.showNeg && any(s.Z(:) < 0)
        contour(s.axC, s.ppmF2, s.ppmF1, s.Z', s.levNeg, ...
            'LineColor', s.colNeg, 'LineWidth', 0.5, 'LineStyle', '--');
    end
    hold(s.axC, 'off');

    % Bring interactive overlays to front
    uistack(s.hCurV, 'top');
    uistack(s.hCurH, 'top');
    uistack(s.hHUD,  'top');
    drawnow limitrate;
end


function i_onKeyPress(hFig, evt)
% Toggle rubber-band zoom (Z), pan (P), or return to crosshair (Escape).
    s = getappdata(hFig, 'plotContour2D');
    if isempty(s), return; end

    switch lower(evt.Key)
        case 'z'
            if s.isZoom
                zoom(hFig, 'off');
                s.isZoom = false;
            else
                pan(hFig, 'off');
                zoom(hFig, 'on');
                s.isZoom = true;
                s.isPan  = false;
            end
            setappdata(hFig, 'plotContour2D', s);

        case 'p'
            if s.isPan
                pan(hFig, 'off');
                s.isPan = false;
            else
                zoom(hFig, 'off');
                pan(hFig, 'on');
                s.isPan  = true;
                s.isZoom = false;
            end
            setappdata(hFig, 'plotContour2D', s);

        case 'escape'
            zoom(hFig, 'off');
            pan(hFig, 'off');
            s.isZoom = false;
            s.isPan  = false;
            setappdata(hFig, 'plotContour2D', s);
    end
end


function i_onZoomComplete(hFig)
% Recompute contour base level from the currently visible ROI.
%
% Called by zoom/pan ActionPostCallback after each view change.
% Solves the "TMS problem" dynamically: once the user zooms past
% the solvent/TMS peak, the noise is re-estimated from the ROI and
% the contour levels are automatically adjusted to show weak cross-peaks.
    s = getappdata(hFig, 'plotContour2D');
    if isempty(s) || ~isgraphics(s.axC, 'axes')
        return;
    end

    xl = s.axC.XLim;   % F2 ppm range currently visible
    yl = s.axC.YLim;   % F1 ppm range currently visible

    % Find index range within current view (axes are descending)
    iF2 = s.ppmF2 >= min(xl) & s.ppmF2 <= max(xl);
    iF1 = s.ppmF1 >= min(yl) & s.ppmF1 <= max(yl);
    if sum(iF2) < 4 || sum(iF1) < 4
        return;   % too few points in view -- skip reestimation
    end

    Zsub    = s.Z(iF2, iF1);
    newBase = i_estimateBase(Zsub);
    if ~isfinite(newBase) || newBase <= 0
        return;
    end

    s.base   = newBase;
    s.levPos = s.base * s.factor .^ (0 : s.nLevels - 1);
    s.levNeg = -fliplr(s.levPos);
    i_redrawContours(s);
    setappdata(hFig, 'plotContour2D', s);
end
