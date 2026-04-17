function nmrData = setReference(nmrData, refPpm, varargin)
% nmr.processing.setReference - Calibrate the ppm axis by setting the chemical shift reference
%
% Usage:
%   nmrData = nmr.processing.setReference(nmrData, refPpm)
%   nmrData = nmr.processing.setReference(nmrData, refPpm, 'peakPpm', currentPpm)
%
% Inputs:
%   refPpm     - Target ppm value for the reference compound (e.g. 0.0 for TMS/DSS)
%
% Options (Name-Value):
%   'peakPpm'  (numeric scalar) - Current ppm position of the reference peak in the
%              spectrum. When provided, params.ref_ppm is adjusted so that the peak
%              at peakPpm is mapped to refPpm. When omitted, params.ref_ppm is set
%              to refPpm directly (absolute assignment).
%
% Notes:
%   - Non-destructive: spec.data and raw.fid are never modified
%   - Only params.ref_ppm and spec.ppm are updated via nmr.util.calcAxes
%   - Works regardless of proc.isFT state (ref_ppm applies after FFT when plotted)
%   - 'peakPpm' use case: "TMS peak is visible at 0.12 ppm; calibrate to 0.0 ppm"
%   - Processing history is appended to proc.history
%
% See also: nmr.processing.calibrateReference, nmr.util.calcAxes

    p = inputParser;
    addRequired(p,  'refPpm',  @(x) isnumeric(x) && isscalar(x));
    addParameter(p, 'peakPpm', [], @(x) isnumeric(x) && isscalar(x));
    parse(p, refPpm, varargin{:});

    peakPpm = p.Results.peakPpm;
    oldRef  = nmrData.params.ref_ppm;

    if isempty(peakPpm)
        % Absolute assignment: set ref_ppm directly
        nmrData.params.ref_ppm = refPpm;
    else
        % Relative calibration: shift axis so that peakPpm maps to refPpm
        % Derivation: new_ref = old_ref + (refPpm - peakPpm)
        %   ppm(hz) = hz/bf + ref_ppm
        %   At the reference peak: hz_peak/bf + old_ref = peakPpm
        %   After calibration:     hz_peak/bf + new_ref = refPpm
        %   Therefore:             new_ref = old_ref + (refPpm - peakPpm)
        nmrData.params.ref_ppm = oldRef + (refPpm - peakPpm);
    end

    % Recompute ppm and hz axes (non-destructive: spec.data is untouched)
    nmrData = nmr.util.calcAxes(nmrData);

    %% Append history
    entry.operation = 'setReference';
    entry.params    = struct('refPpm', refPpm, 'peakPpm', peakPpm, ...
                             'old_ref_ppm', oldRef, 'new_ref_ppm', nmrData.params.ref_ppm);
    entry.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS');
    if ~isfield(nmrData.proc, 'history') || isempty(nmrData.proc.history)
        nmrData.proc.history = entry;
    else
        nmrData.proc.history(end+1) = entry;
    end

    nmr.util.log.info('setReference: ref_ppm %.4f -> %.4f ppm', oldRef, nmrData.params.ref_ppm);
end
