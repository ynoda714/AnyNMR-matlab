function nmrData = attachRelax(nmrData, relaxResult)
% nmr.relax.attachRelax  Store fitRelaxation result in nmrData.relax (ADR-020)
%
%   nmrData = nmr.relax.attachRelax(nmrData, relaxResult)
%
% Appends the output struct of nmr.relax.fitRelaxation to the nmrData.relax array.
% Different experiment types (T1_IR, T1_SR, T2_CPMG, etc.) can be accumulated (struct array).
%
% Arguments:
%   nmrData     : nmrData struct
%   relaxResult : struct -- output of nmr.relax.fitRelaxation.
%                  Required fields: 'experiment', 'delays', 'fits'
%
% Output:
%   relaxResult is appended to the end of nmrData.relax.
%   If nmrData.relax is unset or empty, it is created (relax(1) = relaxResult).
%
% Examples:
%   % Store T1_IR fit result
%   r = nmr.relax.fitRelaxation(delays, intensities, 'T1_IR');
%   nmrData = nmr.relax.attachRelax(nmrData, r);
%
%   % Also add T2_CPMG (nmrData.relax(1) = T1, (2) = T2 as struct array)
%   r2 = nmr.relax.fitRelaxation(te, ints, 'T2_CPMG');
%   nmrData = nmr.relax.attachRelax(nmrData, r2);
%   fprintf('Experiments: %d\n', numel(nmrData.relax));
%
% See also: nmr.ml.attachMl, nmr.relax.fitRelaxation, ADR-020

    % --- Input validation ---
    if ~isstruct(nmrData)
        error('nmr:relax:attachRelax:invalidInput', ...
              'nmrData must be a struct.');
    end
    if ~isstruct(relaxResult)
        error('nmr:relax:attachRelax:invalidResult', ...
              'relaxResult must be a struct. Pass the output of fitRelaxation.');
    end

    % --- Validate required fields in fitRelaxation output ---
    requiredFields = {'experiment', 'delays', 'fits'};
    for k = 1 : numel(requiredFields)
        if ~isfield(relaxResult, requiredFields{k})
            error('nmr:relax:attachRelax:missingField', ...
                  ['relaxResult is missing required field "%s". ' ...
                   'Pass the output of nmr.relax.fitRelaxation.'], ...
                  requiredFields{k});
        end
    end

    % --- Append to nmrData.relax array ---
    if ~isfield(nmrData, 'relax') || isempty(nmrData.relax)
        nmrData.relax = relaxResult;
    else
        nmrData.relax(end + 1) = relaxResult;
    end

end
