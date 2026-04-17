function nmrData = applyWindow(nmrData, type, varargin)
% nmr.processing.applyWindow - Apply apodization window to FID
%
% Usage:
%   nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.5);
%   nmrData = nmr.processing.applyWindow(nmrData, 'gm', 'lb', -1, 'gf', 5);
%   nmrData = nmr.processing.applyWindow(nmrData, 'sine');
%   nmrData = nmr.processing.applyWindow(nmrData, 'matched');
%   nmrData = nmr.processing.applyWindow(nmrData, 'matched', 't2star', 0.08);
%
% Type:
%   'em'    Exponential multiplication: w(t) = exp(-pi * lb * t)
%           lb (Hz): line broadening factor. Positive = broadening, negative = narrowing.
%   'gm'    Gaussian-Lorentzian: w(t) = exp(-pi*lb*t) * exp(-(pi*gf*t)^2)
%           lb (Hz): Lorentzian component (usually negative for line narrowing)
%           gf (Hz): Gaussian line width (half-width of the Gaussian envelope)
%   'sine'  Sine bell: w(n) = sin(pi * n / (N-1))  -- common in 2D NMR
%   'matched' Matched exponential filter: w(t) = exp(-t/tauEff)
%           tauEff (s) is derived from T2* and lbScale:
%           tauEff = t2star / lbScale, lb_equiv = lbScale / (pi * t2star)
%
% Options (Name-Value, type-specific):
%   For 'em':   'lb'  (numeric, 0.5) - line broadening in Hz
%   For 'gm':   'lb'  (numeric, 0)   - Lorentzian LB in Hz
%               'gf'  (numeric, 5.0) - Gaussian width in Hz
%   For 'matched': 't2star' (numeric, []) - explicit T2* (s), overrides peaks.fit_t2star
%                  'lbScale' (numeric, 1.0) - scale factor for equivalent lb
%                  'stat' ('median'|'mean', 'median') - reducer for peaks.fit_t2star
%
% Notes:
%   - Must be called BEFORE doFFT (proc.isFT must be false)
%   - Reads from proc.fid if present (e.g. after zeroFill), else from raw.fid
%   - Result written to proc.fid -- raw.fid is never modified
%   - Applies the same window to all columns (for 2D FID matrices)
%   - 'matched' requires either peaks.fit_t2star or explicit 't2star'
%
% See also: nmr.processing.zeroFill, nmr.processing.doFFT,
%           nmr.processing.applyPreset,
%           nmr.processing.optimizeMatchedLbScale

    if nmrData.proc.isFT
        error('nmr:processing:applyWindow:alreadyFT', ...
            'applyWindow must be called before doFFT (proc.isFT is true)');
    end

    % Select FID source
    if isfield(nmrData.proc, 'fid') && ~isempty(nmrData.proc.fid)
        fid = nmrData.proc.fid;
    else
        fid = nmrData.raw.fid;
    end

    N = size(fid, 1);

    % Build time axis (seconds).  raw.time may differ from actual size if
    % proc.fid was created by zeroFill; reconstruct from sw_hz in that case.
    t = nmrData.raw.time(:);
    if numel(t) ~= N
        t = (0:N-1)' / nmrData.params.sw_hz;
    end

    %% Build window vector
    switch lower(type)
        case 'em'
            p = inputParser;
            addParameter(p, 'lb', 0.5, @isnumeric);
            parse(p, varargin{:});
            lb = p.Results.lb;
            w  = exp(-pi .* lb .* t);
            opParams = struct('type', 'em', 'lb', lb);

        case 'gm'
            p = inputParser;
            addParameter(p, 'lb', 0,   @isnumeric);
            addParameter(p, 'gf', 5.0, @isnumeric);
            parse(p, varargin{:});
            lb = p.Results.lb;
            gf = p.Results.gf;
            % Gaussian-Lorentzian (matched filter for line narrowing):
            %   Lorentzian factor: exp(-pi*lb*t)  -- negative lb = line narrowing
            %   Gaussian factor:   exp(-(pi*gf*t)^2)
            w  = exp(-pi .* lb .* t) .* exp(-(pi .* gf .* t).^2);
            opParams = struct('type', 'gm', 'lb', lb, 'gf', gf);

        case 'sine'
            % Sine bell: starts and ends at 0, maximum at t = AQ/2
            w = sin(pi .* (0:N-1)' ./ max(N-1, 1));
            opParams = struct('type', 'sine');

        case 'matched'
            p = inputParser;
            addParameter(p, 't2star', [], @(x) isempty(x) || (isnumeric(x) && isscalar(x) && isfinite(x) && x > 0));
            addParameter(p, 'lbScale', 1.0, @(x) isnumeric(x) && isscalar(x) && isfinite(x) && x > 0);
            addParameter(p, 'stat', 'median', @(x) ischar(x) || isstring(x));
            parse(p, varargin{:});

            t2starIn = p.Results.t2star;
            lbScale = p.Results.lbScale;
            stat = lower(string(p.Results.stat));
            if ~ismember(stat, ["median", "mean"])
                error('nmr:processing:applyWindow:invalidMatchedStat', ...
                    'Unknown matched filter stat: ''%s''. Use ''median'' or ''mean''.', char(stat));
            end

            if ~isempty(t2starIn)
                tau = t2starIn;
                t2starSource = 'input';
                nUsed = 1;
            else
                if ~isfield(nmrData, 'peaks') || ~isfield(nmrData.peaks, 'fit_t2star') || isempty(nmrData.peaks.fit_t2star)
                    error('nmr:processing:applyWindow:noT2star', ...
                        ['Matched filter requires T2* estimate. Call fitPeaks first or provide ', ...
                        '''t2star'' Name-Value.']);
                end

                t2vals = nmrData.peaks.fit_t2star(:);
                t2vals = t2vals(isfinite(t2vals) & t2vals > 0);
                if isempty(t2vals)
                    error('nmr:processing:applyWindow:noT2star', ...
                        ['Matched filter requires finite positive T2*. Call fitPeaks first or provide ', ...
                        '''t2star'' Name-Value.']);
                end

                if stat == "median"
                    tau = median(t2vals);
                else
                    tau = mean(t2vals);
                end
                t2starSource = 'peaks.fit_t2star';
                nUsed = numel(t2vals);
            end

            lbEquiv = lbScale / (pi * tau);
            w = exp(-pi .* lbEquiv .* t);
            opParams = struct('type', 'matched', 't2star', tau, ...
                'lbScale', lbScale, 'lb_equiv_hz', lbEquiv, ...
                'stat', char(stat), 'source', t2starSource, ...
                'n_t2star_used', nUsed);

        otherwise
            error('nmr:processing:applyWindow:unknownType', ...
                'Unknown window type: ''%s''. Use ''em'', ''gm'', ''sine'', or ''matched''.', type);
    end

    %% Apply window (broadcast across columns for multi-column FIDs)
    nmrData.proc.fid = fid .* w;

    %% Append history
    entry.operation = 'applyWindow';
    entry.params    = opParams;
    entry.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS');
    if ~isfield(nmrData.proc, 'history') || isempty(nmrData.proc.history)
        nmrData.proc.history = entry;
    else
        nmrData.proc.history(end+1) = entry;
    end

    nmr.util.log.info('applyWindow: %s window applied (%d pts)', type, N);
end
