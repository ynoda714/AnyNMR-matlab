function exportNmrMl(nmrData, filePath)
% nmr.io.exportNmrMl  Export nmrData to nmrML 1.0 XML format (ADR-029).
%
%   nmr.io.exportNmrMl(nmrData, filePath)
%
%   Exports 1D NMR data as nmrML (XML).
%   FID mode (proc.isFT == false):  <fidData encodingType="base64"> Complex128
%   Spectrum mode (proc.isFT == true): <spectrumData encodingType="base64">
%
%   2D data (raw.dim == 2) is not supported and will error.
%
%   Uses Complex128 (double precision) little-endian byte order.
%
% Arguments:
%   nmrData  : nmrData struct (validated)
%   filePath : char — output file path (.nmrML)
%
% Examples:
%   nmr.io.exportNmrMl(nmrData, 'output.nmrML');
%
% See also: nmr.io.loadNmrMl, nmr.io.exportJson, nmr.io.exportJcampdx

    %% ── Input validation ─────────────────────────────────────────────────────
    if ~isstruct(nmrData)
        error('nmr:io:exportNmrMl:invalidInput', 'nmrData must be a struct.');
    end
    if isfield(nmrData, 'raw') && isfield(nmrData.raw, 'dim') && nmrData.raw.dim > 1
        error('nmr:io:exportNmrMl:unsupported2D', ...
            'nmrML export supports 1D only. raw.dim=%d', nmrData.raw.dim);
    end

    parentDir = fileparts(filePath);
    if ~isempty(parentDir) && ~isfolder(parentDir)
        error('nmr:io:exportNmrMl:dirNotFound', ...
            'Parent directory does not exist: %s', parentDir);
    end

    %% ── Determine mode ───────────────────────────────────────────────────────
    isSpecMode = isfield(nmrData, 'proc') && isfield(nmrData.proc, 'isFT') && nmrData.proc.isFT;

    bf    = nmrData.params.bf;
    sw_hz = nmrData.params.sw_hz;
    nuc   = nmrData.params.nucleus;

    %% ── Extract and encode data ──────────────────────────────────────────────
    if isSpecMode
        if isfield(nmrData, 'spec') && isfield(nmrData.spec, 'data') && ~isempty(nmrData.spec.data)
            cplxVec = nmrData.spec.data(:);
        else
            error('nmr:io:exportNmrMl:noSpecData', ...
                'Spectrum mode but spec.data is empty.');
        end
        npts = numel(cplxVec);
    else
        if isfield(nmrData, 'raw') && isfield(nmrData.raw, 'fid') && ~isempty(nmrData.raw.fid)
            cplxVec = nmrData.raw.fid(:);
        else
            error('nmr:io:exportNmrMl:noFidData', ...
                'FID mode but raw.fid is empty.');
        end
        npts = numel(cplxVec);
    end

    % Complex128: interleave real/imag as double (8 bytes each), little-endian
    reVec    = real(cplxVec);
    imVec    = imag(cplxVec);
    rawBytes = zeros(npts * 16, 1, 'uint8');
    for k = 1:npts
        rBytes = typecast(reVec(k), 'uint8');   % 8 bytes
        iBytes = typecast(imVec(k), 'uint8');   % 8 bytes
        idx0   = (k-1)*16;
        rawBytes(idx0+1  : idx0+8)  = rBytes;
        rawBytes(idx0+9  : idx0+16) = iBytes;
    end

    b64str = matlab.net.base64encode(rawBytes);

    %% ── Nucleus accession ────────────────────────────────────────────────────
    nucAccession = nucleusToAccession(nuc);

    %% ── Build title ──────────────────────────────────────────────────────────
    if isfield(nmrData, 'info') && isfield(nmrData.info, 'sample_id') && ~isempty(nmrData.info.sample_id)
        titleStr = escapeXml(nmrData.info.sample_id);
    else
        [~, fname] = fileparts(filePath);
        titleStr = escapeXml(fname);
    end

    %% ── Write XML ────────────────────────────────────────────────────────────
    fh = fopen(filePath, 'w', 'n', 'UTF-8');
    if fh == -1
        error('nmr:io:exportNmrMl:openFailed', 'Cannot create file: %s', filePath);
    end
    cu = onCleanup(@() fclose(fh));

    % XML header
    fprintf(fh, '<?xml version="1.0" encoding="UTF-8"?>\n');
    fprintf(fh, '<nmrML xmlns="http://nmrml.org/schema" version="1.0.0">\n');

    % Contact / metadata
    fprintf(fh, '  <fileDescription>\n');
    fprintf(fh, '    <fileContent>\n');
    fprintf(fh, '      <cvParam accession="NMR:1000001" name="%s"/>\n', titleStr);
    fprintf(fh, '    </fileContent>\n');
    fprintf(fh, '  </fileDescription>\n');

    % Acquisition
    fprintf(fh, '  <acquisition>\n');
    fprintf(fh, '    <acquisition1D>\n');
    fprintf(fh, '      <acquisitionParameterSet\n');
    fprintf(fh, '          numberOfDataPoints="%d"\n', npts);
    fprintf(fh, '          byteFormat="Complex128"\n');
    fprintf(fh, '          byteOrderBig="false">\n');
    fprintf(fh, '        <acquisitionNucleus name="%s" accession="%s"/>\n', nuc, nucAccession);
    fprintf(fh, '        <effectiveExcitationField value="%.8f" unitName="megahertz" unitAccession="UO:0000325"/>\n', bf);
    fprintf(fh, '        <sweepWidth value="%.8f" unitName="hertz" unitAccession="UO:0000106"/>\n', sw_hz);
    fprintf(fh, '      </acquisitionParameterSet>\n');

    % Data block
    if isSpecMode
        fprintf(fh, '    </acquisition1D>\n');
        fprintf(fh, '  </acquisition>\n');
        fprintf(fh, '  <spectrumList>\n');
        fprintf(fh, '    <spectrum1D>\n');
        fprintf(fh, '      <spectrumData encodingType="base64">\n');
        fprintf(fh, '        %s\n', b64str);
        fprintf(fh, '      </spectrumData>\n');
        fprintf(fh, '    </spectrum1D>\n');
        fprintf(fh, '  </spectrumList>\n');
    else
        fprintf(fh, '      <fidData encodingType="base64">\n');
        fprintf(fh, '        %s\n', b64str);
        fprintf(fh, '      </fidData>\n');
        fprintf(fh, '    </acquisition1D>\n');
        fprintf(fh, '  </acquisition>\n');
    end

    fprintf(fh, '</nmrML>\n');
    clear cu;

    nmr.util.log.info('exportNmrMl: wrote %s (%s, %d pts)', filePath, ...
        iif(isSpecMode, 'SPECTRUM', 'FID'), npts);
end


%% ── Local helpers ────────────────────────────────────────────────────────────

function acc = nucleusToAccession(nuc)
%nucleusToAccession  Map nucleus string to nmrCV accession.
    accMap = { ...
        '1H',   'NMR:1000710'; ...
        '13C',  'NMR:1000711'; ...
        '15N',  'NMR:1000712'; ...
        '19F',  'NMR:1000713'; ...
        '31P',  'NMR:1000714'; ...
        '2H',   'NMR:1000715'; ...
        '29Si', 'NMR:1000716'; ...
        '11B',  'NMR:1000717'  ...
    };
    idx = strcmp(accMap(:,1), nuc);
    if any(idx)
        acc = accMap{idx, 2};
    else
        acc = 'NMR:1000710';   % default fallback to 1H
        nmr.util.log.warn('exportNmrMl: unknown nucleus "%s", using 1H accession', nuc);
    end
end

function s = escapeXml(raw)
%escapeXml  Escape XML special characters.
    s = strrep(raw, '&', '&amp;');
    s = strrep(s, '<', '&lt;');
    s = strrep(s, '>', '&gt;');
    s = strrep(s, '"', '&quot;');
    s = strrep(s, '''', '&apos;');
end

function out = iif(cond, trueVal, falseVal)
%iif  Inline if helper.
    if cond
        out = trueVal;
    else
        out = falseVal;
    end
end
