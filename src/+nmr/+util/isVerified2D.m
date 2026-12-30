function tf = isVerified2D(nmrData)
% nmr.util.isVerified2D - Check whether a 2D experiment type is verified in the
%                          compatibility matrix (all three vendors: Bruker/Varian/JEOL).
%
% Usage:
%   tf = nmr.util.isVerified2D(nmrData)
%
% Returns:
%   tf - true if nmrData is a 2D experiment with a fully-verified experiment type;
%        false otherwise.
%
% Fail-safe behaviour (returns false):
%   - nmrData.raw.dim ~= 2
%   - nmrData.info.experiment is undefined or empty
%   - experiment type is not in the verified list
%
% Verified experiment types (compatibility_matrix.md, all-vendor ✅ rows):
%   COSY family : cosy, cosyqf, gcosy
%   HSQC family : hsqc, hsqcetgp, ghsqc, dept-hsqc
%   HMBC family : hmbc, hmbcgplpndqf, ghmbc
%
% See also: docs/compatibility_matrix.md

    % --- Guard: must be 2D ---
    if ~isstruct(nmrData) || ~isfield(nmrData, 'raw') || ~isfield(nmrData.raw, 'dim')
        tf = false;
        return;
    end
    if nmrData.raw.dim ~= 2
        tf = false;
        return;
    end

    % --- Guard: experiment field must exist and be non-empty ---
    if ~isfield(nmrData, 'info') || ~isfield(nmrData.info, 'experiment')
        tf = false;
        return;
    end
    expRaw = nmrData.info.experiment;
    if isempty(expRaw)
        tf = false;
        return;
    end

    % --- Normalize: lowercase, trim whitespace ---
    expNorm = lower(strtrim(char(expRaw)));

    % --- Verified experiment type table ---
    % A fixed list used by the app (Auto Phase enablement). DQF-COSY is not in it:
    % it is not verified in docs/compatibility_matrix.md.
    verified = { ...
        'cosy',       'cosyqf',  'gcosy',                 ...  % COSY family
        'hsqc',       'hsqcetgp','ghsqc',   'dept-hsqc', ...  % HSQC family
        'hmbc',       'hmbcgplpndqf','ghmbc'              ...  % HMBC family
    };

    tf = any(strcmp(expNorm, verified));
end
