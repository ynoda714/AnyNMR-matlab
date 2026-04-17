function nmrData = editHsqcWithDept(nmrData, deptResult, varargin)
% nmr.processing.editHsqcWithDept - Assign multiplicity to HSQC correlations using DEPT result
%
% Matches each HSQC cross-peak (correlations.ppm_f1 = 13C ppm) to the
% corresponding DEPT classification result and stores the CH/CH2/CH3/unknown
% multiplicity in nmrData.correlations(k).multiplicity.
%
% Usage:
%   nmrData = nmr.processing.editHsqcWithDept(nmrData, deptResult);
%   nmrData = nmr.processing.editHsqcWithDept(nmrData, deptResult, 'PpmTol', 0.15);
%
% Inputs:
%   nmrData    - nmrData struct with nmrData.correlations (from detectCorrelations)
%   deptResult - struct array returned by classifyDeptMultiplicity
%                Fields: .ppm (13C ppm), .multiplicity ('CH'/'CH2'/'CH3'/'unknown')
%
% Options (Name-Value):
%   'PpmTol'  (double > 0, default 0.1)
%             Maximum 13C ppm difference to count as a match.
%             When multiple DEPT peaks lie within the tolerance, the closest
%             one is selected.
%
% Output:
%   nmrData.correlations(k).multiplicity - set for matched peaks:
%       'CH' | 'CH2' | 'CH3' | 'unknown'
%       Peaks with no matching DEPT entry receive multiplicity = ''.
%
% Notes:
%   - Requires nmrData.correlations to be present (non-empty struct array)
%   - ppm_f1 of each correlation is used as the 13C reference (HSQC F1 = 13C)
%   - deptResult can be empty ([]), in which case all multiplicities are set to ''
%   - Non-HSQC correlations (e.g., COSY) are preserved without multiplicity changes
%   - See also: nmr.processing.detectCorrelations, nmr.processing.classifyDeptMultiplicity
%   - ADR-023 rev.2 B 計画の実装
%
% See also: nmr.processing.detectCorrelations,
%           nmr.processing.classifyDeptMultiplicity

    %% ---- Validate inputs ----
    if ~isfield(nmrData, 'correlations') || isempty(nmrData.correlations)
        error('nmr:processing:editHsqcWithDept:noCorrelations', ...
            'nmrData.correlations is empty or missing. Run detectCorrelations first.');
    end
    if ~isstruct(nmrData.correlations)
        error('nmr:processing:editHsqcWithDept:invalidCorrelations', ...
            'nmrData.correlations must be a struct array.');
    end
    if ~isstruct(deptResult) && ~isempty(deptResult)
        error('nmr:processing:editHsqcWithDept:invalidDeptResult', ...
            'deptResult must be a struct array (output of classifyDeptMultiplicity) or empty [].');
    end
    if isstruct(deptResult) && ~isempty(deptResult)
        if ~isfield(deptResult, 'ppm') || ~isfield(deptResult, 'multiplicity')
            error('nmr:processing:editHsqcWithDept:missingDeptFields', ...
                'deptResult must have both ''ppm'' and ''multiplicity'' fields.');
        end
    end

    %% ---- Options ----
    p = inputParser;
    addParameter(p, 'PpmTol', 0.1, ...
        @(x) isnumeric(x) && isscalar(x) && x > 0);
    parse(p, varargin{:});
    ppmTol = p.Results.PpmTol;

    %% ---- Build DEPT ppm lookup ----
    corrList = nmrData.correlations;
    nCorr    = numel(corrList);

    if isempty(deptResult)
        deptPpm  = zeros(0, 1);
        deptMult = {};
    else
        deptPpm  = [deptResult.ppm]';
        deptMult = {deptResult.multiplicity}';
    end

    %% ---- Match and assign ----
    nMatched = 0;
    for k = 1:nCorr
        % Skip non-HSQC correlations; their existing fields are left untouched
        if isfield(corrList(k), 'type') && ~strcmp(corrList(k).type, 'HSQC')
            continue
        end
        if ~isfield(corrList(k), 'ppm_f1')
            continue
        end
        ppmC = corrList(k).ppm_f1;   % 13C ppm of this correlation

        if isempty(deptPpm)
            corrList(k).multiplicity = '';
            continue
        end

        [minDist, minIdx] = min(abs(deptPpm - ppmC));
        if minDist <= ppmTol
            corrList(k).multiplicity = deptMult{minIdx};
            nMatched = nMatched + 1;
        else
            corrList(k).multiplicity = '';
        end
    end

    nmrData.correlations = corrList;

    %% ---- History ----
    entry.operation = 'editHsqcWithDept';
    entry.params    = struct('PpmTol', ppmTol, 'nCorr', nCorr, 'nMatched', nMatched);
    entry.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS'); %#ok<TNOW1,DATST>
    if isfield(nmrData.proc, 'history') && ~isempty(nmrData.proc.history)
        nmrData.proc.history(end+1) = entry;
    else
        nmrData.proc.history = entry;
    end

    nmr.util.log.info( ...
        'editHsqcWithDept: %d/%d correlations matched (PpmTol=%.2f ppm)', ...
        nMatched, nCorr, ppmTol);
end
