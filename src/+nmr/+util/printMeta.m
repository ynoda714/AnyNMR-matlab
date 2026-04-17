function printMeta(nmrData)
% nmr.util.printMeta  Print nmrData metadata summary to console
%
% Equivalent to nmrglue's print_header(). Call immediately after loading
% to get a quick overview of vendor, nucleus, frequency, solvent, number
% of points, sweep width, dimensionality, and processing state.
%
% Usage:
%   nmr.util.printMeta(nmrData)
%
% Output fields:
%   Vendor / Dimension / Source / Nucleus / BF / SW / Npts / Solvent (optional)
%   For 2D data, F1 parameters are also printed.
%   Processing state: FT / Phased / SNR (only when proc.snr is set)
%
% I/O:
%   Input:  nmrData - valid nmrData struct
%   Output: none (console output only). No return value.
%
% See also: nmr.visualization.plotSpectrum1D, nmr.visualization.plotFid

narginchk(1, 1);

SEP  = '-------------------------------------';
SEP2 = '=====================================';

nmr.util.log.print(SEP2);
nmr.util.log.print('  NMR Metadata');
nmr.util.log.print(SEP2);

% --- Basic info ---
vendor = i_getStr(nmrData, 'info', 'vendor', '(unknown)');
dim    = i_getNum(nmrData, 'raw',  'dim',    1);

nmr.util.log.print('  %-10s: %s', 'Vendor',    vendor);
nmr.util.log.print('  %-10s: %dD', 'Dimension', dim);

% Source path (truncate to last 60 chars if long)
src = i_getStr(nmrData, 'info', 'source_path', '');
if ~isempty(src)
    if numel(src) > 60
        src = ['...' src(end-56:end)];
    end
    nmr.util.log.print('  %-10s: %s', 'Source', src);
end

% --- F2 spectrum parameters ---
nmr.util.log.print(SEP);
nucleus = i_getStr(nmrData, 'params', 'nucleus', '(-)');
bf      = i_getNum(nmrData, 'params', 'bf',       NaN);
sw_hz   = i_getNum(nmrData, 'params', 'sw_hz',    NaN);
npts    = i_getNum(nmrData, 'params', 'npts',     NaN);

nmr.util.log.print('  %-10s: %s', 'Nucleus', nucleus);
if ~isnan(bf)
    nmr.util.log.print('  %-10s: %.2f MHz', 'BF', bf);
end
if ~isnan(sw_hz)
    if ~isnan(bf) && bf > 0
        sw_ppm = sw_hz / bf;
        nmr.util.log.print('  %-10s: %.2f Hz  (%.2f ppm)', 'SW', sw_hz, sw_ppm);
    else
        nmr.util.log.print('  %-10s: %.2f Hz', 'SW', sw_hz);
    end
end
if ~isnan(npts)
    nmr.util.log.print('  %-10s: %d', 'Npts', npts);
end

% Solvent (optional)
solvent = i_getStr(nmrData, 'params', 'solvent', '');
if ~isempty(solvent)
    nmr.util.log.print('  %-10s: %s', 'Solvent', solvent);
end

% --- 2D: F1 parameters ---
if dim == 2
    nucleus_f1 = i_getStr(nmrData, 'params', 'nucleus_f1', '(-)');
    bf_f1      = i_getNum(nmrData, 'params', 'bf_f1',       NaN);
    sw_hz_f1   = i_getNum(nmrData, 'params', 'sw_hz_f1',    NaN);
    npts_f1    = i_getNum(nmrData, 'params', 'npts_f1',     NaN);

    nmr.util.log.print(SEP);
    nmr.util.log.print('  [F1]');
    nmr.util.log.print('  %-10s: %s', 'Nucleus', nucleus_f1);
    if ~isnan(bf_f1)
        nmr.util.log.print('  %-10s: %.2f MHz', 'BF', bf_f1);
    end
    if ~isnan(sw_hz_f1)
        if ~isnan(bf_f1) && bf_f1 > 0
            sw_ppm_f1 = sw_hz_f1 / bf_f1;
            nmr.util.log.print('  %-10s: %.2f Hz  (%.2f ppm)', 'SW', sw_hz_f1, sw_ppm_f1);
        else
            nmr.util.log.print('  %-10s: %.2f Hz', 'SW', sw_hz_f1);
        end
    end
    if ~isnan(npts_f1)
        nmr.util.log.print('  %-10s: %d', 'Npts', npts_f1);
    end
end

% --- Processing state ---
nmr.util.log.print(SEP);
isFT     = i_getBool(nmrData, 'proc', 'isFT',     false);
isPhased = i_getBool(nmrData, 'proc', 'isPhased',  false);

nmr.util.log.print('  %-10s: %s', 'FT',     i_yesno(isFT));
nmr.util.log.print('  %-10s: %s', 'Phased', i_yesno(isPhased));

% SNR (only after estimateSNR)
if isfield(nmrData, 'proc') && isfield(nmrData.proc, 'snr') ...
        && isnumeric(nmrData.proc.snr) && ~isnan(nmrData.proc.snr)
    nmr.util.log.print('  %-10s: %.1f', 'SNR', nmrData.proc.snr);
end

nmr.util.log.print(SEP2);

end

% -----------------------------------------------------------------------
% Local helper functions
% -----------------------------------------------------------------------
function v = i_getStr(nmrData, level1, field, default)
% Safely get a string field
    if isfield(nmrData, level1) && isfield(nmrData.(level1), field)
        raw = nmrData.(level1).(field);
        if ischar(raw) || isstring(raw)
            v = char(raw);
        else
            v = default;
        end
    else
        v = default;
    end
end

function v = i_getNum(nmrData, level1, field, default)
% Safely get a numeric field
    if isfield(nmrData, level1) && isfield(nmrData.(level1), field)
        raw = nmrData.(level1).(field);
        if isnumeric(raw) && isscalar(raw)
            v = raw;
        else
            v = default;
        end
    else
        v = default;
    end
end

function v = i_getBool(nmrData, level1, field, default)
% Safely get a logical field
    if isfield(nmrData, level1) && isfield(nmrData.(level1), field)
        raw = nmrData.(level1).(field);
        if islogical(raw) || isnumeric(raw)
            v = logical(raw);
        else
            v = default;
        end
    else
        v = default;
    end
end

function s = i_yesno(tf)
    if tf; s = 'yes'; else; s = 'no'; end
end
