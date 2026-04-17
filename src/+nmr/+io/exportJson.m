function exportJson(nmrData, filePath, varargin)
% nmr.io.exportJson  Export nmrData metadata to a JSON file.
%
%   nmr.io.exportJson(nmrData, filePath)
%   nmr.io.exportJson(nmrData, filePath, 'IncludeData', true)
%
%   By default the large binary arrays (raw.fid, spec.data, info.orig_header)
%   are excluded to keep the JSON file small and human-readable.
%
%   Name-Value options:
%     'IncludeData'  logical (default false)
%       When true, raw.fid (real part) and spec.data (real part) are
%       embedded as double arrays.  Complex values are written as real-only
%       (imaginary parts are discarded after processing).
%
%   Output fields (always):
%     params.*  – acquisition parameters
%     info.*    – file provenance (orig_header excluded by default)
%     proc.*    – processing flags and history
%     peaks.*   – peak list (if present)
%     quant.*   – quantitation results (if present)
%     spec.ppm  – ppm axis (if present; spec.data excluded by default)
%     spec.hz   – hz axis (if present)
%     generated_by, generated_at, format_version%     correlations.*  – 2D cross-peak data (ADR-023; if present and non-empty)%
%   Uses jsonencode + fwrite; requires MATLAB R2016b+.
%
% See also: nmr.io.exportJcampdx, nmr.io.exportNmrMl,
%           nmr.visualization.exportFigure

    %% ── Input parsing ────────────────────────────────────────────────────────
    p = inputParser;
    addParameter(p, 'IncludeData', false, @islogical);
    parse(p, varargin{:});
    includeData = p.Results.IncludeData;

    %% ── Build export struct ──────────────────────────────────────────────────
    s = struct();
    s.generated_by     = 'AnyNMR';
    s.generated_at     = datestr(now, 'yyyy-mm-ddTHH:MM:SS');
    s.format_version   = '1.0';

    % params
    if isfield(nmrData, 'params')
        s.params = nmrData.params;
    end

    % info (exclude orig_header by default – can be large)
    if isfield(nmrData, 'info')
        s.info = nmrData.info;
        if ~includeData && isfield(s.info, 'orig_header')
            s.info = rmfield(s.info, 'orig_header');
        end
    end

    % proc
    if isfield(nmrData, 'proc')
        s.proc = nmrData.proc;
    end

    % peaks (if present)
    if isfield(nmrData, 'peaks') && ~isempty(nmrData.peaks)
        s.peaks = nmrData.peaks;
    end

    % quant (if present)
    if isfield(nmrData, 'quant') && ~isempty(nmrData.quant)
        s.quant = nmrData.quant;
    end

    % correlations – 2D cross-peaks (ADR-023; present and non-empty only)
    if isfield(nmrData, 'correlations') && ~isempty(nmrData.correlations)
        s.correlations = nmrData.correlations;
    end

    % spec axes (always; spec.data optional)
    if isfield(nmrData, 'spec')
        if isfield(nmrData.spec, 'ppm') && ~isempty(nmrData.spec.ppm)
            s.spec.ppm = nmrData.spec.ppm;
        end
        if isfield(nmrData.spec, 'hz') && ~isempty(nmrData.spec.hz)
            s.spec.hz = nmrData.spec.hz;
        end
        if includeData && isfield(nmrData.spec, 'data') && ~isempty(nmrData.spec.data)
            s.spec.data = real(nmrData.spec.data);
        end
    end

    % raw.fid (optional; real part only)
    if includeData && isfield(nmrData, 'raw') && ...
            isfield(nmrData.raw, 'fid') && ~isempty(nmrData.raw.fid)
        s.raw_fid_real = real(nmrData.raw.fid);
    end

    %% ── Sanitise for jsonencode ──────────────────────────────────────────────
    % jsonencode handles struct, double, char, logical, cell natively.
    % Sanitise any remaining complex (take real), NaN/Inf → null (string).
    s = sanitiseForJson(s);

    %% ── Write file ───────────────────────────────────────────────────────────
    json = jsonencode(s);

    fh = fopen(filePath, 'w', 'n', 'UTF-8');
    if fh == -1
        error('nmr:io:exportJson:openFailed', 'Cannot create file: %s', filePath);
    end
    cu = onCleanup(@() fclose(fh));
    fwrite(fh, json, 'char');
    clear cu;

    nmr.util.log.info('exportJson: wrote %s (%d bytes)', filePath, length(json));
end


%% ── Local helpers ────────────────────────────────────────────────────────────

function s = sanitiseForJson(s)
%sanitiseForJson  Recursively clean a struct for safe jsonencode:
%  - complex → real part only
%  - Inf / -Inf → 1e308 / -1e308  (JSON has no Infinity literal)
%  - NaN       → 0                 (JSON has no NaN literal)
%  Handles scalar structs, struct arrays, and empty (0×0) struct arrays.
    if ~isstruct(s) || isempty(s)
        return;
    end
    if numel(s) > 1
        for i = 1:numel(s)
            s(i) = sanitiseForJson(s(i));
        end
        return;
    end
    fn = fieldnames(s);
    for k = 1:numel(fn)
        v = s.(fn{k});
        if isstruct(v)
            s.(fn{k}) = sanitiseForJson(v);
        elseif isnumeric(v)
            if ~isreal(v)
                v = real(v);
            end
            v(isinf(v) & v > 0)  =  1e308;
            v(isinf(v) & v < 0)  = -1e308;
            v(isnan(v))           = 0;
            s.(fn{k}) = v;
        elseif iscell(v)
            s.(fn{k}) = sanitiseCell(v);
        end
    end
end

function c = sanitiseCell(c)
%sanitiseCell  Sanitise a cell array element-by-element.
    for k = 1:numel(c)
        if isstruct(c{k})
            c{k} = sanitiseForJson(c{k});
        elseif isnumeric(c{k})
            v = c{k};
            if ~isreal(v), v = real(v); end
            v(isinf(v) & v > 0) =  1e308;
            v(isinf(v) & v < 0) = -1e308;
            v(isnan(v))          = 0;
            c{k} = v;
        end
    end
end
