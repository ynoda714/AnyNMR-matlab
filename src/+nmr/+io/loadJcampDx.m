function nmrData = loadJcampDx(filePath)
% nmr.io.loadJcampDx  Read JCAMP-DX (.jdx / .dx) file into nmrData struct.
%
%   nmrData = nmr.io.loadJcampDx(filePath)
%
%   Supported DATA TYPE : NMR FID, NMR SPECTRUM
%   Supported XYDATA    : AFFN (plain ASCII numbers)
%                         ASDF (SQZ / DIF / DUP compression; JCAMP-DX 5.01)
%
%   ADR-025 : NMR SPECTRUM → spec.data + proc.isFT=true; raw.fid=[]
%   ADR-026 : info.vendor='JCAMP-DX'; info.orig_vendor from ##ORIGIN
%
%   Character encoding tables (JCAMP-DX 5.01, App. B):
%     SQZ first-digit  : @ = 0 ; A-I = 1-9  (positive)
%                                 a-i = 1-9  (negative, sign flipped)
%     DIF first-digit  : J-R = 1-9 (positive delta)
%                         j-r = 1-9 (negative delta)
%     DUP repeat count : S=1, T=2, U=3, V=4, W=5, X=6, Y=7, Z=8, s=9
%                         (further digits may follow; total occurrences)
%
% See also: nmr.io.loadBruker, nmr.io.loadVarian, nmr.io.loadJeol,
%           nmr.io.loadNmrMl, nmr.io.exportJcampdx, nmr.io.validateNmrData

    if ~isfile(filePath)
        error('nmr:io:loadJcampDx:fileNotFound', 'File not found: %s', filePath);
    end

    %% ── Read all lines ───────────────────────────────────────────────────────
    fh = fopen(filePath, 'r', 'n', 'UTF-8');
    if fh == -1
        error('nmr:io:loadJcampDx:openFailed', 'Cannot open: %s', filePath);
    end
    cu = onCleanup(@() fclose(fh));
    rawLines = {};
    while ~feof(fh)
        ln = fgetl(fh);
        if ischar(ln)
            rawLines{end+1} = ln; %#ok<AGROW>
        end
    end
    clear cu;

    %% ── Parse LDRs ───────────────────────────────────────────────────────────
    ldr = struct( ...
        'title',      '', ...
        'dataType',   '', ...
        'bf',         NaN, ...
        'sw_hz',      NaN, ...
        'nucleus',    '', ...
        'origin',     '', ...
        'xUnits',     '', ...
        'firstX',     NaN, ...
        'lastX',      NaN, ...
        'npts',       NaN, ...
        'xFactor',    1.0, ...
        'yFactor',    1.0, ...
        'deltaX',     NaN, ...
        'xyDataForm', '' ...
    );

    xyLines  = {};
    inXyData = false;

    % NTuple state
    hadNtuples       = false;
    inNtuples        = false;
    inPageData       = false;
    currentPage      = 0;
    ntup = struct( ...
        'type',     '', ...
        'varNames', {{}}, ...
        'symbols',  {{}}, ...
        'varTypes', {{}}, ...
        'varForms', {{}}, ...
        'varDims',  [], ...
        'firstVals',{{}}, ...
        'lastVals', {{}}, ...
        'factors',  [] ...
    );
    ntupPageLines   = {};
    ntupPageSymbols = {};

    % Peak Table state
    peakLines   = {};
    inPeakTable = false;

    % Bruker ##$xxx= dialect fallback
    brukerBf = NaN;

    % Values written by exportJcampdx (ADR-029 rev.2)
    own = struct();

    for iL = 1:numel(rawLines)
        ln = strtrim(rawLines{iL});

        % Strip inline comments ($$...)
        cIdx = strfind(ln, '$$');
        if ~isempty(cIdx)
            ln = strtrim(ln(1:cIdx(1)-1));
        end

        if isempty(ln)
            continue;
        end

        % End of data block: strictly "##END=" (do NOT match ##END NTUPLES=)
        if ~isempty(regexpi(ln, '^##\s*END\s*=?\s*$', 'once'))
            inXyData    = false;
            inPageData  = false;
            inPeakTable = false;
            break;
        end

        % Collect NTuple page data lines (before regular XYDATA check)
        if inPageData
            if length(ln) >= 2 && ln(1) == '#' && ln(2) == '#'
                inPageData = false;   % LDR line encountered → stop page data
                % fall through to parse this line as an LDR
            else
                ntupPageLines{currentPage}{end+1} = ln; %#ok<AGROW>
                continue;
            end
        end

        % Collect Peak Table data lines
        if inPeakTable
            if length(ln) >= 2 && ln(1) == '#' && ln(2) == '#'
                inPeakTable = false;   % LDR line encountered → stop peak data
                % fall through to parse this line as an LDR
            else
                peakLines{end+1} = ln; %#ok<AGROW>
                continue;
            end
        end

        if inXyData
            xyLines{end+1} = ln; %#ok<AGROW>
            continue;
        end

        % LDR line must start with ##
        if length(ln) < 2 || ln(1) ~= '#' || ln(2) ~= '#'
            continue;
        end

        [key, val] = parseLdrLine(ln);
        uKey = upper(strtrim(key));

        switch uKey
            case 'TITLE'
                ldr.title = strtrim(val);
            case 'DATA TYPE'
                ldr.dataType = upper(strtrim(val));
            case '.OBSERVE FREQUENCY'
                ldr.bf = str2double(val);
            case '.OBSERVE NUCLEUS'
                ldr.nucleus = cleanNucleus(val);
            case '.SWEEP WIDTH'
                ldr.sw_hz = str2double(val);
            case 'ORIGIN'
                ldr.origin = strtrim(val);
            case 'XUNITS'
                ldr.xUnits = upper(strtrim(val));
            case 'FIRSTX'
                ldr.firstX = str2double(val);
            case 'LASTX'
                ldr.lastX = str2double(val);
            case 'NPOINTS'
                ldr.npts = round(str2double(val));
            case 'DELTAX'
                ldr.deltaX = str2double(val);
            case 'XFACTOR'
                ldr.xFactor = str2double(val);
            case 'YFACTOR'
                ldr.yFactor = str2double(val);
            case 'XYDATA'
                ldr.xyDataForm = strtrim(val);
                inXyData = true;

            % ── Compact-key aliases (NMRShiftDB2 / older JCAMP producers) ───────────────
            case 'DATATYPE'                            % ##DATATYPE= (no space)
                ldr.dataType = upper(strtrim(val));
            case '.OBSERVEFREQUENCY'                   % ##.OBSERVEFREQUENCY= (no space)
                ldr.bf = str2double(val);
            case '.OBSERVENUCLEUS'                     % ##.OBSERVENUCLEUS= (no space)
                ldr.nucleus = cleanNucleus(val);
            case 'PEAKTABLE'                           % ##PEAKTABLE=(XY..XY)
                inPeakTable = true;

            % ── Bruker ##$xxx= dialect (TopSpin) ─────────────────────────────────────
            case '$BF1'                                % Bruker BF1 → fallback for bf
                v = str2double(strtrim(val));
                if isfinite(v) && v > 0 && isnan(brukerBf)
                    brukerBf = v;
                end

            % ── AnyNMR private LDRs ──────────────────────────────────────────────────
            case {'$ANYNMR_REF_PPM', '$ANYNMR_GRPDLY', ...
                  '$ANYNMR_GRPDLY_CORRECTED', '$ANYNMR_FIRST_POINT_CORR_SKIP'}
                own.(lower(uKey(9:end))) = str2double(val);

            % ── NTuple LDRs ────────────────────────────────────────────────────────────
            case 'DATA CLASS'
                % Informational only (value = "NTUPLES")
            case 'NTUPLES'
                inNtuples  = true;
                hadNtuples = true;
                ntup.type  = strtrim(val);
            case 'VAR_NAME'
                ntup.varNames = parseCsvList(val);
            case 'SYMBOL'
                ntup.symbols = parseCsvList(val);
            case 'VAR_TYPE'
                ntup.varTypes = parseCsvList(val);
            case 'VAR_FORM'
                ntup.varForms = parseCsvList(val);
            case 'VAR_DIM'
                ntup.varDims = cellfun(@(s) round(str2double(s)), parseCsvList(val));
            case 'FIRST'
                if inNtuples
                    ntup.firstVals = parseCsvList(val);
                else
                    ldr.firstX = str2double(strtrim(val));
                end
            case 'LAST'
                if inNtuples
                    ntup.lastVals = parseCsvList(val);
                else
                    ldr.lastX = str2double(strtrim(val));
                end
            case 'FACTOR'
                if inNtuples
                    ntup.factors = cellfun(@str2double, parseCsvList(val));
                end
            case 'PAGE'
                tok = regexp(val, 'N\s*=\s*(\d+)', 'tokens', 'once', 'ignorecase');
                if ~isempty(tok)
                    currentPage = str2double(tok{1});
                    while numel(ntupPageLines) < currentPage
                        ntupPageLines{end+1} = {}; %#ok<AGROW>
                    end
                    ntupPageLines{currentPage} = {};
                end
                inPageData = false;
            case 'DATA TABLE'
                ldr.xyDataForm = strtrim(val);
                inPageData = true;
                % Parse variable symbol letter from e.g. "(X++(R..R)), XYDATA" → 'R'
                dttok = regexp(strtrim(val), 'X\+\+\(([A-Za-z])\.\.', 'tokens', 'once');
                if ~isempty(dttok) && currentPage >= 1
                    while numel(ntupPageSymbols) < currentPage
                        ntupPageSymbols{end+1} = ''; %#ok<AGROW>
                    end
                    ntupPageSymbols{currentPage} = upper(dttok{1});
                end
            case 'END NTUPLES'
                inNtuples  = false;
                inPageData = false;
        end
    end

    % Apply Bruker ##$BF1= fallback when ##.OBSERVE FREQUENCY was absent
    if isnan(ldr.bf) && ~isnan(brukerBf)
        ldr.bf = brukerBf;
    end

    %% ── Determine data mode ──────────────────────────────────────────────────
    hasXyData   = ~isempty(xyLines);
    hasNtupData = hadNtuples && currentPage >= 1 && ~isempty(ntupPageLines);
    hasPeakData = ~isempty(peakLines);

    % For NTuple files: derive npts from VAR_DIM when no outer ##NPOINTS
    if isnan(ldr.npts) && hasNtupData && ~isempty(ntup.varDims)
        xVarIdx = find(strcmpi(ntup.varTypes, 'INDEPENDENT'), 1);
        if ~isempty(xVarIdx)
            ldr.npts = ntup.varDims(xVarIdx);
        end
    end

    %% ── Guard: required LDRs ────────────────────────────────────────────────
    if isnan(ldr.npts)
        error('nmr:io:loadJcampDx:missingNpoints', ...
            '##NPOINTS or ##VAR_DIM is missing in %s', filePath);
    end
    if isempty(ldr.dataType)
        error('nmr:io:loadJcampDx:missingDataType', ...
            '##DATA TYPE is missing in %s', filePath);
    end
    if ~hasXyData && ~hasNtupData && ~hasPeakData
        error('nmr:io:loadJcampDx:noXydata', ...
            'No ##XYDATA, ##NTUPLES, or ##PEAKTABLE block found in %s', filePath);
    end

    isFidMode       = ~isempty(regexpi(ldr.dataType, 'FID',        'once'));
    isSpecMode      = ~isempty(regexpi(ldr.dataType, 'SPECTRUM',   'once'));
    isPeakTableMode = ~isempty(regexpi(ldr.dataType, 'PEAK TABLE', 'once'));
    if ~isFidMode && ~isSpecMode && ~isPeakTableMode
        error('nmr:io:loadJcampDx:unknownDataType', ...
            'Unsupported ##DATA TYPE="%s". Expected "NMR FID", "NMR SPECTRUM", or "NMR PEAK TABLE"', ldr.dataType);
    end

    %% ── NTuple: derive sw_hz and X axis endpoints from per-variable FACTOR ──
    if hasNtupData
        xVarIdx = find(strcmpi(ntup.varTypes, 'INDEPENDENT'), 1);
        if ~isempty(xVarIdx) && ~isempty(ntup.factors) && xVarIdx <= numel(ntup.factors)
            xFac = ntup.factors(xVarIdx);
            if ~isnan(xFac) && xFac > 0
                if isFidMode
                    % FID: X axis is time (s). xFac = dwell time. sw_hz = 1/dt.
                    if isnan(ldr.sw_hz)
                        ldr.sw_hz = 1.0 / xFac;
                    end
                    if isnan(ldr.firstX), ldr.firstX = 0; end
                    if isnan(ldr.lastX)
                        ldr.lastX = (ldr.npts - 1) * xFac;
                    end
                else
                    % Spectrum: X axis is frequency (Hz). sw_hz = |firstX - lastX| in Hz.
                    if ~isempty(ntup.firstVals) && xVarIdx <= numel(ntup.firstVals) && ...
                            ~isempty(ntup.lastVals) && xVarIdx <= numel(ntup.lastVals)
                        firstXhz = str2double(ntup.firstVals{xVarIdx}) * xFac;
                        lastXhz  = str2double(ntup.lastVals{xVarIdx})  * xFac;
                        if isnan(ldr.sw_hz)
                            ldr.sw_hz = abs(firstXhz - lastXhz);
                        end
                        if isnan(ldr.firstX), ldr.firstX = str2double(ntup.firstVals{xVarIdx}); end
                        if isnan(ldr.lastX),  ldr.lastX  = str2double(ntup.lastVals{xVarIdx});  end
                    end
                end
            end
        end
    end

    %% ── Defaults for missing optional LDRs ──────────────────────────────────
    if isempty(ldr.nucleus)
        nmr.util.log.warn('loadJcampDx: nucleus not found, assuming 1H');
        ldr.nucleus = '1H';
    end
    if isnan(ldr.bf) || ldr.bf <= 0
        nmr.util.log.warn('loadJcampDx: ##.OBSERVE FREQUENCY missing, assuming 500 MHz');
        ldr.bf = 500.0;
    end

    %% ── Decode XYDATA (regular path) ─────────────────────────────────────────
    if hasXyData
        yAll = decodeXydata(xyLines, ldr.yFactor);
    else
        yAll = [];
    end

    %% ── X axis scaling (regular XYDATA path) ─────────────────────────────────
    firstX = ldr.firstX * ldr.xFactor;
    lastX  = ldr.lastX  * ldr.xFactor;
    if isnan(firstX), firstX = 0; end
    if isnan(lastX),  lastX  = double(ldr.npts - 1); end

    %% ── Compute sw_hz if not given (regular XYDATA path) ─────────────────────
    if isnan(ldr.sw_hz)
        if isFidMode
            if abs(lastX - firstX) > 0
                dt = abs(lastX - firstX) / max(ldr.npts - 1, 1);
                ldr.sw_hz = 1.0 / dt;
            else
                ldr.sw_hz = 5000;
                nmr.util.log.warn('loadJcampDx: cannot infer sw_hz from X axis, using 5000 Hz');
            end
        else  % SPECTRUM
            if strcmpi(ldr.xUnits, 'PPM')
                ldr.sw_hz = abs(lastX - firstX) * ldr.bf;
            elseif strcmpi(ldr.xUnits, 'HZ')
                ldr.sw_hz = abs(lastX - firstX);
            else
                ldr.sw_hz = 5000;
                nmr.util.log.warn('loadJcampDx: cannot infer sw_hz, using 5000 Hz');
            end
        end
    end

    %% ── Assemble nmrData ─────────────────────────────────────────────────────
    if hasNtupData && isFidMode
        nmrData = assembleNtupleFidMode(ntup, ntupPageLines, ntupPageSymbols, ldr, filePath);
    elseif hasNtupData && isSpecMode
        nmrData = assembleNtupleSpecMode(ntup, ntupPageLines, ntupPageSymbols, ldr, filePath);
    elseif hasNtupData
        error('nmr:io:loadJcampDx:ntuplesUnsupported', ...
            'NTUPLES data with non-FID/SPECTRUM DATA TYPE not yet supported in %s', filePath);
    elseif hasPeakData && isPeakTableMode
        nmrData = assemblePeakTableMode(peakLines, ldr, filePath);
    else
        isInterleaved = ~isempty(regexpi(ldr.xyDataForm, 'YR', 'once'));
        if isFidMode
            nmrData = assembleFidMode(yAll, firstX, lastX, ldr, isInterleaved, filePath);
        else
            nmrData = assembleSpecMode(yAll, firstX, lastX, ldr, filePath);
        end
    end

    nmrData = restoreOwnValues(nmrData, own);

    nmr.io.validateNmrData(nmrData);
    nmr.util.log.info('loadJcampDx: "%s" | %s | %d pts | bf=%.1f MHz', ...
        ldr.title, ldr.dataType, nmrData.params.npts, ldr.bf);
end


%% ════════════════════════════════════════════════════════════════════════════
%% Local functions
%% ════════════════════════════════════════════════════════════════════════════

function [key, val] = parseLdrLine(line)
%parseLdrLine  Parse "##KEY= value" → key, val strings.
    raw    = line(3:end);                 % strip leading ##
    eqPos  = strfind(raw, '=');
    if isempty(eqPos)
        key = raw; val = '';
    else
        key = raw(1 : eqPos(1)-1);
        val = raw(eqPos(1)+1 : end);
    end
end

function nuc = cleanNucleus(raw)
%cleanNucleus  Remove ^ and whitespace, standardise nucleus string.
% e.g. "^1H" → "1H", " 13C " → "13C"
    nuc = strtrim(raw);
    nuc = regexprep(nuc, '[\^]', '');
    nuc = strtrim(nuc);
end

function yAll = decodeXydata(xyLines, yFactor)
%decodeXydata  Decode all XYDATA lines → flat double vector (Y values only).
%
% Each line: X_check  Y1  Y2 ...  (X_check is skipped here)
% Supports both AFFN and ASDF (SQZ/DIF/DUP).
%
% DIF checkpoint rule (JCAMP-DX 5.01): When the last Y token on a line was
% DIF-encoded, the first SQZ token on the NEXT line is a checkpoint value
% (re-statement of the last accumulated Y) and must NOT be counted as a new
% data point.  This matches nmrglue's skip_checkpoint logic.

    yAll  = zeros(65536, 1);  % pre-allocate; resized later
    count = 0;
    lastY   = 0;
    lastDif = 0;
    prevLineEndedWithDif = false;   % DIF-checkpoint tracking

    for k = 1:numel(xyLines)
        ln = strtrim(xyLines{k});
        if isempty(ln)
            continue;
        end

        [~, yVals, lastY, lastDif, thisEndedWithDif] = ...
            decodeDataLine(ln, yFactor, lastY, lastDif, prevLineEndedWithDif);
        prevLineEndedWithDif = thisEndedWithDif;

        nNew = numel(yVals);
        while count + nNew > numel(yAll)
            yAll(end+1 : end+65536) = 0;           % grow in 64k chunks
        end
        yAll(count+1 : count+nNew) = yVals;
        count = count + nNew;
    end
    yAll = yAll(1:count);
end

function [xVal, yVals, outLastY, outLastDif, endedWithDif] = ...
        decodeDataLine(line, yFactor, lastY, lastDif, skipFirstSqz)
%decodeDataLine  Decode one XYDATA data line.
%
% skipFirstSqz: if true, the first SQZ Y-token is a DIF checkpoint and
%               is skipped as a data point (state is updated, value not stored).
% endedWithDif: true if the last Y token decoded was DIF or DUP with delta.
%
% Returns xVal (the line-checksum X, usually discarded) and yVals vector.

    if nargin < 5
        skipFirstSqz = false;
    end

    tokens = tokenizeJcampLine(line);

    if isempty(tokens)
        xVal = NaN; yVals = [];
        outLastY = lastY; outLastDif = lastDif;
        endedWithDif = false;
        return;
    end

    % First token is always the X check value (plain AFFN decimal)
    xVal = tokens(1).numVal;

    outLastY   = lastY;
    outLastDif = lastDif;

    nTok  = numel(tokens) - 1;
    yVals = zeros(1, nTok + 32);   % generous pre-alloc for DUP expansion
    nOut  = 0;
    endedWithDif = false;
    isFirstYToken = true;

    for i = 2:numel(tokens)
        tok = tokens(i);
        switch tok.kind
            case 'SQZ'
                newY = tok.numVal * yFactor;
                if isFirstYToken && skipFirstSqz
                    % DIF checkpoint: update state but do NOT store as data point
                    outLastY   = newY;
                    outLastDif = 0;
                    isFirstYToken = false;
                    endedWithDif  = false;
                    continue;
                end
                outLastY   = newY;
                outLastDif = 0;
                nOut = nOut + 1;
                yVals(nOut) = outLastY;
                isFirstYToken = false;
                endedWithDif  = false;

            case 'DIF'
                delta      = tok.numVal * yFactor;
                outLastY   = outLastY + delta;
                outLastDif = delta;
                nOut = nOut + 1;
                yVals(nOut) = outLastY;
                isFirstYToken = false;
                endedWithDif  = true;

            case 'DUP'
                % The count is the total number of occurrences of the preceding
                % token. After a DIF, the point already added is removed and the
                % difference is applied count times. After an absolute value, the
                % value is already stored once, so count-1 copies are added.
                if endedWithDif && nOut > 0
                    nOut     = nOut - 1;
                    outLastY = outLastY - outLastDif;
                    nAdd     = tok.numVal;
                else
                    nAdd     = tok.numVal - 1;
                end
                for d = 1:nAdd
                    outLastY = outLastY + outLastDif;
                    nOut = nOut + 1;
                    if nOut > numel(yVals)
                        yVals(end+1:end+32) = 0;
                    end
                    yVals(nOut) = outLastY;
                end
                isFirstYToken = false;
                % DUP keeps the mode (DIF or absolute) of the preceding token

            case 'NUM'
                % AFFN plain number = absolute Y value
                outLastY   = tok.numVal * yFactor;
                outLastDif = 0;
                nOut = nOut + 1;
                yVals(nOut) = outLastY;
                isFirstYToken = false;
                endedWithDif  = false;
        end
    end
    yVals = yVals(1:nOut);
end

function tokens = tokenizeJcampLine(line)
%tokenizeJcampLine  Tokenize one JCAMP-DX data line.
%
% Returns struct array with fields: .kind ('SQZ'|'DIF'|'DUP'|'NUM'), .numVal
%
% ASDF character tables (JCAMP-DX 5.01, App. B):
%   SQZ   : @ = 0; A-I = +1..+9; a-i = -1..-9
%   DIF   : J-R = +1..+9; j-r = -1..-9
%   DUP   : S=1, T=2, U=3, V=4, W=5, X=6, Y=7, Z=8, s=9

    % Build lookup tables (character → decoded value)
    SQZ_POS = 'ABCDEFGHI';  % index i → value i
    SQZ_NEG = 'abcdefghi';
    DIF_POS = 'JKLMNOPQR';
    DIF_NEG = 'jklmnopqr';
    DUP_LET = 'STUVWXYZs';  % index i = first digit of the repeat count

    nCh    = length(line);
    tokens = struct('kind', {}, 'numVal', {});
    i      = 1;

    while i <= nCh
        c = line(i);

        % ── Skip delimiters ──────────────────────────────────────────────
        if c == ' ' || c == ',' || c == char(9)
            i = i + 1;
            continue;
        end

        % ── @ (SQZ zero) ─────────────────────────────────────────────────
        if c == '@'
            tokens(end+1) = struct('kind','SQZ','numVal', 0); %#ok<AGROW>
            i = i + 1;
            continue;
        end

        % ── % (DIF zero, JCAMP-DX ASDF §3.3) ────────────────────────────
        % '%' is the DIF encoding for zero delta: current Y value is re-stated
        % as a data point (delta=0). Maintains DIF mode for checkpoint tracking.
        if c == '%'
            tokens(end+1) = struct('kind','DIF','numVal', 0); %#ok<AGROW>
            i = i + 1;
            continue;
        end

        % ── SQZ positive (A-I) ────────────────────────────────────────────
        sqzPIdx = strfind(SQZ_POS, c);
        if ~isempty(sqzPIdx)
            [numStr, i] = collectDigits(line, i+1);
            tokens(end+1) = struct('kind','SQZ', ...
                'numVal', buildNum(sqzPIdx, numStr, +1)); %#ok<AGROW>
            continue;
        end

        % ── SQZ negative (a-i) ────────────────────────────────────────────
        sqzNIdx = strfind(SQZ_NEG, c);
        if ~isempty(sqzNIdx)
            [numStr, i] = collectDigits(line, i+1);
            tokens(end+1) = struct('kind','SQZ', ...
                'numVal', buildNum(sqzNIdx, numStr, -1)); %#ok<AGROW>
            continue;
        end

        % ── DIF positive (J-R) ────────────────────────────────────────────
        difPIdx = strfind(DIF_POS, c);
        if ~isempty(difPIdx)
            [numStr, i] = collectDigits(line, i+1);
            tokens(end+1) = struct('kind','DIF', ...
                'numVal', buildNum(difPIdx, numStr, +1)); %#ok<AGROW>
            continue;
        end

        % ── DIF negative (j-r) ────────────────────────────────────────────
        difNIdx = strfind(DIF_NEG, c);
        if ~isempty(difNIdx)
            [numStr, i] = collectDigits(line, i+1);
            tokens(end+1) = struct('kind','DIF', ...
                'numVal', buildNum(difNIdx, numStr, -1)); %#ok<AGROW>
            continue;
        end

        % ── DUP (S-Z) ─────────────────────────────────────────────────────
        dupIdx = strfind(DUP_LET, c);
        if ~isempty(dupIdx)
            [numStr, i] = collectDigits(line, i+1);
            tokens(end+1) = struct('kind','DUP', ...
                'numVal', buildNum(dupIdx, numStr, +1)); %#ok<AGROW>
            continue;
        end

        % ── AFFN plain number (+/-/digit/.) ──────────────────────────────
        if c == '+' || c == '-' || (c >= '0' && c <= '9') || c == '.'
            j = i;
            if (c == '+' || c == '-') && j < nCh
                j = j + 1;
            end
            while j <= nCh
                d = line(j);
                if (d >= '0' && d <= '9') || d == '.'
                    j = j + 1;
                elseif (d == 'E' || d == 'e') && j < nCh
                    % JCAMP-DX: exponent notation requires explicit sign (E+N or E-N).
                    % Unsigned 'E' (e.g. '0E73') is a SQZ character, not an exponent.
                    nextCh = line(j + 1);
                    if nextCh == '+' || nextCh == '-'
                        j = j + 1;           % consume E/e
                        j = j + 1;           % consume exponent sign
                    else
                        break;   % 'E' is a SQZ letter → stop AFFN parsing here
                    end
                else
                    break;
                end
            end
            tokens(end+1) = struct('kind','NUM', ...
                'numVal', str2double(line(i:j-1))); %#ok<AGROW>
            i = j;
            continue;
        end

        % Unknown character: skip
        i = i + 1;
    end
end

function [numStr, nextPos] = collectDigits(line, startPos)
%collectDigits  Collect a run of digit characters from line(startPos...).
    n = length(line);
    j = startPos;
    while j <= n && line(j) >= '0' && line(j) <= '9'
        j = j + 1;
    end
    numStr  = line(startPos : j-1);
    nextPos = j;
end

function v = buildNum(firstDigit, digitStr, sgn)
%buildNum  Build numeric value from SQZ/DIF/DUP encoding.
%
%   firstDigit: integer 1-9 (from letter lookup table index)
%   digitStr:   remaining digit characters (may be empty)
%   sgn:        +1 (positive) or -1 (negative)
    if isempty(digitStr)
        v = sgn * firstDigit;
    else
        v = sgn * str2double(sprintf('%d%s', firstDigit, digitStr));
    end
end

function nmrData = assembleFidMode(yAll, firstX, lastX, ldr, isInterleaved, filePath)
%assembleFidMode  Build nmrData for NMR FID mode.

    npts = ldr.npts;

    if isInterleaved
        % (X++(YR..YI)): alternating real, imaginary
        nCmplx = min(floor(numel(yAll) / 2), npts);
        reVec  = yAll(1 : 2 : 2*nCmplx);
        imVec  = yAll(2 : 2 : 2*nCmplx);
    elseif numel(yAll) >= 2 * npts
        % Heuristic: double the declared point count → interleaved
        reVec = yAll(1 : 2 : 2*npts);
        imVec = yAll(2 : 2 : 2*npts);
    else
        % Real-only FID
        nUse  = min(numel(yAll), npts);
        reVec = yAll(1:nUse);
        imVec = zeros(nUse, 1);
        nmr.util.log.warn('loadJcampDx: FID appears real-only; imaginary set to 0');
    end

    fidVec  = complex(reVec(:), imVec(:));
    nActual = numel(fidVec);
    timeVec = linspace(firstX, lastX, nActual)';

    nmrData = buildBaseNmrData(ldr, filePath);
    nmrData.raw.fid      = fidVec;
    nmrData.raw.dim      = 1;
    nmrData.raw.time     = timeVec;
    nmrData.params.npts  = nActual;
    nmrData.proc.isFT    = false;
    nmrData.proc.history = addHistory(nmrData.proc.history, 'loadJcampDx', ...
        struct('dataType', 'FID', 'npts', nActual));
end

function nmrData = assembleSpecMode(yAll, firstX, lastX, ldr, filePath)
%assembleSpecMode  Build nmrData for NMR SPECTRUM mode (ADR-025).

    npts = ldr.npts;

    % Trim or pad to declared NPOINTS
    if numel(yAll) > npts
        yAll = yAll(1:npts);
    elseif numel(yAll) < npts
        yAll(end+1:npts) = 0;
    end

    % Build ppm axis from FIRSTX/LASTX
    if strcmpi(ldr.xUnits, 'PPM')
        ppmVec = linspace(firstX, lastX, npts)';
    elseif strcmpi(ldr.xUnits, 'HZ')
        ppmVec = linspace(firstX / ldr.bf, lastX / ldr.bf, npts)';
    else
        ppmVec = linspace(firstX, lastX, npts)';
        nmr.util.log.warn('loadJcampDx: XUNITS="%s" unknown; ppm axis may be wrong', ldr.xUnits);
    end

    % Ensure descending ppm (ADR-006: high → low)
    if numel(ppmVec) > 1 && ppmVec(1) < ppmVec(end)
        ppmVec = flip(ppmVec);
        yAll   = flip(yAll);
    end

    hzVec    = ppmVec * ldr.bf;
    specData = complex(yAll(:));          % real part = intensity; imag = 0

    nmrData = buildBaseNmrData(ldr, filePath);
    nmrData.raw.fid      = [];
    nmrData.raw.dim      = 1;
    nmrData.raw.time     = [];
    nmrData.params.npts  = npts;
    nmrData.spec.data    = specData;
    nmrData.spec.ppm     = ppmVec;
    nmrData.spec.hz      = hzVec;
    nmrData.proc.isFT    = true;
    nmrData.proc.history = addHistory(nmrData.proc.history, 'loadJcampDx', ...
        struct('dataType', 'SPECTRUM', 'npts', npts));
end

function nmrData = buildBaseNmrData(ldr, filePath)
%buildBaseNmrData  Initialise common nmrData fields (vendor-independent).
    nmrData.raw.fid                = [];
    nmrData.raw.dim                = 1;
    nmrData.raw.time               = [];

    nmrData.params.bf              = ldr.bf;
    nmrData.params.sw_hz           = ldr.sw_hz;
    nmrData.params.npts            = ldr.npts;
    nmrData.params.nucleus         = ldr.nucleus;
    nmrData.params.ref_ppm         = 0;

    nmrData.proc.isFT              = false;
    nmrData.proc.isPhased          = false;
    nmrData.proc.ph0               = 0;
    nmrData.proc.ph1               = 0;
    nmrData.proc.grpdly_corrected  = false;
    nmrData.proc.history           = struct('operation', {}, 'params', {}, 'timestamp', {});

    nmrData.info.vendor            = 'JCAMP-DX';
    nmrData.info.orig_vendor       = ldr.origin;
    nmrData.info.source_path       = filePath;
    nmrData.info.sample_id         = '';
    nmrData.info.orig_header       = ldr;
end

function history = addHistory(history, operation, params)
%addHistory  Append one entry to proc.history struct array.
    entry.operation = operation;
    entry.params    = params;
    entry.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS');
    if isempty(history)
        history = entry;
    else
        history(end+1) = entry;
    end
end

function items = parseCsvList(val)
%parseCsvList  Split a comma-separated NTuple header value into trimmed strings.
%
% Example: "  TIME,   FID/REAL,   FID/IMAG, " -> {'TIME','FID/REAL','FID/IMAG'}
    parts = strsplit(strtrim(val), ',');
    items = strtrim(parts);
    items = items(~cellfun(@isempty, items));   % drop empty (trailing comma)
end

function nmrData = assembleNtupleFidMode(ntup, ntupPageLines, ntupPageSymbols, ldr, filePath)
%assembleNtupleFidMode  Build nmrData from NTuple FID pages (JCAMP-DX 5.0x).
%
% Real (symbol=R) and imaginary (symbol=I) FID pages are decoded with the
% existing ASDF decodeXydata function.  Per-variable scaling factors from
% ##FACTOR= are applied to each page independently.

    % Find page indices by DATA TABLE symbol letter (e.g. 'R', 'I')
    rPageIdx = find(strcmpi(ntupPageSymbols, 'R'), 1);
    iPageIdx = find(strcmpi(ntupPageSymbols, 'I'), 1);
    if isempty(rPageIdx)
        error('nmr:io:loadJcampDx:ntuplesNoReal', ...
            'NTuple FID has no R (real) page in %s', filePath);
    end

    % Per-variable scaling from ##FACTOR= (indexed by symbol order in ##SYMBOL=)
    rSymIdx = find(strcmpi(ntup.symbols, 'R'), 1);
    iSymIdx = find(strcmpi(ntup.symbols, 'I'), 1);

    if ~isempty(ntup.factors) && ~isempty(rSymIdx) && rSymIdx <= numel(ntup.factors)
        rFactor = ntup.factors(rSymIdx);
    else
        rFactor = ldr.yFactor;
    end
    if ~isempty(ntup.factors) && ~isempty(iSymIdx) && iSymIdx <= numel(ntup.factors)
        iFactor = ntup.factors(iSymIdx);
    else
        iFactor = ldr.yFactor;
    end

    % Decode real page
    reVec = decodeXydata(ntupPageLines{rPageIdx}, rFactor);

    % Decode imaginary page (optional)
    if ~isempty(iPageIdx) && iPageIdx <= numel(ntupPageLines) && ...
            ~isempty(ntupPageLines{iPageIdx})
        imVec = decodeXydata(ntupPageLines{iPageIdx}, iFactor);
    else
        imVec = zeros(size(reVec));
        nmr.util.log.warn('loadJcampDx: NTuple FID has no imaginary page; imag set to 0');
    end

    nActual = min([numel(reVec), numel(imVec), ldr.npts]);
    fidVec  = complex(reVec(1:nActual), imVec(1:nActual));

    % Time axis from sweep width (dwell time = 1/sw_hz)
    if ~isnan(ldr.sw_hz) && ldr.sw_hz > 0
        dt      = 1.0 / ldr.sw_hz;
        timeVec = (0 : nActual-1)' * dt;
    else
        timeVec = (0 : nActual-1)';
    end

    nmrData = buildBaseNmrData(ldr, filePath);
    nmrData.raw.fid      = fidVec;
    nmrData.raw.dim      = 1;
    nmrData.raw.time     = timeVec;
    nmrData.params.npts  = nActual;
    nmrData.proc.isFT    = false;
    nmrData.proc.history = addHistory(nmrData.proc.history, 'loadJcampDx', ...
        struct('dataType', 'NMR_FID_NTUPLES', 'npts', nActual));
end

function nmrData = assembleNtupleSpecMode(ntup, ntupPageLines, ntupPageSymbols, ldr, filePath)
%assembleNtupleSpecMode  Build nmrData from NTuple SPECTRUM pages (JCAMP-DX 5.0x).
%
% Handles Bruker NTuple spectrum exports (BRUKNTUP.DX): R and I pages decode
% to the real and imaginary parts of spec.data.  X axis (Hz) is derived from
% NTuple ##FIRST / ##LAST / ##FACTOR for the INDEPENDENT variable.

    % Find R (real) and I (imaginary) page indices
    rPageIdx = find(strcmpi(ntupPageSymbols, 'R'), 1);
    iPageIdx = find(strcmpi(ntupPageSymbols, 'I'), 1);
    if isempty(rPageIdx)
        error('nmr:io:loadJcampDx:ntuplesSpecNoReal', ...
            'NTuple SPECTRUM has no R (real) page in %s', filePath);
    end

    % Per-variable scaling from ##FACTOR=
    rSymIdx = find(strcmpi(ntup.symbols, 'R'), 1);
    iSymIdx = find(strcmpi(ntup.symbols, 'I'), 1);

    if ~isempty(ntup.factors) && ~isempty(rSymIdx) && rSymIdx <= numel(ntup.factors)
        rFactor = ntup.factors(rSymIdx);
    else
        rFactor = ldr.yFactor;
    end
    if ~isempty(ntup.factors) && ~isempty(iSymIdx) && iSymIdx <= numel(ntup.factors)
        iFactor = ntup.factors(iSymIdx);
    else
        iFactor = ldr.yFactor;
    end

    % Decode real and imaginary pages
    reVec = decodeXydata(ntupPageLines{rPageIdx}, rFactor);
    if ~isempty(iPageIdx) && iPageIdx <= numel(ntupPageLines) && ...
            ~isempty(ntupPageLines{iPageIdx})
        imVec = decodeXydata(ntupPageLines{iPageIdx}, iFactor);
    else
        imVec = zeros(size(reVec));
    end

    nActual  = min([numel(reVec), numel(imVec), ldr.npts]);
    specData = complex(reVec(1:nActual), imVec(1:nActual));

    % Build Hz axis from NTuple X-variable FIRST/LAST * FACTOR
    xVarIdx = find(strcmpi(ntup.varTypes, 'INDEPENDENT'), 1);
    if ~isempty(xVarIdx) && ~isempty(ntup.firstVals) && xVarIdx <= numel(ntup.firstVals) && ...
            ~isempty(ntup.factors) && xVarIdx <= numel(ntup.factors)
        xFac     = ntup.factors(xVarIdx);
        firstXhz = str2double(ntup.firstVals{xVarIdx}) * xFac;
        lastXhz  = str2double(ntup.lastVals{xVarIdx})  * xFac;
    else
        firstXhz = ldr.sw_hz;
        lastXhz  = 0;
    end

    hzVec  = linspace(firstXhz, lastXhz, nActual)';
    ppmVec = hzVec / ldr.bf;

    % Ensure descending ppm (ADR-006: high-ppm at index 1)
    if numel(ppmVec) > 1 && ppmVec(1) < ppmVec(end)
        ppmVec   = flip(ppmVec);
        specData = flip(specData);
    end

    nmrData = buildBaseNmrData(ldr, filePath);
    nmrData.raw.fid      = [];
    nmrData.raw.dim      = 1;
    nmrData.raw.time     = [];
    nmrData.params.npts  = nActual;
    nmrData.spec.data    = specData;
    nmrData.spec.ppm     = ppmVec;
    nmrData.spec.hz      = ppmVec * ldr.bf;
    nmrData.proc.isFT    = true;
    nmrData.proc.history = addHistory(nmrData.proc.history, 'loadJcampDx', ...
        struct('dataType', 'NMR_SPECTRUM_NTUPLES', 'npts', nActual));
end

function nmrData = assemblePeakTableMode(peakLines, ldr, filePath)
%assemblePeakTableMode  Build nmrData from NMR PEAK TABLE (ADR-025 extension).
%
% Parses XY pairs from ##PEAKTABLE=(XY..XY) block.  Stores peaks in
% nmrData.peaks.*  and generates a synthetic Lorentzian spectrum in
% spec.data / spec.ppm so that validateNmrData (spectrum-input mode) passes.
%
% NMRShiftDB2 quirk: Y values equal X values (peak position repeated).
%                    Heights are normalised to 1.0 in that case.

    % Parse XY pairs
    peaks_ppm    = zeros(1, numel(peakLines));
    peaks_height = ones(1,  numel(peakLines));
    nPeaks = 0;
    for k = 1:numel(peakLines)
        ln    = strtrim(peakLines{k});
        if isempty(ln), continue; end
        parts = regexp(ln, '[,\s]+', 'split');
        parts = parts(~cellfun(@isempty, parts));
        if numel(parts) >= 1
            xv = str2double(parts{1});
            yv = 1.0;
            if numel(parts) >= 2
                yv = str2double(parts{2});
            end
            if isfinite(xv)
                nPeaks = nPeaks + 1;
                peaks_ppm(nPeaks)    = xv;
                peaks_height(nPeaks) = yv;
            end
        end
    end
    peaks_ppm    = peaks_ppm(1:nPeaks);
    peaks_height = peaks_height(1:nPeaks);

    if nPeaks == 0
        error('nmr:io:loadJcampDx:emptyPeakTable', ...
            'No valid peaks found in PEAK TABLE in %s', filePath);
    end

    % NMRShiftDB2 quirk: Y == X means no intensity info → normalise to 1
    if all(abs(peaks_height - peaks_ppm) < 1e-4 * (max(abs(peaks_ppm)) + 1))
        peaks_height(:) = 1.0;
    end

    % Synthetic spectrum: Lorentzian peaks on a ppm grid
    margin  = max(2.0, 0.1 * (max(peaks_ppm) - min(peaks_ppm) + 1));
    ppm_max = max(peaks_ppm) + margin;
    ppm_min = min(peaks_ppm) - margin;
    npts    = max(1024, round((ppm_max - ppm_min) * ldr.bf / 2));
    npts    = min(npts, 65536);
    ppmVec  = linspace(ppm_max, ppm_min, npts)';  % descending (ADR-006)
    lb_ppm  = 0.05;                               % Lorentzian HWHM in ppm
    lb_hz   = lb_ppm * ldr.bf;
    specData = zeros(npts, 1);
    for k = 1:nPeaks
        dv_hz    = (ppmVec - peaks_ppm(k)) * ldr.bf;
        specData = specData + peaks_height(k) * lb_hz^2 ./ (dv_hz.^2 + lb_hz^2);
    end
    specData = complex(specData);

    ldr.npts  = npts;
    ldr.sw_hz = abs(ppm_max - ppm_min) * ldr.bf;

    nmrData = buildBaseNmrData(ldr, filePath);
    nmrData.raw.fid      = [];
    nmrData.raw.dim      = 1;
    nmrData.raw.time     = [];
    nmrData.params.npts  = npts;
    nmrData.spec.data    = specData;
    nmrData.spec.ppm     = ppmVec;
    nmrData.spec.hz      = ppmVec * ldr.bf;
    nmrData.proc.isFT    = true;

    % Store original peaks
    nmrData.peaks.ppm    = peaks_ppm(:);
    nmrData.peaks.hz     = peaks_ppm(:) * ldr.bf;
    nmrData.peaks.height = peaks_height(:);
    nmrData.peaks.width  = repmat(lb_hz * 2, nPeaks, 1);  % FWHM in Hz

    nmrData.proc.history = addHistory(nmrData.proc.history, 'loadJcampDx', ...
        struct('dataType', 'NMR_PEAK_TABLE', 'npeaks', nPeaks));
end

function nmrData = restoreOwnValues(nmrData, own)
%restoreOwnValues  Apply the values that exportJcampdx wrote.
    if isfield(own, 'ref_ppm') && isfinite(own.ref_ppm)
        nmrData.params.ref_ppm = own.ref_ppm;
        if isfield(nmrData, 'spec') && isfield(nmrData.spec, 'hz')
            % spec.hz is measured from the carrier (calcAxes convention)
            nmrData.spec.hz = (nmrData.spec.ppm - own.ref_ppm) * nmrData.params.bf;
        end
    end
    if isfield(own, 'grpdly')
        nmrData.params.grpdly = own.grpdly;
    end
    if isfield(own, 'grpdly_corrected')
        nmrData.proc.grpdly_corrected = own.grpdly_corrected == 1;
    end
    if isfield(own, 'first_point_corr_skip')
        nmrData.proc.first_point_corr_skip = own.first_point_corr_skip == 1;
    end
end