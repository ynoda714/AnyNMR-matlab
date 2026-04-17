function bValues = computeDosyB(nmrData)
% nmr.relax.computeDosyB  Compute b-factors from nmrData DOSY parameters (ADR-030)
%
%   bValues = nmr.relax.computeDosyB(nmrData)
%
% Computes the Stejskal-Tanner b-factor for each gradient step:
%
%   b(k) = (gamma * delta * g(k))^2 * (Delta - delta/3)
%
% where:
%   gamma : gyromagnetic ratio (rad/s/T) from params.nucleus via nucleusTable
%   delta : gradient pulse duration (s)  from params.dosy_delta
%   Delta : diffusion delay (s)          from params.dosy_Delta
%   g(k)  : gradient strength (T/m)     from raw.grad(k)
%
% Arguments:
%   nmrData : nmrData struct with fields:
%             .raw.grad         - [nGrad x 1] gradient strengths (T/m)
%             .params.dosy_delta - delta (s)
%             .params.dosy_Delta - Delta (s)
%             .params.nucleus    - nucleus string, e.g. '1H'
%
% Output:
%   bValues : [nGrad x 1] double - b-factors (s/m^2)
%
% Example:
%   nmrData = nmr.io.loadBruker('path/to/dosy_experiment');
%   b = nmr.relax.computeDosyB(nmrData);
%   result = nmr.relax.fitDOSY(b, real(nmrData.spec.data));
%
% See also: nmr.relax.fitDOSY, nmr.util.nucleusTable

% --- Validate required fields ---
if ~isfield(nmrData, 'raw') || ~isfield(nmrData.raw, 'grad') || isempty(nmrData.raw.grad)
    error('nmr:relax:computeDosyB:noGrad', ...
        'nmrData.raw.grad is missing or empty. Run DOSY-compatible parser first.');
end
if ~isfield(nmrData, 'params') || ~isfield(nmrData.params, 'dosy_delta')
    error('nmr:relax:computeDosyB:noDelta', ...
        'nmrData.params.dosy_delta is missing. Parser must set this field for DOSY data.');
end
if ~isfield(nmrData.params, 'dosy_Delta')
    error('nmr:relax:computeDosyB:noDeltaBig', ...
        'nmrData.params.dosy_Delta is missing. Parser must set this field for DOSY data.');
end

g     = nmrData.raw.grad(:);          % [nGrad x 1] T/m
delta = nmrData.params.dosy_delta;    % s
Delta = nmrData.params.dosy_Delta;    % s

% Retrieve gyromagnetic ratio from nucleus table
nucleus = nmrData.params.nucleus;
GAMMA_1H = 2.6752218744e8;   % rad/s/T (CODATA 2018)
if nmr.util.nucleusTable.isKnown(nucleus)
    tbl   = nmr.util.nucleusTable.get(nucleus);
    gamma = tbl.gamma_rel * GAMMA_1H;   % rad/s/T
else
    gamma = GAMMA_1H;   % fallback to 1H with warning
    nmr.util.log.warn('computeDosyB: nucleus ''%s'' not in table; using 1H gamma=%.4e.', ...
        nucleus, gamma);
end

% Stejskal-Tanner b-factor
bValues = (gamma .* delta .* g).^2 .* (Delta - delta/3);

nmr.util.log.debug('computeDosyB: nGrad=%d, delta=%.4g s, Delta=%.4g s, gamma=%.4e', ...
    numel(g), delta, Delta, gamma);
end
