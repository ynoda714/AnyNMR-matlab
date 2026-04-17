function fig = plotRelaxation(result, varargin)
% nmr.relax.plotRelaxation  Plot relaxation fitting results
%
%   fig = nmr.relax.plotRelaxation(result)
%   fig = nmr.relax.plotRelaxation(result, Name, Value)
%
% Arguments:
%   result : output struct from nmr.relax.fitRelaxation
%
% Name-Value options:
%   'RegionIdx'  integer >= 1 (default: 1) -- region index to plot
%   'Parent'     axes handle  -- draw into existing axes (omit to create new figure)
%   'Visible'    'on'(default) | 'off' -- figure visibility
%
% Output:
%   fig : figure handle (parent figure when Parent is specified)
%
% Examples:
%   result = nmr.relax.fitRelaxation(delays, y, 'T1_IR');
%   fig = nmr.relax.plotRelaxation(result);
%
%   % Arrange multiple regions in subplots
%   fig = figure('Visible', 'off');
%   for k = 1:result.nRegions
%       ax = subplot(1, result.nRegions, k);
%       nmr.relax.plotRelaxation(result, 'RegionIdx', k, 'Parent', ax);
%   end
%
% See also: nmr.relax.fitRelaxation, nmr.relax.attachRelax

    % --- Argument parser ---
    p = inputParser;
    p.FunctionName = 'nmr.relax.plotRelaxation';
    p.addRequired('result',    @(x) isstruct(x) && isfield(x, 'fits'));
    p.addParameter('RegionIdx', 1,    @(x) isnumeric(x) && isscalar(x) && x >= 1);
    p.addParameter('Parent',   [],    @(x) isempty(x) || isa(x, 'matlab.graphics.axis.Axes'));
    p.addParameter('Visible',  'on',  @(x) ismember(lower(char(x)), {'on','off'}));
    p.parse(result, varargin{:});

    regionIdx = p.Results.RegionIdx;
    axParent  = p.Results.Parent;
    visible   = p.Results.Visible;

    % --- Validate region index ---
    if regionIdx > result.nRegions
        error('nmr:relax:plotRelaxation:invalidRegionIdx', ...
            'RegionIdx (%d) exceeds nRegions (%d).', regionIdx, result.nRegions);
    end

    ft = result.fits(regionIdx);

    % --- Get or create axes ---
    if isempty(axParent)
        fig = figure('Visible', visible);
        ax  = axes(fig);                            %#ok<LAXES>
    else
        ax  = axParent;
        fig = ax.Parent;
        while ~isa(fig, 'matlab.ui.Figure')
            fig = fig.Parent;
        end
    end

    % --- Draw fit curve on dense x grid ---
    delays     = result.delays;
    xMin       = min(delays);
    xMax       = max(delays);
    xFit       = linspace(xMin, xMax, 400)';

    yFit = i_evalModel(result.model, ft, xFit, result.experiment);

    % Plot
    hold(ax, 'on');
    plot(ax, delays,      ft.intensities_obs, 'o', ...
             'MarkerSize', 6, 'MarkerFaceColor', [0.2 0.5 0.9], ...
             'MarkerEdgeColor', [0.1 0.3 0.7], 'DisplayName', 'Observed');

    if strcmp(result.experiment, 'T2_biexp') && ft.converged && ~isnan(ft.T2b)
        % Plot individual components as dashed lines
        yComp1 = ft.M0 .* exp(-xFit ./ ft.T_value);
        yComp2 = ft.A2 .* exp(-xFit ./ ft.T2b);
        plot(ax, xFit, yComp1, '--', 'LineWidth', 1.2, ...
                 'Color', [0.1 0.7 0.3], ...
                 'DisplayName', sprintf('Component a (T2a=%.4g s)', ft.T_value));
        plot(ax, xFit, yComp2, '--', 'LineWidth', 1.2, ...
                 'Color', [0.8 0.5 0.0], ...
                 'DisplayName', sprintf('Component b (T2b=%.4g s)', ft.T2b));
        plot(ax, xFit, yFit, '-', 'LineWidth', 1.8, ...
                 'Color', [0.85 0.2 0.1], 'DisplayName', 'Sum');
    else
        plot(ax, xFit, yFit, '-', 'LineWidth', 1.8, ...
                 'Color', [0.85 0.2 0.1], 'DisplayName', 'Fit');
    end
    hold(ax, 'off');

    % Labels and title
    xlabel(ax, 'Delay (s)');
    ylabel(ax, 'Intensity (arb.)');

    tName = i_tParamName(result.experiment);
    if ft.converged && ~isnan(ft.T_value)
        if strcmp(result.experiment, 'T2_biexp')
            titleStr = sprintf('T2 biexp  Region %d: T2a=%.4g s (%.0f%%), T2b=%.4g s (%.0f%%)', ...
                regionIdx, ft.T_value, ft.fractions(1)*100, ft.T2b, ft.fractions(2)*100);
        else
            titleStr = sprintf('%s  Region %d: %s = %.4g s  (95%% CI: %.4g-%.4g)', ...
                result.experiment, regionIdx, tName, ft.T_value, ft.T_ci(1), ft.T_ci(2));
        end
    else
        titleStr = sprintf('%s  Region %d: fit failed', result.experiment, regionIdx);
    end
    title(ax, titleStr, 'Interpreter', 'none');
    legend(ax, 'Location', 'best');
    box(ax, 'on');
end

% =============================================================================
% Local functions
% =============================================================================

function yFit = i_evalModel(modelStr, ft, x, experiment) %#ok<INUSL>
% Evaluate model string (retrieve M0/T1/T2/c from ft)
    M0 = ft.M0;
    switch experiment
        case 'T1_IR'
            c  = ft.c;
            T1 = ft.T_value;
            yFit = M0 .* (1 - c .* exp(-x ./ T1));
        case 'T1_SR'
            T1   = ft.T_value;
            yFit = M0 .* (1 - exp(-x ./ T1));
        case 'T2_CPMG'
            T2   = ft.T_value;
            yFit = M0 .* exp(-x ./ T2);
        case 'T2_biexp'
            T2a  = ft.T_value;
            T2b  = ft.T2b;
            A2   = ft.A2;
            yFit = M0 .* exp(-x ./ T2a) + A2 .* exp(-x ./ T2b);
        otherwise
            yFit = nan(size(x));
    end
end

function name = i_tParamName(experiment)
    switch experiment
        case {'T1_IR', 'T1_SR'}; name = 'T1';
        case 'T2_CPMG';          name = 'T2';
        otherwise;               name = 'T';
    end
end
