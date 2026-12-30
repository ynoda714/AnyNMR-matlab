function exportJcampdx(nmrData, filePath)
% nmr.io.exportJcampdx  Export nmrData to JCAMP-DX 5.01 format (ADR-029).
%
%   nmr.io.exportJcampdx(nmrData, filePath)
%
%   Exports 1D NMR data as JCAMP-DX 5.01 (AFFN plain ASCII).
%   FID mode (proc.isFT == false):  ##DATA TYPE= NMR FID  (real/imag interleaved)
%   Spectrum mode (proc.isFT == true): ##DATA TYPE= NMR SPECTRUM (real part only)
%
%   2D data (raw.dim == 2) is not supported and will error.
%
%   Round-trip: loadJcampDx(exportJcampdx(nmrData, f)) should preserve
%   bf, sw_hz, nucleus, npts, and ppm within floating-point tolerance.
%
% Arguments:
%   nmrData  : nmrData struct (validated)
%   filePath : char — output file path (.jdx, .dx, .jcamp)
%
% Examples:
%   nmr.io.exportJcampdx(nmrData, 'output.jdx');
%
% See also: nmr.io.loadJcampDx, nmr.io.exportJson, nmr.io.exportNmrMl

    %% ── Input validation ─────────────────────────────────────────────────────
    if ~isstruct(nmrData)
        error('nmr:io:exportJcampdx:invalidInput', 'nmrData must be a struct.');
    end
    if isfield(nmrData, 'raw') && isfield(nmrData.raw, 'dim') && nmrData.raw.dim > 1
        error('nmr:io:exportJcampdx:unsupported2D', ...
            'JCAMP-DX export supports 1D only. raw.dim=%d', nmrData.raw.dim);
    end

    parentDir = fileparts(filePath);
    if ~isempty(parentDir) && ~isfolder(parentDir)
        error('nmr:io:exportJcampdx:dirNotFound', ...
            'Parent directory does not exist: %s', parentDir);
    end

    %% ── Determine mode ───────────────────────────────────────────────────────
    isSpecMode = isfield(nmrData, 'proc') && isfield(nmrData.proc, 'isFT') && nmrData.proc.isFT;

    bf    = nmrData.params.bf;
    sw_hz = nmrData.params.sw_hz;
    nuc   = nmrData.params.nucleus;
    npts  = nmrData.params.npts;

    %% ── Extract data ─────────────────────────────────────────────────────────
    if isSpecMode
        % Spectrum mode
        if isfield(nmrData, 'spec') && isfield(nmrData.spec, 'data') && ~isempty(nmrData.spec.data)
            yData = real(nmrData.spec.data(:));
        else
            error('nmr:io:exportJcampdx:noSpecData', ...
                'Spectrum mode but spec.data is empty.');
        end
        dataType = 'NMR SPECTRUM';
        npts     = numel(yData);

        % X axis in Hz from the ppm reference (X / bf is the ppm value).
        % spec.hz is measured from the carrier, so it is not used here.
        xData  = nmrData.spec.ppm(:) * bf;
        xUnits = 'HZ';
    else
        % FID mode
        if isfield(nmrData, 'raw') && isfield(nmrData.raw, 'fid') && ~isempty(nmrData.raw.fid)
            fidVec = nmrData.raw.fid(:);
        else
            error('nmr:io:exportJcampdx:noFidData', ...
                'FID mode but raw.fid is empty.');
        end
        % Interleave real and imaginary parts
        rePart = real(fidVec);
        imPart = imag(fidVec);
        yData  = zeros(2 * numel(fidVec), 1);
        yData(1:2:end) = rePart;
        yData(2:2:end) = imPart;
        dataType = 'NMR FID';

        % X axis is time (s)
        dt = 1.0 / sw_hz;
        xData  = (0 : numel(fidVec)-1)' * dt;
        npts   = numel(fidVec);
        xUnits = 'SECONDS';
    end

    firstX = xData(1);
    lastX  = xData(end);

    %% ── Build title ──────────────────────────────────────────────────────────
    if isfield(nmrData, 'info') && isfield(nmrData.info, 'sample_id') && ~isempty(nmrData.info.sample_id)
        titleStr = nmrData.info.sample_id;
    else
        [~, fname] = fileparts(filePath);
        titleStr = fname;
    end

    %% ── Write JCAMP-DX ──────────────────────────────────────────────────────
    fh = fopen(filePath, 'w', 'n', 'UTF-8');
    if fh == -1
        error('nmr:io:exportJcampdx:openFailed', 'Cannot create file: %s', filePath);
    end
    cu = onCleanup(@() fclose(fh));

    % Header LDRs
    fprintf(fh, '##TITLE= %s\n', titleStr);
    fprintf(fh, '##JCAMP-DX= 5.01\n');
    fprintf(fh, '##DATA TYPE= %s\n', dataType);
    fprintf(fh, '##ORIGIN= AnyNMR\n');
    fprintf(fh, '##OWNER= public domain\n');
    fprintf(fh, '##.OBSERVE FREQUENCY= %.8f\n', bf);
    fprintf(fh, '##.OBSERVE NUCLEUS= ^%s\n', nuc);
    if ~isSpecMode
        fprintf(fh, '##.SWEEP WIDTH= %.8f\n', sw_hz);
    end
    fprintf(fh, '##XUNITS= %s\n', xUnits);
    fprintf(fh, '##YUNITS= ARBITRARY UNITS\n');
    fprintf(fh, '##NPOINTS= %d\n', npts);
    fprintf(fh, '##FIRSTX= %.14g\n', firstX);
    fprintf(fh, '##LASTX= %.14g\n', lastX);
    fprintf(fh, '##XFACTOR= 1.0\n');
    fprintf(fh, '##YFACTOR= 1.0\n');

    % AnyNMR values with no standard label (ADR-029 rev.2)
    fprintf(fh, '##$ANYNMR_REF_PPM= %.15g\n', nmrData.params.ref_ppm);
    if isfield(nmrData.params, 'grpdly')
        fprintf(fh, '##$ANYNMR_GRPDLY= %.15g\n', nmrData.params.grpdly);
    end
    for flag = {'grpdly_corrected', 'first_point_corr_skip'}
        if isfield(nmrData.proc, flag{1})
            fprintf(fh, '##$ANYNMR_%s= %d\n', upper(flag{1}), nmrData.proc.(flag{1}));
        end
    end

    % Data block (AFFN: X Y1 Y2 ... per line, 5 values per row for readability)
    if isSpecMode
        fprintf(fh, '##XYDATA= (X++(Y..Y))\n');
        valuesPerLine = 5;
        for i = 1:valuesPerLine:npts
            iEnd = min(i + valuesPerLine - 1, npts);
            fprintf(fh, '%.14g', xData(i));
            for j = i:iEnd
                fprintf(fh, ' %.14g', yData(j));
            end
            fprintf(fh, '\n');
        end
    else
        % FID: write real,imag pairs. X_check is the time for each complex point.
        fprintf(fh, '##XYDATA= (X++(Y..Y))\n');
        valuesPerLine = 10;   % 5 complex points = 10 real values
        nComplex = npts;
        for i = 1:nComplex
            iY = (i-1)*2 + 1;
            if mod(i-1, 5) == 0
                if i > 1
                    fprintf(fh, '\n');
                end
                fprintf(fh, '%.14g', xData(i));
            end
            fprintf(fh, ' %.14g %.14g', yData(iY), yData(iY+1));
        end
        fprintf(fh, '\n');
    end

    fprintf(fh, '##END=\n');
    clear cu;

    nmr.util.log.info('exportJcampdx: wrote %s (%s, %d pts)', filePath, dataType, npts);
end
