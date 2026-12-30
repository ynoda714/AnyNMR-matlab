function nmrData = calibrateReference(nmrData, varargin)
% nmr.processing.calibrateReference - Auto-calibrate ppm axis using solvent residual peak
%
% Applies CAL-01: corrects the JEOL (and any vendor) ppm axis when the carrier
% frequency is used as the origin instead of TMS/DSS.  Finds the tallest peak
% near the expected solvent residual signal and calls setReference to align it.
%
% Usage:
%   nmrData = nmr.processing.calibrateReference(nmrData)
%   nmrData = nmr.processing.calibrateReference(nmrData, 'solvent', 'DMSO-d6')
%   nmrData = nmr.processing.calibrateReference(nmrData, 'windowPpm', 1.5)
%
% Options (Name-Value):
%   'solvent'   (char) - Solvent name. If omitted, taken from nmrData.params.solvent.
%                        Recognised: 'DMSO-d6','CDCl3','D2O','MeOD','Acetone-d6',
%                        'Benzene-d6','CD2Cl2','CD3CN','Pyridine-d5','THF-d8'
%   'windowPpm' (double) - Half-width of search window around expected peak (ppm).
%                          Default: 1.5 for 1H, 4.0 for 13C.
%   'axis'      (char)  - For 2D: 'F2' (default), 'F1', or 'both'.
%
% Notes:
%   - Requires proc.isFT = true (FFT must have been applied).
%   - Only params.ref_ppm (and ref_ppm_f1 for 2D) are modified; spec.data is untouched.
%   - For 2D 'both', F2 is calibrated first, then F1. spec.data is F2 x F1;
%     each axis is searched on the projection onto that axis.
%   - Processing history is appended.
%
% See also: nmr.processing.setReference

    p = inputParser;
    addParameter(p, 'solvent',   '',  @(x) ischar(x) || isstring(x));
    addParameter(p, 'windowPpm', [], @(x) isempty(x) || (isnumeric(x) && isscalar(x) && x > 0));
    addParameter(p, 'axis',      'F2', @(x) ischar(x) || isstring(x));
    parse(p, varargin{:});

    solvent   = char(p.Results.solvent);
    windowPpm = p.Results.windowPpm;
    axisTarget = upper(char(p.Results.axis));

    if ~nmrData.proc.isFT
        error('nmr:processing:calibrateReference:notFT', ...
            'calibrateReference requires the spectrum to be Fourier-transformed first.');
    end

    % --- Resolve solvent ---
    if isempty(solvent)
        if isfield(nmrData.params, 'solvent') && ~isempty(nmrData.params.solvent)
            solvent = char(nmrData.params.solvent);
        else
            error('nmr:processing:calibrateReference:noSolvent', ...
                'Solvent not specified and not found in nmrData.params.solvent.');
        end
    end

    % --- Solvent reference table ---
    % Format: containers.Map  solventKey -> struct(H1, C13)
    % H1, C13: expected ppm of residual solvent peak (NaN = not available).
    refTable = buildSolventTable();

    solventKey = normalizeSolventName(solvent);
    if ~isKey(refTable, solventKey)
        warning('nmr:processing:calibrateReference:unknownSolvent', ...
            'Unknown solvent ''%s''; calibration skipped.', solvent);
        return;
    end
    solventRef = refTable(solventKey);

    % --- Calibrate F2 (or 1D) axis ---
    doF2 = strcmp(axisTarget, 'F2') || strcmp(axisTarget, 'BOTH') || ...
           (nmrData.raw.dim == 1);

    if doF2
        nucleus = nmrData.params.nucleus;
        expectedPpm = getSolventPpm(solventRef, nucleus);
        if ~isnan(expectedPpm)
            win = windowPpm;
            if isempty(win)
                win = defaultWindow(nucleus);
            end
            nmrData = calibrateAxis1D(nmrData, expectedPpm, win, 'F2', solvent);
        else
            nmr.util.log.warn( ...
                'calibrateReference: no reference ppm for nucleus %s in solvent %s; F2 skipped', ...
                nucleus, solvent);
        end
    end

    % --- Calibrate F1 axis (2D only) ---
    doF1 = (nmrData.raw.dim == 2) && ...
           (strcmp(axisTarget, 'F1') || strcmp(axisTarget, 'BOTH'));

    if doF1
        if ~isfield(nmrData.params, 'nucleus_f1')
            nmr.util.log.warn('calibrateReference: nucleus_f1 not found; F1 skipped');
        else
            nucleus1 = nmrData.params.nucleus_f1;
            expectedPpm1 = getSolventPpm(solventRef, nucleus1);
            if ~isnan(expectedPpm1)
                win1 = windowPpm;
                if isempty(win1)
                    win1 = defaultWindow(nucleus1);
                end
                nmrData = calibrateAxis1D(nmrData, expectedPpm1, win1, 'F1', solvent);
            else
                nmr.util.log.warn( ...
                    'calibrateReference: no reference ppm for F1 nucleus %s in solvent %s; F1 skipped', ...
                    nucleus1, solvent);
            end
        end
    end
end

%% ====================================================================
%  calibrateAxis1D - Find peak near expectedPpm and call setReference
%  ====================================================================
function nmrData = calibrateAxis1D(nmrData, expectedPpm, windowHz, axisLabel, solvent)
    % Get spectrum and ppm axis for the target dimension
    if strcmp(axisLabel, 'F1')
        % F1: project onto F1 (spec.data is F2 x F1)
        if ~isfield(nmrData.spec, 'data') || isempty(nmrData.spec.data)
            nmr.util.log.warn('calibrateReference: F1 calibration skipped (spec.data empty)');
            return;
        end
        ppmVec  = nmrData.spec.ppm_f1(:);
        specVec = real(sum(nmrData.spec.data, 1)).';  % sum over F2 rows
    else
        % F2 or 1D
        if ~isfield(nmrData.spec, 'ppm') || isempty(nmrData.spec.ppm)
            nmr.util.log.warn('calibrateReference: F2/1D calibration skipped (spec.ppm empty)');
            return;
        end
        ppmVec  = nmrData.spec.ppm(:);
        if ndims(nmrData.spec.data) == 2 && nmrData.raw.dim == 2
            specVec = real(sum(nmrData.spec.data, 2));  % project F1
        else
            specVec = real(nmrData.spec.data(:));
        end
    end

    % Search window
    inWindow = ppmVec >= (expectedPpm - windowHz) & ppmVec <= (expectedPpm + windowHz);
    if sum(inWindow) == 0
        nmr.util.log.warn( ...
            'calibrateReference: %s window [%.2f, %.2f] ppm outside spectrum range [%.2f, %.2f]; skipped', ...
            axisLabel, expectedPpm - windowHz, expectedPpm + windowHz, ...
            min(ppmVec), max(ppmVec));
        return;
    end

    windowSpec = specVec(inWindow);
    windowPpm  = ppmVec(inWindow);

    [~, idx] = max(windowSpec);
    foundPpm = windowPpm(idx);

    nmr.util.log.info( ...
        'calibrateReference (%s, %s): solvent peak at %.4f ppm -> calibrate to %.4f ppm', ...
        axisLabel, solvent, foundPpm, expectedPpm);

    if strcmp(axisLabel, 'F1')
        nmrData.params.ref_ppm_f1 = nmrData.params.ref_ppm_f1 + (expectedPpm - foundPpm);
        nmrData = nmr.util.calcAxes(nmrData);

        entry.operation = 'calibrateReference';
        entry.params    = struct('axis', 'F1', 'solvent', solvent, ...
                                 'foundPpm', foundPpm, 'targetPpm', expectedPpm);
        entry.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS');
        nmrData = appendHistory(nmrData, entry);
    else
        nmrData = nmr.processing.setReference(nmrData, expectedPpm, 'peakPpm', foundPpm);
    end
end

%% ====================================================================
%  buildSolventTable - Return containers.Map of solvent reference ppms
%  ====================================================================
function tbl = buildSolventTable()
% Residual solvent peaks (Fulmer et al., Organometallics 2010 and standard references).
% 1H: residual proton of deuterated solvent (or internal TMS/DSS reference surrogate).
% 13C: central line of deuterated solvent multiplet.
    tbl = containers.Map('KeyType', 'char', 'ValueType', 'any');
    tbl('dmso')        = struct('H1',  2.50, 'C13', 39.52);
    tbl('dmso-d6')     = struct('H1',  2.50, 'C13', 39.52);
    tbl('cdcl3')       = struct('H1',  7.26, 'C13', 77.16);
    tbl('d2o')         = struct('H1',  4.79, 'C13', NaN);
    tbl('meod')        = struct('H1',  3.31, 'C13', 49.00);
    tbl('cd3od')       = struct('H1',  3.31, 'C13', 49.00);
    tbl('methanol-d4') = struct('H1',  3.31, 'C13', 49.00);
    tbl('acetone')     = struct('H1',  2.05, 'C13', 29.84);
    tbl('acetone-d6')  = struct('H1',  2.05, 'C13', 29.84);
    tbl('benzene')     = struct('H1',  7.16, 'C13', 128.06);
    tbl('benzene-d6')  = struct('H1',  7.16, 'C13', 128.06);
    tbl('cd2cl2')      = struct('H1',  5.32, 'C13', 53.84);
    tbl('dcm-d2')      = struct('H1',  5.32, 'C13', 53.84);
    tbl('cd3cn')       = struct('H1',  1.94, 'C13', 1.32);
    tbl('acetonitrile-d3') = struct('H1', 1.94, 'C13', 1.32);
    tbl('pyridine-d5') = struct('H1',  8.74, 'C13', 149.90);
    tbl('thf-d8')      = struct('H1',  3.58, 'C13', 67.57);
    tbl('toluene-d8')  = struct('H1',  2.09, 'C13', 20.43);
end

%% ====================================================================
%  normalizeSolventName - Lowercase, strip spaces/hyphens for lookup
%  ====================================================================
function key = normalizeSolventName(solvent)
    key = lower(strtrim(char(solvent)));
    % Map common synonyms
    synonyms = {'spin off', 'none', '', 'unknown'};
    if any(strcmp(key, synonyms))
        key = '';
        return;
    end
end

%% ====================================================================
%  getSolventPpm - Get expected ppm for a given nucleus
%  ====================================================================
function ppm = getSolventPpm(solventRef, nucleus)
    nucleus = upper(strtrim(char(nucleus)));
    if strcmp(nucleus, '1H') || strcmp(nucleus, 'H1')
        ppm = solventRef.H1;
    elseif strcmp(nucleus, '13C') || strcmp(nucleus, 'C13')
        ppm = solventRef.C13;
    else
        ppm = NaN;  % unsupported nucleus
    end
end

%% ====================================================================
%  defaultWindow - Half-width of search window in ppm by nucleus
%  ====================================================================
function w = defaultWindow(nucleus)
    nucleus = upper(strtrim(char(nucleus)));
    if strcmp(nucleus, '13C') || strcmp(nucleus, 'C13')
        w = 4.0;   % 13C multiplets are broader
    else
        w = 1.5;   % 1H (default)
    end
end

%% ====================================================================
%  appendHistory - Append entry to proc.history
%  ====================================================================
function nmrData = appendHistory(nmrData, entry)
    if ~isfield(nmrData.proc, 'history') || isempty(nmrData.proc.history)
        nmrData.proc.history = entry;
    else
        nmrData.proc.history(end+1) = entry;
    end
end
