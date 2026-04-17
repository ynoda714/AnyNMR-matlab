function nmrData = loadNmrMl(filePath)
% nmr.io.loadNmrMl  Read an nmrML (.nmrML) XML file into nmrData struct.
%
%   nmrData = nmr.io.loadNmrMl(filePath)
%
%   Supports:
%     NML-1 : 1D FID  — <fidData encodingType="base64"> decoded with
%              Complex128 (double) or Complex64 (single) byte formats.
%     NML-2 : 1D processed spectrum — <spectrumData encodingType="base64">
%              → spec.data + proc.isFT=true (ADR-025)
%     NML-3 : nmrCV accession mapping (NMR:1000710 etc. → nucleus strings)
%
%   ADR-025 : spectrum input mode (raw.fid=[], proc.isFT=true)
%   ADR-026 : info.vendor='nmrML'
%
%   Requires MATLAB R2016b+ (matlab.net.base64decode) and Java (xmlread).
%
% See also: nmr.io.loadBruker, nmr.io.loadVarian, nmr.io.loadJeol,
%           nmr.io.loadJcampDx, nmr.io.exportNmrMl, nmr.io.validateNmrData

    if ~isfile(filePath)
        error('nmr:io:loadNmrMl:fileNotFound', 'File not found: %s', filePath);
    end

    %% ── Parse XML ────────────────────────────────────────────────────────────
    try
        doc = xmlread(filePath);
    catch ME
        error('nmr:io:loadNmrMl:xmlError', 'Failed to parse XML: %s', ME.message);
    end

    %% ── Locate acquisition element ───────────────────────────────────────────
    % Try <acquisition1D> first; fall back to generic <acquisitionParameterSet>
    acq1Dlist = doc.getElementsByTagName('acquisition1D');
    hasAcq1D  = acq1Dlist.getLength() > 0;

    if hasAcq1D
        acq1D    = acq1Dlist.item(0);
        acqPSets = acq1D.getElementsByTagName('acquisitionParameterSet');
    else
        acqPSets = doc.getElementsByTagName('acquisitionParameterSet');
    end

    if acqPSets.getLength() == 0
        error('nmr:io:loadNmrMl:noAcqParams', ...
            'No acquisitionParameterSet element found in %s', filePath);
    end
    acqNode = acqPSets.item(0);

    %% ── Extract acquisition parameters ──────────────────────────────────────
    npts       = xmlAttrDouble(acqNode, 'numberOfDataPoints');
    byteFormat = xmlAttrStr(acqNode, 'byteFormat');
    groupDelay = xmlAttrDouble(acqNode, 'groupDelay');   % may be NaN
    bigEndian  = strcmpi(xmlAttrStr(acqNode, 'byteOrderBig'), 'true');

    if isnan(npts)
        error('nmr:io:loadNmrMl:missingNpts', ...
            'acquisitionParameterSet/@numberOfDataPoints is missing');
    end
    if isempty(byteFormat)
        nmr.util.log.warn('loadNmrMl: byteFormat not specified; assuming Complex128');
        byteFormat = 'Complex128';
    end

    % Nucleus: attribute form (CV accession) or child element
    nucleus = extractNucleus(acqNode);

    % Observe frequency (BF) and sweep width (sw_hz)
    bf    = extractScalarParam(acqNode, 'effectiveExcitationField', 'megahertz', 1e-6);
    sw_hz = extractSwHz(acqNode);

    if isnan(bf)
        nmr.util.log.warn('loadNmrMl: effectiveExcitationField not found; assuming 500 MHz');
        bf = 500.0;
    end
    if isnan(sw_hz)
        nmr.util.log.warn('loadNmrMl: sweepWidth not found; assuming 5000 Hz');
        sw_hz = 5000.0;
    end

    %% ── Locate data blocks ───────────────────────────────────────────────────
    % Try FID first, then spectrum
    if hasAcq1D
        fidNodes    = acq1D.getElementsByTagName('fidData');
        specNodes   = doc.getElementsByTagName('spectrumData');   % spectrumList
    else
        fidNodes    = doc.getElementsByTagName('fidData');
        specNodes   = doc.getElementsByTagName('spectrumData');
    end

    hasFid  = fidNodes.getLength() > 0;
    hasSpec = specNodes.getLength() > 0;

    if ~hasFid && ~hasSpec
        error('nmr:io:loadNmrMl:noData', ...
            'Neither <fidData> nor <spectrumData> found in %s', filePath);
    end

    %% ── Decode data ──────────────────────────────────────────────────────────
    if hasFid
        dataNode   = fidNodes.item(0);
        isSpecMode = false;
    else
        dataNode   = specNodes.item(0);
        isSpecMode = true;
    end

    b64str   = strtrim(char(dataNode.getTextContent()));
    b64clean = regexprep(b64str, '\s+', '');     % remove all whitespace

    rawBytes = matlab.net.base64decode(b64clean); % → uint8 column

    if bigEndian
        rawBytes = swapEndianHalf(rawBytes, byteFormat);
    end

    [reVec, imVec] = decodeComplex(rawBytes, byteFormat);
    nActual = numel(reVec);

    %% ── Build nmrData ────────────────────────────────────────────────────────
    nmrData.raw.fid                = [];
    nmrData.raw.dim                = 1;
    nmrData.raw.time               = [];
    nmrData.params.bf              = bf;
    nmrData.params.sw_hz           = sw_hz;
    nmrData.params.nucleus         = nucleus;
    nmrData.params.ref_ppm         = 0;
    nmrData.proc.isFT              = false;
    nmrData.proc.isPhased          = false;
    nmrData.proc.ph0               = 0;
    nmrData.proc.ph1               = 0;
    nmrData.proc.grpdly_corrected  = false;
    nmrData.proc.history           = struct('operation', {}, 'params', {}, 'timestamp', {});
    nmrData.info.vendor            = 'nmrML';
    nmrData.info.source_path       = filePath;
    nmrData.info.sample_id         = '';
    nmrData.info.orig_header       = buildOrigHeader(acqNode, npts, byteFormat, bf, sw_hz, nucleus);

    if isSpecMode
        %% Spectrum input mode (ADR-025)
        specData = complex(reVec(:), imVec(:));
        ppmVec   = buildPpmAxis(sw_hz, bf, nActual);   % descending (ADR-006)
        hzVec    = ppmVec * bf;

        nmrData.raw.fid             = [];
        nmrData.raw.time            = [];
        nmrData.params.npts         = nActual;
        nmrData.spec.data           = specData;
        nmrData.spec.ppm            = ppmVec;
        nmrData.spec.hz             = hzVec;
        nmrData.proc.isFT           = true;
        nmrData.proc.history        = addHistory(nmrData.proc.history, 'loadNmrMl', ...
            struct('mode', 'SPECTRUM', 'npts', nActual));
    else
        %% FID mode
        fidVec     = complex(reVec(:), imVec(:));
        dt         = 1.0 / sw_hz;
        timeVec    = (0 : nActual-1)' * dt;

        nmrData.raw.fid             = fidVec;
        nmrData.raw.time            = timeVec;
        nmrData.params.npts         = nActual;
        if ~isnan(groupDelay)
            nmrData.params.grpdly   = groupDelay;
        end
        nmrData.proc.history        = addHistory(nmrData.proc.history, 'loadNmrMl', ...
            struct('mode', 'FID', 'npts', nActual, 'byteFormat', byteFormat));
    end

    nmr.io.validateNmrData(nmrData);
    nmr.util.log.info('loadNmrMl: %s | %d pts | bf=%.1f MHz | nucleus=%s', ...
        filePath, nActual, bf, nucleus);
end


%% ════════════════════════════════════════════════════════════════════════════
%% Local helper functions
%% ════════════════════════════════════════════════════════════════════════════

function v = xmlAttrDouble(node, attrName)
%xmlAttrDouble  Read an XML attribute as double; returns NaN if absent.
    raw = char(node.getAttribute(attrName));
    if isempty(raw)
        v = NaN;
    else
        v = str2double(raw);
    end
end

function s = xmlAttrStr(node, attrName)
%xmlAttrStr  Read an XML attribute as char; returns '' if absent.
    s = char(node.getAttribute(attrName));
end

function nuc = extractNucleus(acqNode)
%extractNucleus  Extract nucleus from acquisitionParameterSet.
%
% Priority:
%  1. Child <acquisitionNucleus name="1H"/>  → use @name
%  2. Attribute acquisitionNucleus="NMR:1000710"  → NML-3 CV map
%  3. Fall back to '1H'

    % (1) Child element
    nucList = acqNode.getElementsByTagName('acquisitionNucleus');
    if nucList.getLength() > 0
        nucNode = nucList.item(0);
        name = char(nucNode.getAttribute('name'));
        if ~isempty(name)
            nuc = cleanNucleusName(name);
            return;
        end
        % Try CV accession on element
        acc = char(nucNode.getAttribute('accession'));
        if ~isempty(acc)
            nuc = cvAccessionToNucleus(acc);
            return;
        end
    end

    % (2) Attribute form
    acc = char(acqNode.getAttribute('acquisitionNucleus'));
    if ~isempty(acc)
        nuc = cvAccessionToNucleus(acc);
        return;
    end

    % (3) Default
    nmr.util.log.warn('loadNmrMl: nucleus not found; assuming 1H');
    nuc = '1H';
end

function nuc = cvAccessionToNucleus(acc)
%cvAccessionToNucleus  NML-3: map nmrCV accession code to nucleus string.
    accMap = { ...
        'NMR:1000710', '1H';  ...
        'NMR:1000711', '13C'; ...
        'NMR:1000712', '15N'; ...
        'NMR:1000713', '19F'; ...
        'NMR:1000714', '31P'; ...
        'NMR:1000715', '2H';  ...
        'NMR:1000716', '29Si'; ...
        'NMR:1000717', '11B'  ...
    };
    idx = strcmp(accMap(:,1), strtrim(acc));
    if any(idx)
        nuc = accMap{idx, 2};
    else
        nmr.util.log.warn('loadNmrMl: unknown nucleus accession "%s"; using "?X"', acc);
        nuc = '?X';
    end
end

function nuc = cleanNucleusName(raw)
%cleanNucleusName  Remove ^, whitespace from nucleus name.
    nuc = regexprep(strtrim(raw), '[\^]', '');
end

function bf = extractScalarParam(parentNode, tagName, unitName, convFactor)
%extractScalarParam  Extract a scalar <tag value=... unitName=...> child.
%
% convFactor converts value when unitName matches (e.g. Hz→MHz: 1e-6)
    bf   = NaN;
    list = parentNode.getElementsByTagName(tagName);
    if list.getLength() == 0
        return;
    end
    node  = list.item(0);
    val   = str2double(char(node.getAttribute('value')));
    unit  = lower(char(node.getAttribute('unitName')));
    if isnan(val)
        return;
    end
    if ~isempty(unitName) && contains(unit, lower(unitName))
        bf = val;
    else
        % Unit mismatch: apply conversion factor as fallback
        bf = val * convFactor;
    end
end

function sw_hz = extractSwHz(acqNode)
%extractSwHz  Extract sweep/spectral width in Hz from acquisitionParameterSet.
% Looks for <sweepWidth> (nmrML 1.0) or <spectralWidth>

    sw_hz = NaN;
    for tagName = {'sweepWidth', 'spectralWidth'}
        list = acqNode.getElementsByTagName(tagName{1});
        if list.getLength() == 0
            continue;
        end
        node  = list.item(0);
        val   = str2double(char(node.getAttribute('value')));
        unit  = lower(char(node.getAttribute('unitName')));
        if isnan(val)
            continue;
        end
        if contains(unit, 'hz') && ~contains(unit, 'khz') && ~contains(unit, 'mhz')
            sw_hz = val;
        elseif contains(unit, 'khz')
            sw_hz = val * 1e3;
        elseif contains(unit, 'ppm')
            % We don't have bf here yet; caller handles the NaN case
        else
            sw_hz = val;   % assume Hz
        end
        return;
    end
end

function [reVec, imVec] = decodeComplex(rawBytes, byteFormat)
%decodeComplex  Convert raw uint8 bytes → (reVec, imVec) double vectors.
%
% byteFormat:
%   'Complex128' → 8-byte double pairs (re, im) per point
%   'Complex64'  → 4-byte single pairs per point

    if strcmpi(byteFormat, 'Complex64')
        vals  = double(typecast(rawBytes, 'single'));
    else
        % Default: Complex128 (float64)
        if ~strcmpi(byteFormat, 'Complex128')
            nmr.util.log.warn('loadNmrMl: unknown byteFormat "%s"; treating as Complex128', byteFormat);
        end
        vals = typecast(rawBytes, 'double');
    end

    vals  = vals(:);
    n     = numel(vals);
    nPts  = floor(n / 2);
    reVec = vals(1 : 2 : 2*nPts);
    imVec = vals(2 : 2 : 2*nPts);
end

function rawBytes = swapEndianHalf(rawBytes, byteFormat)
%swapEndianHalf  Byte-swap for big-endian data → little-endian output.
    if strcmpi(byteFormat, 'Complex64')
        bytesPerVal = 4;
    else
        bytesPerVal = 8;
    end
    nVals = floor(numel(rawBytes) / bytesPerVal);
    rawBytes = reshape(rawBytes(1:nVals*bytesPerVal), bytesPerVal, nVals);
    rawBytes = rawBytes(end:-1:1, :);
    rawBytes = rawBytes(:);
end

function ppmVec = buildPpmAxis(sw_hz, bf, npts)
%buildPpmAxis  Build descending ppm axis (ADR-006: high → low ppm).
% Centred at 0 ppm (no referencing applied yet; ref_ppm=0).
    halfSW  = (sw_hz / bf) / 2;
    ppmVec  = linspace(halfSW, -halfSW, npts)';
end

function hdr = buildOrigHeader(acqNode, npts, byteFormat, bf, sw_hz, nucleus)
%buildOrigHeader  Store key parsed values in orig_header for provenance.
    hdr.npts       = npts;
    hdr.byteFormat = byteFormat;
    hdr.bf_MHz     = bf;
    hdr.sw_hz      = sw_hz;
    hdr.nucleus    = nucleus;
    % Store the raw XML node string for reference (first 2 KB)
    try
        hdr.xmlSnippet = char(acqNode.toString());
        if length(hdr.xmlSnippet) > 2048
            hdr.xmlSnippet = hdr.xmlSnippet(1:2048);
        end
    catch
        hdr.xmlSnippet = '';
    end
end

function history = addHistory(history, operation, params)
%addHistory  Append processing history entry.
    entry.operation = operation;
    entry.params    = params;
    entry.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS');
    if isempty(history)
        history = entry;
    else
        history(end+1) = entry;
    end
end
