function nmrData = attachDosy(nmrData, result)
% nmr.relax.attachDosy  Attach DOSY fitting result to nmrData.dosy (ADR-030)
%
%   nmrData = nmr.relax.attachDosy(nmrData, result)
%
% Writes the output of nmr.relax.fitDOSY into nmrData.dosy and records
% the operation in nmrData.proc.history.
%
% Arguments:
%   nmrData : nmrData struct
%   result  : struct returned by nmr.relax.fitDOSY
%
% Output:
%   nmrData : nmrData struct with nmrData.dosy set to result
%
% Example:
%   b       = nmr.relax.computeDosyB(nmrData);
%   result  = nmr.relax.fitDOSY(b, real(nmrData.spec.data));
%   nmrData = nmr.relax.attachDosy(nmrData, result);
%
% See also: nmr.relax.fitDOSY, nmr.relax.computeDosyB

if ~isstruct(nmrData)
    error('nmr:relax:attachDosy:badInput', 'nmrData must be a struct.');
end
if ~isstruct(result) || ~isfield(result, 'D')
    error('nmr:relax:attachDosy:badResult', ...
        'result must be a struct from nmr.relax.fitDOSY (must contain field ''.D'').');
end

nmrData.dosy = result;

% Append to proc.history
entry.operation = 'attachDosy';
entry.params    = struct('method', result.method, ...
                         'nFitted', sum(result.signalMask), ...
                         'nConverged', sum(result.converged));
entry.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS'); %#ok<DATST,TNOW1>
if ~isfield(nmrData, 'proc') || ~isfield(nmrData.proc, 'history')
    nmrData.proc.history = entry;
else
    nmrData.proc.history(end+1) = entry;
end

nmr.util.log.info('attachDosy: DOSY result attached (%s, %d/%d points converged).', ...
    result.method, sum(result.converged), numel(result.D));
end
