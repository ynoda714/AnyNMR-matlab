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

    %% ── Nucleus term ─────────────────────────────────────────────────────────
    [nucAccession, nucName] = nucleusToTerm(nuc);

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

    % Vocabularies used below
    fprintf(fh, '  <cvList>\n');
    fprintf(fh, ['    <cv id="NMRCV" fullName="Nuclear Magnetic Resonance CV" ' ...
        'version="1.1.0" URI="http://nmrml.org/cv/v1.1.0/nmrCV.owl"/>\n']);
    fprintf(fh, ['    <cv id="CHEBI" fullName="Chemical Entities of Biological Interest Ontology" ' ...
        'URI="http://purl.obolibrary.org/obo/"/>\n']);
    fprintf(fh, '  </cvList>\n');

    % Contact / metadata
    fprintf(fh, '  <fileDescription>\n');
    fprintf(fh, '    <fileContent>\n');
    fprintf(fh, ['      <cvParam cvRef="NMRCV" accession="NMR:1400165" ' ...
        'name="1D NMR acquisition parameter set"/>\n']);
    fprintf(fh, '      <userParam name="AnyNMR:title" value="%s"/>\n', titleStr);
    fprintf(fh, '    </fileContent>\n');
    fprintf(fh, '  </fileDescription>\n');

    % Acquisition
    fprintf(fh, '  <acquisition>\n');
    fprintf(fh, '    <acquisition1D>\n');
    fprintf(fh, '      <acquisitionParameterSet\n');
    fprintf(fh, '          numberOfDataPoints="%d"\n', npts);
    fprintf(fh, '          byteFormat="Complex128"\n');
    fprintf(fh, '          byteOrderBig="false">\n');
    fprintf(fh, '        <acquisitionNucleus cvRef="CHEBI" accession="%s" name="%s"/>\n', ...
        nucAccession, escapeXml(nucName));
    fprintf(fh, '        <effectiveExcitationField value="%.8f" unitName="megahertz" unitAccession="UO:0000325"/>\n', bf);
    fprintf(fh, '        <sweepWidth value="%.8f" unitName="hertz" unitAccession="UO:0000106"/>\n', sw_hz);
    % AnyNMR values with no standard element (ADR-029 rev.2)
    writeUserParam(fh, 'ref_ppm', nmrData.params.ref_ppm);
    if isfield(nmrData.params, 'grpdly')
        writeUserParam(fh, 'grpdly', nmrData.params.grpdly);
    end
    if isSpecMode
        % The axis itself, so that a cropped range is read back as it was
        writeUserParam(fh, 'ppm_first', nmrData.spec.ppm(1));
        writeUserParam(fh, 'ppm_last',  nmrData.spec.ppm(end));
    end
    for flag = {'grpdly_corrected', 'first_point_corr_skip'}
        if isfield(nmrData.proc, flag{1})
            writeUserParam(fh, flag{1}, nmrData.proc.(flag{1}));
        end
    end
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

function writeUserParam(fh, name, value)
%writeUserParam  Write one AnyNMR value as a userParam element.
    fprintf(fh, '        <userParam name="AnyNMR:%s" value="%.15g"/>\n', name, value);
end

function [acc, name] = nucleusToTerm(nuc)
%nucleusToTerm  ChEBI term of a nucleus (ADR-029 rev.3).
% 1H uses the term of the official nmrML examples (hydrogen atom).
    terms = { ...
        '1H',   'CHEBI_49637', 'hydrogen atom'; ...
        '2H',   'CHEBI_29237', 'deuterium atom'; ...
        '11B',  'CHEBI_52451', 'boron-11 atom'; ...
        '13C',  'CHEBI_36928', 'carbon-13 atom'; ...
        '15N',  'CHEBI_36934', 'nitrogen-15 atom'; ...
        '19F',  'CHEBI_36940', 'fluorine-19 atom'; ...
        '29Si', 'CHEBI_37974', 'silicon-29 atom'; ...
        '31P',  'CHEBI_37971', 'phosphorus-31 atom' ...
    };
    idx = strcmp(terms(:,1), nuc);
    if any(idx)
        acc  = terms{idx, 2};
        name = terms{idx, 3};
    else
        % No term known: leave the accession empty and keep the nucleus as name
        acc  = '';
        name = nuc;
        nmr.util.log.warn('exportNmrMl: no ChEBI term for nucleus "%s"', nuc);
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
