function nmrData = loadVarian(dataPath)
% nmr.io.loadVarian - Load Varian/Agilent NMR data from .fid folder
%
% Usage:
%   nmrData = nmr.io.loadVarian('path/to/sample.fid');
%
% Input:
%   dataPath - Path to .fid folder containing 'fid' and 'procpar'
%
% Output:
%   nmrData - Standard nmrData structure (see docs/function_reference.md)
%
% See also: nmr.io.loadBruker, nmr.io.loadJeol, nmr.io.loadJcampDx,
%           nmr.io.loadNmrMl, nmr.io.validateNmrData

    dataPath = char(dataPath);

    % --- Validate input folder ---
    if ~isfolder(dataPath)
        error('nmr:io:loadVarian:notFound', 'Folder not found: %s', dataPath);
    end

    fidFile     = fullfile(dataPath, 'fid');
    procparFile = fullfile(dataPath, 'procpar');

    if ~isfile(fidFile)
        error('nmr:io:loadVarian:noFid', 'fid file not found in: %s', dataPath);
    end
    if ~isfile(procparFile)
        error('nmr:io:loadVarian:noProcpar', 'procpar file not found in: %s', dataPath);
    end

    % --- Parse procpar ---
    params = parseProcpar(procparFile);
    requireParameters(params, {'sfrq', 'sw', 'np', 'tn', 'at'}, procparFile);
    nmr.util.log.debug('procpar parsed: sfrq=%.6f MHz, sw=%.2f Hz, np=%d, tn=%s', ...
        params.sfrq, params.sw, params.np, params.tn);

    % --- Read fid binary ---
    [fidData, fileHeader] = readFidBinary(fidFile);
    nmr.util.log.debug('FID binary: nblocks=%d, ntraces=%d, np=%d, ebytes=%d, dtype=%s', ...
        fileHeader.nblocks, fileHeader.ntraces, fileHeader.np, fileHeader.ebytes, fileHeader.dtype);

    % --- Build nmrData structure ---
    nComplexPts = params.np / 2;

    % --- Detect DOSY array experiment (must precede 2D detection) ---
    % Varian DOSY: procpar 'array' contains 'gzlvl1'.
    % Each block in the fid corresponds to one gradient level.
    isDOSY = isVarianDOSY(params);
    if isDOSY
        nmr.util.log.debug('Varian DOSY detected: array=%s, nblocks=%d', ...
            params.array, fileHeader.nblocks);
    end

    % --- Detect 2D (P11: fix dead-code in is2D condition) ---
    % True 2D requires: ni > 1 (independent t1 increments) AND sw1 present.
    % nblocks > 1 alone only indicates averaging or array experiments (1D).
    % DOSY experiments (isDOSY=true) are excluded from 2D spectral classification.
    ni = 1;
    if isfield(params, 'ni') && params.ni > 1
        ni = params.ni;
    end
    sw1_present = isfield(params, 'sw1') && params.sw1 > 0;
    is2D = (ni > 1) && sw1_present && ~isDOSY;

    % Sparse (non-uniform) sampling has no reconstruction here, so stop.
    if is2D && ((isfield(params, 'sampling') && strcmpi(params.sampling, 'sparse')) || ...
                (isfield(params, 'SPARSE') && strcmpi(params.SPARSE, 'y')))
        error('nmr:io:loadVarian:unsupportedNus', ...
            'Non-uniformly sampled (NUS) 2D data are not supported: %s', dataPath);
    end

    % Warn explicitly when nblocks > 1 but not classified as 2D or DOSY.
    if ~is2D && ~isDOSY && fileHeader.nblocks > 1
        nmr.util.log.warn( ...
            'Varian: nblocks=%d but ni=%d (no 2D indicator); treating as 1D averaging/array experiment.', ...
            fileHeader.nblocks, ni);
    end

    % For averaging/array experiments (1D, nblocks > 1): sum blocks into a
    % single FID column. Signal averaging returns the sum-of-accumulations
    % FID; array experiments keep consistent 1D nmrData shape.
    % DOSY experiments: keep all blocks as separate columns (do NOT sum).
    if ~is2D && ~isDOSY && fileHeader.nblocks > 1
        fidData = sum(fidData, 2);   % (nComplexPts x 1)
        nmr.util.log.info( ...
            'Varian: %d blocks summed into 1D FID (averaging/array experiment).', ...
            fileHeader.nblocks);
    end

    % raw
    nmrData.raw.fid     = fidData;      % (nComplexPts x nblocks) for 2D/DOSY, (nComplexPts x 1) for 1D
    nmrData.raw.dim     = 1 + (is2D || isDOSY);  % 2 for 2D or DOSY, 1 for 1D
    nmrData.raw.time    = linspace(0, params.at, nComplexPts)';
    nmrData.raw.nblocks = fileHeader.nblocks;
    nmrData.raw.ntraces = fileHeader.ntraces;

    % spec (empty until processing)
    nmrData.spec = struct();

    % params (F2)
    nmrData.params.bf      = params.sfrq;
    nmrData.params.sw_hz   = params.sw;
    nmrData.params.npts    = nComplexPts;
    nmrData.params.nucleus = normalizeNucleus(params.tn);
    nmrData.params.at      = params.at;

    % ppm referencing: Varian 'reffrq' stores the TMS reference frequency (MHz).
    % Carrier offset = (sfrq - reffrq) / sfrq * 1e6 ppm.
    % Guard: only apply when reffrq is present, positive, and within 1% of sfrq
    % (same nucleus check; cross-nucleus difference would exceed 1%).
    if isfield(params, 'reffrq') && params.reffrq > 0 && ...
            abs(params.sfrq - params.reffrq) / params.sfrq < 0.01
        nmrData.params.ref_ppm = (params.sfrq - params.reffrq) / params.sfrq * 1e6;
    else
        nmrData.params.ref_ppm = 0;
    end

    if isfield(params, 'solvent')
        nmrData.params.solvent = params.solvent;
    end
    if isfield(params, 'temp')
        tempVal = params.temp;
        % P07: guard against double degC->K conversion.
        % Prefer explicit tempunits field; fall back to heuristic (>=200 -> already K).
        if isfield(params, 'tempunits') && strcmpi(params.tempunits, 'K')
            nmrData.params.temp = tempVal;
            nmr.util.log.debug('Varian temp: %.1f K (tempunits=K, no conversion)', tempVal);
        elseif tempVal >= 200
            nmrData.params.temp = tempVal;
            nmr.util.log.warn('Varian temp: %.1f >= 200, assumed already K (no deg C->K conversion)', tempVal);
        else
            nmrData.params.temp = tempVal + 273.15;  % degC -> K
            nmr.util.log.debug('Varian temp: %.1f deg C -> %.1f K', tempVal, nmrData.params.temp);
        end
    end
    % D-3 Phase 1 (ADR-014): store repetition delay d1, excitation pulse width pw, and flip angle
    if isfield(params, 'd1')
        nmrData.params.d1 = params.d1;  % s
    end
    if isfield(params, 'pw')
        nmrData.params.pw = params.pw;  % us
    end
    if isfield(params, 'pw') && isfield(params, 'pw90') && params.pw90 > 0
        nmrData.params.flip_angle = params.pw / params.pw90 * 90;  % deg
    end

    % params.*_f1 (F1) -- only populated for 2D
    if is2D
        nblocks = fileHeader.nblocks;

        % Phase mode: phaseMode=2 (States) -> nblocks = 2*ni; phaseMode=1 (QF) -> nblocks=ni
        phaseVals = [];
        if isfield(params, 'phase')
            phaseVals = params.phase;
        end
        if numel(phaseVals) >= 2 && phaseVals(2) == 2
            fnmode = 'States';
            ni_f1  = nblocks / 2;
        else
            fnmode = 'QF';
            ni_f1  = nblocks;
        end

        % Determine F1 nucleus and carrier frequency.
        % For most Varian 2D heteronuclear experiments:
        %   1H-13C HSQC: F1=C13 via dn / dfrq
        %   1H-15N HSQC: F1=N15 via dn2 / dfrq2  (dn=C13 is decoupler only)
        %
        % Detect 15N indirect channel: dn2='N15' AND dfrq2/sfrq within 15N
        % gyromagnetic-ratio range (10.1365/267.522 ≈ 0.1013, ±5% tolerance).
        f1Nucleus = '';
        f1Freq    = params.sfrq;  % default (homonuclear)
        is15N_f1  = false;
        if isfield(params, 'dn2') && (ischar(params.dn2) || isstring(params.dn2)) && ~isempty(params.dn2) && ...
                isfield(params, 'dfrq2') && params.dfrq2 > 0 && params.sfrq > 0
            ratio = params.dfrq2 / params.sfrq;
            if ratio > 0.096 && ratio < 0.107
                is15N_f1 = true;
            end
        end

        if is15N_f1
            f1Nucleus = normalizeNucleus(params.dn2);
            f1Freq    = params.dfrq2;
        else
            if isfield(params, 'dn')
                f1Nucleus = normalizeNucleus(params.dn);
            end
            if isfield(params, 'dfrq') && params.dfrq > 0
                f1Freq = params.dfrq;
            end
        end
        if isempty(f1Nucleus)
            f1Nucleus = nmrData.params.nucleus;
        end

        sw1Hz = params.sw1;
        atF1  = ni_f1 / sw1Hz;

        nmrData.params.bf_f1      = f1Freq;
        nmrData.params.sw_hz_f1   = sw1Hz;
        nmrData.params.npts_f1    = nblocks;   % total increments (including hypercomplex)
        nmrData.params.ni_f1      = ni_f1;     % unique t1 increments
        nmrData.params.nucleus_f1 = f1Nucleus;
        nmrData.params.fnmode_f1  = fnmode;

        % F1 ppm referencing (analogous to F2 ref_ppm):
        %   'reffrq1' stores TMS reference frequency for F1 (MHz).
        %   ref_ppm_f1 = (f1Freq - reffrq1) / f1Freq * 1e6
        %   Guard: within 1% of f1Freq (covers all realistic nuclei up to ~10000 ppm).
        refKey1 = 'reffrq1';
        if is15N_f1 && isfield(params, 'reffrq2') && params.reffrq2 > 0 && ...
                abs(f1Freq - params.reffrq2) / f1Freq < 0.01
            nmrData.params.ref_ppm_f1 = (f1Freq - params.reffrq2) / f1Freq * 1e6;
        elseif isfield(params, refKey1) && params.(refKey1) > 0 && ...
                abs(f1Freq - params.(refKey1)) / f1Freq < 0.01
            nmrData.params.ref_ppm_f1 = (f1Freq - params.(refKey1)) / f1Freq * 1e6;
        else
            nmrData.params.ref_ppm_f1 = 0;
        end

        nmrData.raw.time2 = linspace(0, atF1, ni_f1)';

        nmr.util.log.info( ...
            'Varian 2D: nblocks=%d -> ni=%d, sw1=%.2f Hz, F1=%s, mode=%s', ...
            nblocks, ni_f1, sw1Hz, f1Nucleus, fnmode);
    end

    % proc (initial state)
    nmrData.proc.isFT             = false;
    nmrData.proc.isPhased         = false;
    nmrData.proc.ph0              = 0;
    nmrData.proc.ph1              = 0;
    nmrData.proc.grpdly_corrected = false;  % P08: Varian has no digital filter delay

    % info
    nmrData.info.vendor      = 'Varian';
    nmrData.info.source_path = dataPath;
    if isfield(params, 'seqfil')
        nmrData.info.experiment = params.seqfil;
    end
    if isfield(params, 'date')
        nmrData.info.date = params.date;
    end
    if isfield(params, 'sample')
        nmrData.info.sample = params.sample;
    end
    nmrData.info.orig_header = params;

    % --- Attach DOSY parameters when gradient array is detected ---
    if isDOSY
        nmrData = attachVarianDosyParams(nmrData, params, fileHeader.nblocks);
    end

    % --- Validate output ---
    nmr.io.validateNmrData(nmrData);

    nmr.util.log.info('Varian data loaded: %s (%d pts x %d blocks, %s, %.1f MHz, dim=%d)', ...
        dataPath, nComplexPts, fileHeader.nblocks, nmrData.params.nucleus, ...
        params.sfrq, nmrData.raw.dim);
end

%% ====================================================================
%  requireParameters - Stop with the name of a missing parameter
%  ====================================================================
function requireParameters(params, names, file)
    missing = names(~isfield(params, names));
    if ~isempty(missing)
        error('nmr:io:loadVarian:missingParameter', ...
            'Required parameter %s is missing in: %s', strjoin(missing, ', '), file);
    end
end

%% ====================================================================
%  parseProcpar - Parse Varian procpar text file
%  ====================================================================
function params = parseProcpar(filepath)
    fid = fopen(filepath, 'r', 'n', 'UTF-8');
    if fid == -1
        error('nmr:io:loadVarian:cantOpenProcpar', 'Cannot open procpar: %s', filepath);
    end
    cleanupObj = onCleanup(@() fclose(fid));

    params = struct();

    while ~feof(fid)
        % --- Definition line ---
        defLine = fgetl(fid);
        if ~ischar(defLine); break; end
        defLine = strtrim(defLine);
        if isempty(defLine); continue; end

        tokens = strsplit(defLine);
        if numel(tokens) < 11; continue; end

        paramName = tokens{1};
        paramType = str2double(tokens{2});

        % --- Value line(s) ---
        valLine = fgetl(fid);
        if ~ischar(valLine); break; end
        valLine = strtrim(valLine);

        fieldName = makeFieldName(paramName);

        if paramType == 2 || paramType == 4  % String / flag
            % Format: <count> "first_value"
            spaceIdx = find(valLine == ' ', 1);
            if isempty(spaceIdx)
                nVals = str2double(valLine);
                strVals = {''};
            else
                nVals = str2double(valLine(1:spaceIdx-1));
                strVals = {extractQuoted(valLine(spaceIdx+1:end))};
            end

            % Read remaining string values (one per line)
            for v = 2:nVals
                nextLine = fgetl(fid);
                if ~ischar(nextLine); break; end
                strVals{end+1} = extractQuoted(strtrim(nextLine)); %#ok<AGROW>
            end

            if nVals == 1
                params.(fieldName) = strVals{1};
            else
                params.(fieldName) = strVals;
            end

        else  % Numeric types (1=real, 3=delay, 5=freq, 6=pulse, 7=integer)
            numTokens = strsplit(valLine);
            nVals = str2double(numTokens{1});
            vals = zeros(1, nVals);
            for k = 1:min(nVals, numel(numTokens)-1)
                vals(k) = str2double(numTokens{k+1});
            end

            if nVals == 1
                params.(fieldName) = vals(1);
            else
                params.(fieldName) = vals;
            end
        end

        % --- Enum line (skip) ---
        enumLine = fgetl(fid); %#ok<NASGU>
    end
end

%% ====================================================================
%  readFidBinary - Read Varian fid binary file
%  ====================================================================
function [fidData, header] = readFidBinary(filepath)
    fid = fopen(filepath, 'rb', 'ieee-be');   % Big-endian
    if fid == -1
        error('nmr:io:loadVarian:cantOpenFid', 'Cannot open fid: %s', filepath);
    end
    cleanupObj = onCleanup(@() fclose(fid));

    % --- File Header (32 bytes) ---
    header.nblocks   = fread(fid, 1, 'int32');
    header.ntraces   = fread(fid, 1, 'int32');
    header.np        = fread(fid, 1, 'int32');   % total real+imag points
    header.ebytes    = fread(fid, 1, 'int32');
    header.tbytes    = fread(fid, 1, 'int32');
    header.bbytes    = fread(fid, 1, 'int32');
    header.vers_id   = fread(fid, 1, 'int16');
    header.status    = fread(fid, 1, 'int16');
    header.nbheaders = fread(fid, 1, 'int32');

    % --- Determine data type from status bits ---
    status = header.status;
    if status < 0
        status = status + 65536;   % signed -> unsigned for bitwise ops
    end

    if bitand(status, 8)           % bit 3: S_FLOAT = floating point
        if header.ebytes == 8
            dtype = 'float64';
        else
            dtype = 'float32';
        end
    else                            % integer
        if bitand(status, 4)       % bit 2: S_32 = 32-bit integer
            dtype = 'int32';
        else
            dtype = 'int16';
        end
    end
    header.dtype = dtype;

    nComplexPts = header.np / 2;
    fidData = zeros(nComplexPts, header.nblocks);

    for b = 1:header.nblocks
        % --- Block Header (28 bytes) ---
        bh_scale   = fread(fid, 1, 'int16');  %#ok<NASGU>
        bh_status  = fread(fid, 1, 'int16');  %#ok<NASGU>
        bh_index   = fread(fid, 1, 'int16');  %#ok<NASGU>
        bh_mode    = fread(fid, 1, 'int16');  %#ok<NASGU>
        bh_ctcount = fread(fid, 1, 'int32');  %#ok<NASGU>
        bh_lpval   = fread(fid, 1, 'float32'); %#ok<NASGU>
        bh_rpval   = fread(fid, 1, 'float32'); %#ok<NASGU>
        bh_lvl     = fread(fid, 1, 'float32'); %#ok<NASGU>
        bh_tlt     = fread(fid, 1, 'float32'); %#ok<NASGU>

        % Additional block headers (rare, typically nbheaders == 1)
        for h = 2:header.nbheaders
            fread(fid, 7, 'int32');            % skip 28 bytes
        end

        % --- Data section ---
        rawData = fread(fid, header.np, dtype);

        if numel(rawData) < header.np
            error('nmr:io:loadVarian:truncated', ...
                'Block %d: expected %d points, got %d', b, header.np, numel(rawData));
        end

        % Interleaved real/imag -> complex
        realPart = double(rawData(1:2:end));
        imagPart = double(rawData(2:2:end));
        fidData(:, b) = complex(realPart, imagPart);
    end
end

%% ====================================================================
%  Helper functions
%  ====================================================================

function s = extractQuoted(text)
% Extract text between first and last double-quote characters
    text = strtrim(text);
    q1 = find(text == '"', 1, 'first');
    q2 = find(text == '"', 1, 'last');
    if ~isempty(q1) && ~isempty(q2) && q2 > q1
        s = text(q1+1 : q2-1);
    else
        s = text;
    end
end

function name = makeFieldName(paramName)
% Ensure parameter name is a valid MATLAB struct field name
    name = matlab.lang.makeValidName(paramName);
end

function std = normalizeNucleus(vnNucleus)
% Convert Varian nucleus name to standard format: H1 -> 1H, C13 -> 13C
    tokens = regexp(vnNucleus, '^([A-Za-z]+)(\d+)$', 'tokens');
    if ~isempty(tokens)
        std = [tokens{1}{2} tokens{1}{1}];
    else
        std = vnNucleus;
    end
end

%% ====================================================================
%  isVarianDOSY - Detect if the experiment is a DOSY array
%  ====================================================================
function result = isVarianDOSY(params)
% Return true if procpar 'array' parameter contains 'gzlvl1',
% indicating a gradient-arrayed DOSY experiment.
    result = false;
    if ~isfield(params, 'array')
        return;
    end
    arrayVal = params.array;
    if ischar(arrayVal) || isstring(arrayVal)
        result = contains(lower(char(arrayVal)), 'gzlvl1');
    elseif iscell(arrayVal)
        result = any(cellfun(@(s) contains(lower(s), 'gzlvl1'), arrayVal));
    end
end

%% ====================================================================
%  attachVarianDosyParams - Set DOSY fields from procpar
%  ====================================================================
function nmrData = attachVarianDosyParams(nmrData, params, nBlocks)
% Populate nmrData.raw.grad, params.dosy_delta, params.dosy_Delta
% from procpar fields:
%   gzlvl1   - gradient levels (DAC units, array of nGrad values)
%   DAC_to_G - calibration constant (G/cm per DAC unit)
%   gt1      - gradient pulse width = little delta (s)
%   del      - diffusion delay = big Delta (s)
%
% Gradient conversion: T/m = gzlvl1 * DAC_to_G * 0.01

    if ~isfield(params, 'gzlvl1')
        nmr.util.log.warn('Varian DOSY: gzlvl1 not found in procpar; DOSY params not set');
        return;
    end

    gradDac = double(params.gzlvl1(:));  % column vector, DAC units

    % DAC_to_G calibration: G/cm per DAC unit
    dacToG = 1.0;
    if isfield(params, 'DAC_to_G') && params.DAC_to_G > 0
        dacToG = params.DAC_to_G;
    end

    % DAC -> G/cm -> T/m  (1 G/cm = 0.01 T/m)
    nmrData.raw.grad = gradDac * dacToG * 0.01;

    if numel(gradDac) ~= nBlocks
        nmr.util.log.warn( ...
            'Varian DOSY: gzlvl1 has %d values but nblocks=%d; using gzlvl1 values', ...
            numel(gradDac), nBlocks);
    end

    % little delta: gradient pulse width
    if isfield(params, 'gt1')
        nmrData.params.dosy_delta = params.gt1;  % s
    end

    % big Delta: diffusion delay
    if isfield(params, 'del')
        nmrData.params.dosy_Delta = params.del;  % s
    end

    nmr.util.log.debug( ...
        'Varian DOSY: nGrad=%d, gradRange=[%.4f, %.4f] T/m, delta=%.4f s, Delta=%.4f s', ...
        numel(nmrData.raw.grad), min(nmrData.raw.grad), max(nmrData.raw.grad), ...
        nmrData.params.dosy_delta, nmrData.params.dosy_Delta);
end
