function nmrData = zeroFill(nmrData, varargin)
% nmr.processing.zeroFill - Zero-fill FID to improve digital resolution
%
% Usage:
%   nmrData = nmr.processing.zeroFill(nmrData);              % 2x (next power of 2)
%   nmrData = nmr.processing.zeroFill(nmrData, 'factor', 4); % 4x zero fill
%   nmrData = nmr.processing.zeroFill(nmrData, 'npts', 16384); % explicit size
%
% Options (Name-Value):
%   'factor'  (numeric, 2) - multiply current FID size by this factor,
%             rounded up to the next power of 2
%   'npts'    (numeric, 0) - explicit final size in points (overrides factor)
%
% Notes:
%   - Must be called BEFORE doFFT (proc.isFT must be false)
%   - Reads from proc.fid if present (e.g. after applyWindow), else raw.fid
%   - Zero-padded result written to proc.fid -- raw.fid is never modified
%   - params.npts is NOT updated here; doFFT updates it from the actual FFT size
%
% See also: nmr.processing.applyWindow, nmr.processing.doFFT

    if nmrData.proc.isFT
        error('nmr:processing:zeroFill:alreadyFT', ...
            'zeroFill must be called before doFFT (proc.isFT is true)');
    end

    p = inputParser;
    addParameter(p, 'factor', 2, @(x) isnumeric(x) && x >= 1);
    addParameter(p, 'npts',   0, @(x) isnumeric(x) && x >= 0 && x == round(x));
    parse(p, varargin{:});
    factor   = p.Results.factor;
    npts_req = p.Results.npts;

    % Select FID source
    if isfield(nmrData.proc, 'fid') && ~isempty(nmrData.proc.fid)
        fid = nmrData.proc.fid;
    else
        fid = nmrData.raw.fid;
    end

    N     = size(fid, 1);
    nCols = size(fid, 2);

    if npts_req > 0
        N_new = npts_req;
    else
        % Round up to next power of 2 after scaling by factor
        N_new = 2^nextpow2(round(N * factor));
    end

    if N_new <= N
        nmr.util.log.warn('zeroFill: requested size %d <= current %d; skipping', N_new, N);
        return;
    end

    nmrData.proc.fid = [fid; zeros(N_new - N, nCols)];

    %% Append history
    entry.operation = 'zeroFill';
    entry.params    = struct('N_orig', N, 'N_new', N_new, 'factor_actual', N_new/N);
    entry.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS');
    if ~isfield(nmrData.proc, 'history') || isempty(nmrData.proc.history)
        nmrData.proc.history = entry;
    else
        nmrData.proc.history(end+1) = entry;
    end

    nmr.util.log.info('zeroFill: %d -> %d pts (x%.1f)', N, N_new, N_new/N);
end
