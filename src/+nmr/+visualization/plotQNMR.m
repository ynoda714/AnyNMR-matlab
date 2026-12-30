function fig = plotQNMR(nmrData, varargin)
% nmr.visualization.plotQNMR  Draw qNMR integration validation figure
%
%   fig = nmr.visualization.plotQNMR(nmrData)
%   fig = nmr.visualization.plotQNMR(nmrData, Name, Value)
%
% Preconditions:
%   - nmrData.proc.isFT == true
%   - nmrData.quant.regions must exist (integrate already run)
%
% Name-Value options:
%   'Visible'    ('on'|'off', default 'on')      - figure visibility
%   'Title'      (char, default '')               - figure title
%   'ShowIntCurve' (logical, default true)        - show integration curve
%   'ShowStatus'   (logical, default true)        - show traffic-light indicator
%
% Display contents:
%   - 1D spectrum (real part)
%   - Semi-transparent fill over integration ROIs
%   - Integration curve (cumulative integral per region)
%   - Region labels (ppm, nH, integral value)
%   - Traffic-light indicator from validateQuant result (top-left)
%
% Examples:
%   fig = nmr.visualization.plotQNMR(nmrData, 'Title', 'Rutin qNMR');
%
% See also: nmr.processing.quantify, nmr.visualization.exportFigure

    % --- Precondition checks ---
    if ~nmrData.proc.isFT
        error('nmr:visualization:plotQNMR:notFT', ...
              'proc.isFT = false. Run doFFT first.');
    end
    if ~isfield(nmrData, 'quant') || ~isfield(nmrData.quant, 'regions') ...
            || isempty(nmrData.quant.regions)
        error('nmr:visualization:plotQNMR:noRegions', ...
              'nmrData.quant.regions is not set. Run integrate first.');
    end

    % --- Option parsing ---
    p = inputParser();
    p.addParameter('Visible',      'on',  @(x) ismember(x, {'on','off'}));
    p.addParameter('Title',        '',    @ischar);
    p.addParameter('ShowIntCurve', true,  @(x) islogical(x) && isscalar(x));
    p.addParameter('ShowStatus',   true,  @(x) islogical(x) && isscalar(x));
    p.parse(varargin{:});

    visible       = p.Results.Visible;
    titleStr      = p.Results.Title;
    showIntCurve  = p.Results.ShowIntCurve;
    showStatus    = p.Results.ShowStatus;

    ppm     = nmrData.spec.ppm(:);
    spec    = real(nmrData.spec.data(:));
    regions = nmrData.quant.regions;
    nReg    = numel(regions);

    % --- Color palette (cycled per region) ---
    palette = [0.2 0.6 1.0;   % blue
               1.0 0.5 0.1;   % orange
               0.2 0.8 0.3;   % green
               0.8 0.2 0.8;   % purple
               0.9 0.8 0.1;   % yellow
               0.9 0.3 0.3];  % red
    nColors = size(palette, 1);

    % --- Create Figure / Axes ---
    if showIntCurve
        fig = figure('Visible', visible, 'Position', [100 100 900 500]);
        ax  = axes(fig, 'Position', [0.08 0.15 0.88 0.68]);
    else
        fig = figure('Visible', visible, 'Position', [100 100 900 420]);
        ax  = axes(fig, 'Position', [0.08 0.12 0.88 0.76]);
    end

    % --- Draw spectrum ---
    hold(ax, 'on');
    plot(ax, ppm, spec, 'Color', [0.15 0.15 0.15], 'LineWidth', 0.8);

    specMax = max(abs(spec));
    if specMax == 0, specMax = 1; end

    % --- Axis for integration curve (right axis) ---
    if showIntCurve
        ax2 = axes(fig, 'Position', ax.Position, ...
                   'Color', 'none', 'XTick', [], 'YTick', []);
        ax2.XDir = 'reverse';
        ax2.YAxisLocation = 'right';
        ax2.YColor = [0.5 0.5 0.5];
        hold(ax2, 'on');
        linkaxes([ax, ax2], 'x');
    end

    % --- Draw each region ---
    for k = 1:nReg
        reg = regions(k);
        c   = palette(mod(k-1, nColors) + 1, :);

        p1 = max(reg.ppm_start, reg.ppm_end);
        p2 = min(reg.ppm_start, reg.ppm_end);

        mask    = (ppm <= p1) & (ppm >= p2);
        ppmSeg  = ppm(mask);
        specSeg = spec(mask);

        if ~any(mask), continue; end

        % Hatching (semi-transparent fill)
        fillX = [ppmSeg(:); flip(ppmSeg(:))];
        fillY = [specSeg(:); zeros(sum(mask), 1)];
        hPatch = fill(ax, fillX, fillY, c, 'FaceAlpha', 0.25, 'EdgeColor', 'none');
        set(hPatch, 'DisplayName', reg.label);

        % Vertical boundary lines for region
        plot(ax, [p1 p1], [0 specMax * 0.95], '--', 'Color', c * 0.7, 'LineWidth', 0.6);
        plot(ax, [p2 p2], [0 specMax * 0.95], '--', 'Color', c * 0.7, 'LineWidth', 0.6);

        % Label (top of region centre)
        ppmMid = (p1 + p2) / 2;
        labelStr = sprintf('%s\n%.3f-%.3f ppm\nnH=%d, I=%.2e', ...
                           reg.label, p1, p2, reg.nH, reg.integral);
        text(ax, ppmMid, specMax * 1.02, labelStr, ...
             'HorizontalAlignment', 'center', 'FontSize', 7, ...
             'Color', c * 0.7, 'Interpreter', 'none');

        % Integration curve (cumulative trapezoidal rule)
        if showIntCurve
            cumInt = cumtrapz(ppmSeg, specSeg);
            % ppm is descending, so trapz returns negative values -> negate for positive curve
            cumInt = -cumInt;  % negate to get positive area
            cumInt = cumInt - cumInt(1);  % zero at left edge
            plot(ax2, ppmSeg, cumInt, '-', 'Color', c, 'LineWidth', 1.2);
        end
    end

    % --- Axis settings ---
    ax.XDir = 'reverse';
    xlabel(ax, 'Chemical Shift (ppm)');
    ylabel(ax, 'Intensity (a.u.)');
    if ~isempty(titleStr)
        title(ax, titleStr, 'FontSize', 11);
    else
        title(ax, 'qNMR Spectral Integration', 'FontSize', 11);
    end
    xlim(ax, [min(ppm) max(ppm)]);
    box(ax, 'on');

    if showIntCurve
        ylabel(ax2, 'Integral (a.u.)', 'FontSize', 8);
    end

    % --- Traffic-light indicator ---
    if showStatus && isfield(nmrData.quant, 'validation')
        val    = nmrData.quant.validation;
        status = val.status;

        switch status
            case 'safe'
                color     = [0.1 0.75 0.2];
                statusStr = 'SAFE';
            case 'warning'
                color     = [0.9 0.7 0.0];
                statusStr = 'WARNING';
            case 'critical'
                color     = [0.85 0.15 0.1];
                statusStr = 'CRITICAL';
            otherwise
                color     = [0.5 0.5 0.5];
                statusStr = 'UNCHECKED';
        end

        % Annotation box (figure coordinate system)
        annotation(fig, 'rectangle', [0.08 0.87 0.18 0.07], ...
                   'FaceColor', color, 'FaceAlpha', 0.75, 'EdgeColor', 'none');
        annotation(fig, 'textbox', [0.08 0.87 0.18 0.07], ...
                   'String', sprintf('  %s', statusStr), ...
                   'FontSize', 9, 'FontWeight', 'bold', ...
                   'Color', 'white', 'EdgeColor', 'none', ...
                   'VerticalAlignment', 'middle');

        % Append each message as text at the bottom of the figure
        if isfield(val, 'messages') && ~isempty(val.messages)
            msgs = val.messages;
            msgStr = strjoin(msgs, ' | ');
            annotation(fig, 'textbox', [0.08 0.01 0.88 0.06], ...
                       'String', msgStr, 'FontSize', 6.5, ...
                       'EdgeColor', [0.7 0.7 0.7], 'BackgroundColor', [0.97 0.97 0.97], ...
                       'Interpreter', 'none', 'VerticalAlignment', 'middle');
        end
    end

    hold(ax, 'off');
    if showIntCurve
        hold(ax2, 'off');
    end
end
