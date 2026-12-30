function name = exportBaseName(nmrData, ext, when)
% nmr.app.exportBaseName  Build a default filename for export dialogs.
% Format: YYYYMMDD_<parentDir>_<scanDir>_<vendor>_<nucleus>_<bf>MHz.<ext>
if nargin < 3, when = datetime('now'); end
dateStr   = datestr(when, 'yyyymmdd'); %#ok<DATST>
src       = char(nmrData.info.source_path);
parts     = strsplit(src, {filesep, '/'});
parts     = parts(~cellfun(@isempty, parts));
if numel(parts) >= 2
    folderHint = strjoin(parts(end-1:end), '_');
elseif numel(parts) == 1
    folderHint = parts{1};
else
    folderHint = 'unknown';
end
folderHint = regexprep(folderHint, '[^a-zA-Z0-9_\-]', '_');
nucleus    = strrep(char(nmrData.params.nucleus), '/', '');
vendor     = lower(char(nmrData.info.vendor));
bfMHz      = round(nmrData.params.bf);
name = sprintf('%s_%s_%s_%s_%dMHz.%s', ...
    dateStr, folderHint, vendor, nucleus, bfMHz, ext);
end
