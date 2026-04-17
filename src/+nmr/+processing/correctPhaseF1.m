function nmrData = correctPhaseF1(nmrData, ph0, ph1, varargin)
% nmr.processing.correctPhaseF1 - Apply F1 phase correction to a 2D spectrum
%
% Usage:
%   nmrData = nmr.processing.correctPhaseF1(nmrData, ph0, ph1);
%   nmrData = nmr.processing.correctPhaseF1(nmrData, ph0, ph1, 'pivot', 0.5);
%
% Inputs:
%   ph0   - Zero-order F1 phase correction (degrees)
%   ph1   - First-order F1 phase correction (degrees, total across F1 spectrum)
%
% Options (Name-Value):
%   'pivot'  (numeric in [0,1], default 0.5)
%            Pivot point for ph1 as a fraction of the F1 spectrum width.
%            0   = F1 left edge (index 1, highest F1 ppm / downfield)
%            0.5 = F1 center (default; extends ADR-012 convention to F1, ADR-024)
%            1   = F1 right edge (lowest F1 ppm / upfield)
%            Phase formula: phi(k) = (ph0 + ph1*(k/nF1 - pivot)) * pi/180
%
% Notes:
%   - Requires proc.isFT = true
%   - spec.data must be (nF2 x nF1); applies phase along F1 (column direction)
%   - Phase is broadcast: (nF2 x nF1) .* (1 x nF1) applies uniformly to all F2 rows
%   - Accumulates into proc.ph0_f1 and proc.ph1_f1 (lazy-initialized to 0, ADR-024)
%   - Sets proc.isPhasedF1 = true
%
% See also: nmr.processing.correctPhase, nmr.processing.autoPhaseF1

    if ~nmrData.proc.isFT
        error('nmr:processing:correctPhaseF1:notFT', ...
            'correctPhaseF1 requires proc.isFT = true. Call doFFT2D first.');
    end

    p = inputParser;
    addParameter(p, 'pivot', 0.5, @(x) isnumeric(x) && x >= 0 && x <= 1);
    parse(p, varargin{:});
    pivot = p.Results.pivot;

    nF1  = size(nmrData.spec.data, 2);
    k    = 0:nF1-1;   % row vector (1 x nF1)

    % Phase vector (radians): 1 x nF1 row vector
    % Broadcast applies the same F1 phase ramp to every F2 row
    phi = (ph0 + ph1 .* (k/nF1 - pivot)) .* (pi/180);

    nmrData.spec.data = nmrData.spec.data .* exp(1i .* phi);

    % Lazy-initialize and accumulate F1 phase parameters (ADR-024)
    if ~isfield(nmrData.proc, 'ph0_f1'), nmrData.proc.ph0_f1 = 0; end
    if ~isfield(nmrData.proc, 'ph1_f1'), nmrData.proc.ph1_f1 = 0; end
    nmrData.proc.ph0_f1    = nmrData.proc.ph0_f1 + ph0;
    nmrData.proc.ph1_f1    = nmrData.proc.ph1_f1 + ph1;
    nmrData.proc.isPhasedF1 = true;

    %% Append history
    entry.operation = 'correctPhaseF1';
    entry.params    = struct('ph0_f1', ph0, 'ph1_f1', ph1, 'pivot', pivot);
    entry.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS');
    if ~isfield(nmrData.proc, 'history') || isempty(nmrData.proc.history)
        nmrData.proc.history = entry;
    else
        nmrData.proc.history(end+1) = entry;
    end

    nmr.util.log.info('correctPhaseF1: ph0_f1=%.2fdeg, ph1_f1=%.2fdeg, pivot=%.2f', ph0, ph1, pivot);
end
