function outPath = exportFigure(figOrAx, outPath, varargin)
% nmr.visualization.exportFigure  Export a figure or axes to a file
%
% Usage:
%   outPath = nmr.visualization.exportFigure(figOrAx, outPath)
%   outPath = nmr.visualization.exportFigure(figOrAx, outPath, 'Format', 'pdf')
%   outPath = nmr.visualization.exportFigure(figOrAx, outPath, 'DPI', 600)
%   outPath = nmr.visualization.exportFigure(figOrAx, outPath, 'Style', 'publication')
%
% Inputs:
%   figOrAx - figure or axes handle
%   outPath - output file path (with or without extension)
%
% Name-Value Options:
%   'Format' - 'png'|'pdf'|'csv'; default inferred from outPath extension,
%              fallback 'png'
%   'DPI'    - dots per inch for raster formats; default 300
%              Ignored for 'pdf' (always vector)
%   'Style'  - 'default'|'publication'; 'publication' enforces Arial 10pt /
%              contour 0.5pt / projection 1.0pt / axes 1.5pt / grid off
%              on all axes in the figure before export. Default 'default'.
%
% For CSV format: exports every line object of one axes as columns
% [ppm, intensity_1, intensity_2, ...]; ppm is taken from the first line
% drawn. When figOrAx is a figure, the first axes with lines is used.
%
% Returns:
%   outPath - actual file path written (with correct extension appended if needed)
%
% See also: nmr.visualization.plotSpectrum1D, nmr.visualization.plotContour2D

    if nargin < 2 || isempty(outPath)
        error('nmr:visualization:exportFigure:noPath', ...
            'outPath must be specified.');
    end
    if ~isgraphics(figOrAx)
        error('nmr:visualization:exportFigure:badHandle', ...
            'figOrAx must be a valid graphics handle.');
    end

    p = inputParser;
    addParameter(p, 'Format', '', @(x) (ischar(x) || isstring(x)) && ismember(lower(char(x)), {'', 'png', 'pdf', 'csv'}));
    addParameter(p, 'DPI',    300, @(x) isnumeric(x) && isscalar(x) && x > 0);
    addParameter(p, 'Style',  'default', @(x) ismember(lower(x), {'default','publication'}));
    parse(p, varargin{:});

    fmt   = lower(p.Results.Format);
    dpi   = p.Results.DPI;
    isPub = strcmp(lower(p.Results.Style), 'publication');

    %% Infer format from extension if not explicitly specified
    if isempty(fmt)
        [~, ~, ext] = fileparts(outPath);
        switch lower(ext)
            case '.pdf',  fmt = 'pdf';
            case '.csv',  fmt = 'csv';
            otherwise,    fmt = 'png';  % default
        end
    end

    %% Ensure outPath has the correct extension
    [dir_, base, ext] = fileparts(outPath);
    if ~strcmpi(ext, ['.' fmt])
        outPath = fullfile(dir_, [base '.' fmt]);
    end

    %% Create output directory if needed
    outDir = fileparts(outPath);
    if ~isempty(outDir) && ~isfolder(outDir)
        mkdir(outDir);
    end

    %% Resolve figure handle
    if strcmp(get(figOrAx, 'Type'), 'axes')
        fig = ancestor(figOrAx, 'figure');
        ax  = figOrAx;
    else
        fig = figOrAx;
        % find first axes that has line children
        allAx   = findall(fig, 'Type', 'axes');
        ax      = [];
        for k = 1:numel(allAx)
            if ~isempty(findall(allAx(k), 'Type', 'line'))
                ax = allAx(k);
                break;
            end
        end
        if isempty(ax) && ~isempty(allAx)
            ax = allAx(1);
        end
    end

    %% Apply publication style before export (non-destructive for CSV)
    if isPub && ~strcmp(fmt, 'csv')
        i_applyPublicationStyle(fig);
    end

    %% Export
    switch fmt
        case 'png'
            exportgraphics(fig, outPath, 'Resolution', dpi);
            nmr.util.log.info('exportFigure: saved PNG -> %s (DPI=%d)', outPath, dpi);

        case 'pdf'
            exportgraphics(fig, outPath, 'ContentType', 'vector');
            nmr.util.log.info('exportFigure: saved PDF -> %s', outPath);

        case 'csv'
            if isempty(ax)
                error('nmr:visualization:exportFigure:noAxes', ...
                    'No axes found in figure for CSV export.');
            end
            lines = findall(ax, 'Type', 'line');
            if isempty(lines)
                error('nmr:visualization:exportFigure:noLines', ...
                    'No line objects found in axes for CSV export.');
            end
            % Export all line traces: columns = [ppm, intensity_1, intensity_2, ...]
            nLines = numel(lines);
            xData  = double(lines(end).XData(:));   % ppm axis from first line (all share same x)
            T      = xData;
            header = 'ppm';
            for k = nLines:-1:1   % lines are stored newest-first in MATLAB
                T      = [T, double(lines(k).YData(:))]; %#ok<AGROW>
                header = [header, ',intensity_' num2str(nLines - k + 1)]; %#ok<AGROW>
            end
            fid_ = fopen(outPath, 'w');
            if fid_ < 0
                error('nmr:visualization:exportFigure:fileOpen', ...
                    'Cannot open file for writing: %s', outPath);
            end
            fprintf(fid_, '%s\n', header);
            fclose(fid_);
            writematrix(T, outPath, 'WriteMode', 'append');
            nmr.util.log.info('exportFigure: saved CSV -> %s (%d traces)', outPath, nLines);
    end
end


% ======================================================================
%  Private helpers
% ======================================================================

function i_applyPublicationStyle(fig)
% Apply Arial 10pt / contour 0.5pt / projection 1.0pt / axes 1.5pt / grid off
% to all axes in the figure, suitable for publication-quality export.
%
% Line classification (by Tag set in plotContour2D / plotSpectrum1D):
%   Contour lines are drawn by MATLAB contour -> have no custom Tag.
%   Projection lines have no Tag either (plain plot lines).
%   We use a simpler heuristic: set all Axes LineWidth=1.5 and all
%   existing Line objects to 1.0 pt (projection / spectrum scale).
%   Contour children are patch/line objects inside a hggroup -- we set
%   those to 0.5 pt separately.

    allAx = findall(fig, 'Type', 'axes');
    for k = 1:numel(allAx)
        ax = allAx(k);
        ax.FontName  = 'Arial';
        ax.FontSize  = 10;
        ax.LineWidth = 1.5;
        ax.XGrid     = 'off';
        ax.YGrid     = 'off';

        % Direct Line children (projection spectra, 1D spectra)
        lines = findall(ax, 'Type', 'line', '-depth', 1);
        for j = 1:numel(lines)
            lines(j).LineWidth = 1.0;
        end

        % Contour hggroup children (depth > 1 under axes)
        contourLines = findall(ax, 'Type', 'line', '-depth', 2);
        contourLines = setdiff(contourLines, lines);
        for j = 1:numel(contourLines)
            contourLines(j).LineWidth = 0.5;
        end
    end

    % Title / label text: font already set via axes FontName/FontSize
    allTxt = findall(fig, 'Type', 'text');
    for k = 1:numel(allTxt)
        allTxt(k).FontName = 'Arial';
        allTxt(k).FontSize = 10;
    end
end
