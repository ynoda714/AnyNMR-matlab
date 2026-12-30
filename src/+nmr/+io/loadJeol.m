function nmrData = loadJeol(dataPath)
% nmr.io.loadJeol - Load JEOL NMR data from .jdf file
%
% Usage:
%   nmrData = nmr.io.loadJeol('path/to/sample.jdf');
%   nmrData = nmr.io.loadJeol('path/to/folder/');   % auto-detects *.jdf inside
%
% Input:
%   dataPath - Path to a .jdf file, or a folder containing one .jdf file.
%
% Output:
%   nmrData - Standard nmrData structure (see docs/function_reference.md)
%
% JEOL Delta (.jdf) binary format support:
%   File signature verified at load time; byte order determined from file header.
%   Acquisition parameters (carrier frequency, sweep width, nucleus, solvent,
%   data point count) are extracted from named parameter blocks in the file header.
%   For 1D data the data region holds all real samples followed by all
%   imaginary samples. 2D and arrayed data are stored as submatrices (tiles);
%   see readJdfSections.
%   The group delay of the digital filter is computed from the filter
%   parameters (digital_filter, orders, factors) and the FID is shifted left
%   by the rounded number of points; params.grpdly keeps the fraction. With
%   digital_filter other than TRUE the delay is 0. When the parameters are
%   missing or unreadable the delay is also 0 and the warning
%   nmr:io:loadJeol:filterUnknown is raised.
%   This implementation was derived from analysis of publicly available JEOL data
%   files for interoperability purposes.
%
% See also: nmr.io.loadBruker, nmr.io.loadVarian, nmr.io.loadJcampDx,
%           nmr.io.loadNmrMl, nmr.io.validateNmrData

    dataPath = char(dataPath);

    % --- Resolve file path ---
    if isfolder(dataPath)
        jdfFiles = dir(fullfile(dataPath, '*.jdf'));
        if isempty(jdfFiles)
            error('nmr:io:loadJeol:noJdf', ...
                'No .jdf file found in folder: %s', dataPath);
        end
        if numel(jdfFiles) > 1
            nmr.util.log.warn('Multiple .jdf files found; loading first: %s', jdfFiles(1).name);
        end
        dataPath = fullfile(dataPath, jdfFiles(1).name);
    end

    if ~isfile(dataPath)
        error('nmr:io:loadJeol:notFound', 'File not found: %s', dataPath);
    end

    [~, ~, ext] = fileparts(dataPath);
    if ~strcmpi(ext, '.jdf')
        error('nmr:io:loadJeol:invalidExt', ...
            'Expected .jdf extension, got "%s": %s', ext, dataPath);
    end

    % --- Parse header (named parameter block format) ---
    params = parseJdfHeader(dataPath);

    if params.is_arrayed
        nmr.util.log.debug( ...
            'JDF header parsed (arrayed): BF=%.6f MHz, SW=%.2f Hz, nF2=%d, nF1=%d, nucleus=%s', ...
            params.bf, params.sw_hz, params.nF2_arr, params.nF1_arr, params.nucleus);
    elseif params.is2D
        nmr.util.log.debug( ...
            'JDF header parsed (2D): BF=%.6f MHz, SW_F2=%.2f Hz, nF2=%d, SW_F1=%.2f Hz, nF1=%d, nucleus=%s', ...
            params.bf, params.sw_hz, params.nF2, params.sw2_hz, params.nF1, params.nucleus);
    else
        nmr.util.log.debug('JDF header parsed: BF=%.6f MHz, SW=%.2f Hz, npts=%d, nucleus=%s', ...
            params.bf, params.sw_hz, params.npts, params.nucleus);
    end

    if params.is_arrayed
        nmrData = buildJeolArrayed(dataPath, params);
    elseif params.is2D
        nmrData = buildJeol2D(dataPath, params);
    else
        nmrData = buildJeol1D(dataPath, params);
    end
end

% ====================================================================
%  buildJeol1D - Build nmrData struct for 1D JEOL JDF
% ====================================================================
function nmrData = buildJeol1D(dataPath, params)
    % --- Read FID binary ---
    fidClean = readJdfFid(dataPath, params);
    nmr.util.log.debug('JDF FID read: %d complex pts', size(fidClean, 1));

    % --- GRPDLY-01a: Apply digital filter group delay correction ---
    [fidClean, grpdlyApplied] = correctGrpdly(fidClean, params.grpdly);

    nComplexPts = size(fidClean, 1);
    actualAt = nComplexPts / params.sw_hz;

    % --- Build nmrData ---
    % raw
    % JEOL-FID-01: JEOL stores quadrature with inverted imaginary sign convention
    % (imaginary part = -sin rather than +sin), which reverses the carrier-relative
    % frequency axis. Conjugating the FID corrects this so that downfield signals
    % appear at positive carrier-relative Hz (standard NMR convention).
    nmrData.raw.fid     = conj(fidClean);
    nmrData.raw.dim     = 1;
    nmrData.raw.time    = (0:nComplexPts-1)' / params.sw_hz;
    nmrData.raw.nblocks = 1;
    nmrData.raw.ntraces = 1;

    % spec (empty until processing)
    nmrData.spec = struct();

    % params
    nmrData.params.bf      = params.bf;
    nmrData.params.sw_hz   = params.sw_hz;
    nmrData.params.npts    = nComplexPts;
    nmrData.params.nucleus = normalizeJeolNucleus(params.nucleus);
    if isfinite(params.x_offset_ppm)
        nmrData.params.ref_ppm = params.x_offset_ppm;
        nmr.util.log.info('JDF 1D x_offset=%g ppm applied as ref_ppm (CAL-01x)', ...
            params.x_offset_ppm);
    else
        nmrData.params.ref_ppm = 0;
    end
    nmrData.params.at      = actualAt;
    nmrData.params.grpdly  = params.grpdly;

    if ~isempty(params.solvent)
        nmrData.params.solvent = params.solvent;
    end

    % proc
    nmrData.proc.isFT              = false;
    nmrData.proc.isPhased          = false;
    nmrData.proc.ph0               = 0;
    nmrData.proc.ph1               = 0;
    nmrData.proc.grpdly_corrected    = grpdlyApplied;  % GRPDLY-01a
    % The digital filter makes the first point left after the shift roughly half
    % of the signal already, so doFFT must not halve it again. Without a shift
    % the first point is at t = 0 and the usual correction applies.
    nmrData.proc.first_point_corr_skip = grpdlyApplied;  % S03-T3

    % info
    nmrData.info.vendor           = 'JEOL';
    nmrData.info.source_path      = dataPath;
    nmrData.info.orig_header      = params;
    % CAL-01f / CAL-01x: carrier_relative = true when ppm axis is still carrier-referenced
    % (no x_offset in context; ppm = 0 at carrier). Set to false when x_offset has been
    % applied as ref_ppm so the axis is already standard-referenced (JEOL-FID-01).
    nmrData.info.carrier_relative = ~isfinite(params.x_offset_ppm);

    % --- Validate ---
    nmr.io.validateNmrData(nmrData);

    nmr.util.log.info('JEOL data loaded: %s (%d pts, %s, %.1f MHz) [grpdly=%.3f]', ...
        dataPath, nmrData.params.npts, nmrData.params.nucleus, params.bf, params.grpdly);
end

% ====================================================================
%  buildJeol2D - Build nmrData struct for 2D JEOL JDF
% ====================================================================
function nmrData = buildJeol2D(dataPath, params)
    % --- Read 2D FID matrix ---
    sections = readJdfSections(dataPath, params);
    if numel(sections) == 4
        % (complex, complex): echo (sections 1, 2) and anti-echo (3, 4).
        % Columns are interleaved echo / anti-echo as doFFT2D expects.
        echo      = complex(sections{1}, sections{2});
        antiEcho  = complex(sections{3}, sections{4});
        nIncr     = size(echo, 2);
        fidMatrix = complex(zeros(size(echo, 1), 2 * nIncr));
        fidMatrix(:, 1:2:end) = echo;
        fidMatrix(:, 2:2:end) = antiEcho;
        fnmode    = 'Echo-AntiEcho';
    else
        % (real_complex, real_complex): one complex matrix, N-type in F1
        fidMatrix = complex(sections{1}, sections{2});
        nIncr     = size(fidMatrix, 2);
        fnmode    = 'QF-N';
    end
    [nF2actual, nF1actual] = size(fidMatrix);
    nmr.util.log.debug('JDF 2D FID read: %d x %d (F2 x F1)', nF2actual, nF1actual);

    % --- GRPDLY-01b: Apply digital filter group delay correction (F2 direction only) ---
    [fidMatrix, grpdlyApplied] = correctGrpdly(fidMatrix, params.grpdly);

    % F2 time axis (acquisition dimension)
    time_f2 = (0:nF2actual-1)' / params.sw_hz;

    % F1 time axis (evolution dimension): sw2_hz is F1 spectral width
    time_f1 = (0:nIncr-1) / params.sw2_hz;

    % F1 BF in MHz (F1 carrier frequency block is stored in Hz)
    bf2_mhz = params.bf2_hz / 1e6;
    % Fallback: if F1 carrier frequency is absent or zero, distinguish homo/heteronuclear
    if isnan(bf2_mhz) || bf2_mhz <= 0
        isHetero = ~strcmp(params.nucleus, params.nucleus2);
        if isHetero
            % Heteronuclear (HSQC/HMBC): F1 and F2 operate at different frequencies.
            % Using F2 BF as F1 BF would give a fundamentally wrong F1 ppm axis.
            error('nmr:io:loadJeol:missingF1BF', ...
                ['JDF 2D: F1 carrier frequency not found in header, ' ...
                 'but F1/F2 nuclei differ (%s vs %s). ' ...
                 'Cannot construct a valid F1 ppm axis for a heteronuclear experiment.'], ...
                params.nucleus2, params.nucleus);
        else
            % Homonuclear (COSY/TOCSY/NOESY): F1 BF == F2 BF is physically correct.
            bf2_mhz = params.bf;
            nmr.util.log.warn( ...
                'JDF 2D: F1 carrier frequency not found; using F2 BF (%.4f MHz) for F1 [homonuclear: %s]', ...
                bf2_mhz, params.nucleus);
        end
    end

    % raw
    % JEOL-FID-01: conjugate to correct JEOL imaginary sign convention
    nmrData.raw.fid     = conj(fidMatrix);
    nmrData.raw.dim     = 2;
    nmrData.raw.time    = time_f2;
    nmrData.raw.time2   = time_f1;
    nmrData.raw.nblocks = nF1actual;
    nmrData.raw.ntraces = 1;

    % spec (empty until processing)
    nmrData.spec = struct();

    % params (F2 = direct/acquisition dimension)
    nmrData.params.bf      = params.bf;
    nmrData.params.sw_hz   = params.sw_hz;
    nmrData.params.npts    = nF2actual;
    nmrData.params.nucleus = normalizeJeolNucleus(params.nucleus);
    if isfinite(params.x_offset_ppm)
        nmrData.params.ref_ppm = params.x_offset_ppm;
        nmr.util.log.info('JDF 2D x_offset=%g ppm applied as ref_ppm (F2) (CAL-01x)', ...
            params.x_offset_ppm);
    else
        nmrData.params.ref_ppm = 0;
    end
    nmrData.params.at      = nF2actual / params.sw_hz;

    if ~isempty(params.solvent)
        nmrData.params.solvent = params.solvent;
    end

    % params.*_f1 (F1 = indirect/evolution dimension)
    nmrData.params.bf_f1      = bf2_mhz;
    nmrData.params.sw_hz_f1   = params.sw2_hz;
    nmrData.params.npts_f1    = nF1actual;
    nmrData.params.ni_f1      = nF1actual;
    nmrData.params.nucleus_f1 = normalizeJeolNucleus(params.nucleus2);
    if isfinite(params.y_offset_ppm)
        nmrData.params.ref_ppm_f1 = params.y_offset_ppm;
    else
        nmrData.params.ref_ppm_f1 = 0;
    end
    nmrData.params.fnmode_f1  = fnmode;  % 'QF-N' or 'Echo-AntiEcho' (ADR-034)
    nmrData.params.dtype_2d   = params.layout.precision;  % 'float32' or 'float64'

    % proc
    nmrData.proc.isFT              = false;
    nmrData.proc.isPhased          = false;
    nmrData.proc.ph0               = 0;
    nmrData.proc.ph1               = 0;
    nmrData.proc.grpdly_corrected  = grpdlyApplied;  % GRPDLY-01b
    % F2 only: doFFT2D still halves the first point in F1 (ADR-002 rev.2)
    nmrData.proc.first_point_corr_skip = grpdlyApplied;

    % info
    nmrData.info.vendor           = 'JEOL';
    nmrData.info.source_path      = dataPath;
    nmrData.info.orig_header      = params;
    % CAL-01f/CAL-01x: false only when both axes are standard-referenced
    nmrData.info.carrier_relative = ...
        ~(isfinite(params.x_offset_ppm) && isfinite(params.y_offset_ppm));

    % --- Validate ---
    nmr.io.validateNmrData(nmrData);

    nmr.util.log.info('JEOL 2D data loaded: %s (%dx%d pts, F2=%s %.1f MHz, F1=%s %.1f MHz)', ...
        dataPath, nF2actual, nF1actual, ...
        nmrData.params.nucleus, params.bf, ...
        nmrData.params.nucleus_f1, bf2_mhz);
end

% ====================================================================
%  buildJeolArrayed - Build nmrData struct for arrayed JEOL JDF (J-03)
% ====================================================================
function nmrData = buildJeolArrayed(dataPath, params)
% Reads nF1_arr independently acquired FIDs from an old-format JEOL JDF
% (T1/T2 inversion recovery, DOSY-prep arrayed experiments).
%
% Storage layout: each of the nF1_arr blocks contains real samples followed
% by imaginary samples for nF2 complex points.
%
% Output: nmrData.raw.fid is (nF2 x nF1_arr) complex double matrix.
%   dim=1 with nblocks=nF1_arr (each column = one FID at one arrayed delay).

    if params.layout.ndim == 2
        % Tiled 2-D storage: real and imaginary sections
        sections  = readJdfSections(dataPath, params);
        fidMatrix = complex(sections{1}, sections{2});
        [nF2, nF1] = size(fidMatrix);
        params.nF1_arr = nF1;
    else
        nF1 = params.nF1_arr;
        nF2 = params.nF2_arr;

        % --- Read arrayed FIDs (float64) ---
        fh = fopen(dataPath, 'rb', dataByteOrder(params.endian));
        if fh == -1
            error('nmr:io:loadJeol:cantOpen', 'Cannot open arrayed JDF from: %s', dataPath);
        end
        c = onCleanup(@() fclose(fh));

        fseek(fh, params.data_off_arr, 'bof');
        nTotal = nF1 * nF2 * 2;
        rawData = fread(fh, nTotal, 'float64');

        if numel(rawData) < nTotal
            error('nmr:io:loadJeol:truncatedArrayed', ...
                'Arrayed JDF FID truncated: expected %d float64, got %d', ...
                nTotal, numel(rawData));
        end

        % Each FID stored as re[nF2] + im[nF2] sequentially
        raw2d     = reshape(rawData, nF2 * 2, nF1);  % (2*nF2) x nF1
        fidMatrix = complex(raw2d(1:nF2, :), raw2d(nF2+1:end, :));
    end

    nmr.util.log.debug('JDF arrayed: read %d FIDs x %d pts (float64)', nF1, nF2);

    % --- Sanity: detect garbage-tail columns (|v| >> expected) ---
    colMax = max(abs(fidMatrix), [], 1);
    finiteMax = colMax(isfinite(colMax));
    if ~isempty(finiteMax)
        normalMax = prctile(finiteMax, 90);
        if normalMax < eps; normalMax = 1; end
        badCols = ~isfinite(colMax) | (colMax > normalMax * 1e6);
        if any(badCols)
            nmr.util.log.warn( ...
                'JDF arrayed: %d corrupted FID column(s) zeroed (excess amplitude)', ...
                sum(badCols));
            fidMatrix(:, badCols) = 0;
        end
    end

    % --- GRPDLY correction (digital filter, if applicable) ---
    [fidMatrix, grpdlyApplied] = correctGrpdly(fidMatrix, params.grpdly);

    actualAt = nF2 / params.sw_hz;

    % --- Build nmrData ---
    % raw (dim=1 multi-block: each column is one FID at one arrayed delay)
    % JEOL-FID-01: conjugate to correct JEOL imaginary sign convention
    nmrData.raw.fid     = conj(fidMatrix);  % nF2 x nF1 complex
    nmrData.raw.dim     = 1;
    nmrData.raw.time    = (0:nF2-1)' / params.sw_hz;
    nmrData.raw.nblocks = nF1;
    nmrData.raw.ntraces = 1;

    % spec (empty until processing)
    nmrData.spec = struct();

    % params
    nmrData.params.bf      = params.bf;
    nmrData.params.sw_hz   = params.sw_hz;
    nmrData.params.npts    = nF2;
    nmrData.params.nucleus = normalizeJeolNucleus(params.nucleus);
    if isfinite(params.x_offset_ppm)
        nmrData.params.ref_ppm = params.x_offset_ppm;
    else
        nmrData.params.ref_ppm = 0;
    end
    nmrData.params.at      = actualAt;
    nmrData.params.grpdly  = params.grpdly;
    nmrData.params.nblocks = nF1;   % number of arrayed FIDs

    if ~isempty(params.solvent)
        nmrData.params.solvent = params.solvent;
    end

    % proc
    nmrData.proc.isFT              = false;
    nmrData.proc.isPhased          = false;
    nmrData.proc.ph0               = 0;
    nmrData.proc.ph1               = 0;
    nmrData.proc.grpdly_corrected  = grpdlyApplied;
    nmrData.proc.first_point_corr_skip = grpdlyApplied;  % ADR-002 rev.2

    % info
    nmrData.info.vendor           = 'JEOL';
    nmrData.info.source_path      = dataPath;
    nmrData.info.orig_header      = params;
    nmrData.info.carrier_relative = ~isfinite(params.x_offset_ppm);  % CAL-01f/CAL-01x

    % --- DOSY-D4: Attach gradient/diffusion parameters (ADR-030) ---
    % Attempt attachment for all arrayed JEOL JDF:
    %   - If experiment_tag indicates DOSY, or companion gradient file found,
    %     or gradient amplitude header block found, raw.grad / dosy_delta / dosy_Delta are set.
    %   - Otherwise logs a debug message and proceeds without DOSY fields.
    nmrData = attachJeolDosyParams(nmrData, dataPath, params);

    % --- Validate ---
    nmr.io.validateNmrData(nmrData);

    nmr.util.log.info( ...
        'JEOL arrayed data loaded: %s (%d FIDs x %d pts, %s, %.1f MHz)', ...
        dataPath, nF1, nF2, nmrData.params.nucleus, params.bf);
end

%% ====================================================================
%  parseJdfHeader - Read magic/flags and scan named 64-byte param blocks
%  ====================================================================
function params = parseJdfHeader(filepath)
% Reads the JEOL Delta JDF header by:
%   1) Checking file signature and byte order flag
%   2) Reading fixed binary header fields (always big-endian):
%        data_points[0] -- authoritative FID complex point count
%        data_start     -- authoritative byte offset of FID data
%   3) Reading the context block (pulse-program text) after the FID data for
%      the spectrum centre (x_offset), used when the parameter table has none
%   4) Scanning named parameter blocks for acquisition parameters:
%      carrier frequency, spectral width, nucleus, solvent, 2D dims.
%   5) Overriding param-block-derived npts and 1D data_offset with binary
%      header values (Step 2 > Step 4).
%   6) Reading the parameter table, which also holds the digital filter
%      parameters that give the group delay
%
% Background (S03-T1): A named parameter block stores the scan accumulation
% count, NOT the FID complex point count. The authoritative FID length is
% read from the fixed binary header.
%
% The DECIMATION_REG block stores the X90 pulse width (us), and the r:/g: text
% of the pulse program does not give the group delay; neither is used.

    d = dir(filepath);
    filesize = d.bytes;

    % --- Pass 1: magic + single-byte fields (raw bytes, no byte-order issue) ---
    fh = fopen(filepath, 'rb');
    if fh == -1
        error('nmr:io:loadJeol:cantOpen', 'Cannot open file: %s', filepath);
    end
    magicBytes = fread(fh, 8, '*uint8')';
    endianByte = fread(fh, 1, '*uint8');
    majVer     = fread(fh, 1, '*uint8');
    minVer     = fread(fh, 1, '*uint8');
    fclose(fh);

    magic = char(magicBytes);
    if ~strcmp(magic, 'JEOL.NMR')
        error('nmr:io:loadJeol:invalidMagic', ...
            'Invalid JDF magic: expected "JEOL.NMR", got "%s"', magic);
    end
    if ~ismember(double(endianByte), [0, 1])
        error('nmr:io:loadJeol:invalidEndian', ...
            'Invalid endian byte: %d (expected 0=BE or 1=LE)', double(endianByte));
    end

    % --- Pass 0: Read fixed binary header ---
    % The fixed binary header (always big-endian) contains authoritative values
    % for FID point count, data start offset, and total data length.
    % These take precedence over named parameter block values when present.
    binhdr_npts        = 0;
    binhdr_data_start  = 0;
    binhdr_data_length = 0;   % authoritative 2D FID byte count from binary header
    if filesize >= 1296    % minimum size to contain all fixed header fields
        fh_be = fopen(filepath, 'rb', 'ieee-be');
        if fh_be ~= -1
            fseek(fh_be, 176, 'bof');
            val_npts = fread(fh_be, 1, 'uint32');
            fseek(fh_be, 1284, 'bof');
            val_ds   = fread(fh_be, 1, 'uint32');
            fseek(fh_be, 1292, 'bof');
            val_dl   = fread(fh_be, 1, 'uint32');
            fclose(fh_be);
            if numel(val_npts) == 1 && val_npts > 0 && val_npts < 1e7 && ...
                    numel(val_ds) == 1 && val_ds > 0 && val_ds < filesize
                binhdr_npts       = double(val_npts);
                binhdr_data_start = double(val_ds);
                nmr.util.log.debug( ...
                    'JDF binary header: data_points=%d, data_start=%d', ...
                    binhdr_npts, binhdr_data_start);
            end
            if numel(val_dl) == 1 && val_dl > 0 && val_dl < filesize
                binhdr_data_length = double(val_dl);
                nmr.util.log.debug('JDF binary header: data_length=%d', binhdr_data_length);
            end
        end
    end

    layout = readJdfLayout(filepath, filesize);

    % --- Pass 0b: Read the context block for the spectrum centre ---
    ctx_x_offset_ppm = NaN;     % NaN until parsed from context block (CAL-01x)
    y_offset_ppm = NaN;         % F1 centre (2D), from the parameter table
    if binhdr_npts > 0 && binhdr_data_start > 0
        if layout.ndim == 2 && layout.data_length > 0
            ctx_start_off = binhdr_data_start + layout.data_length;
        else
            ctx_start_off = binhdr_data_start + double(binhdr_npts) * 2 * 8;
        end
        if ctx_start_off > 0 && ctx_start_off < filesize
            ctx_read_len = min(filesize - ctx_start_off, 30000);
            fh_ctx = fopen(filepath, 'rb');
            if fh_ctx ~= -1
                fseek(fh_ctx, ctx_start_off, 'bof');
                ctx_raw  = fread(fh_ctx, ctx_read_len, '*uint8');
                fclose(fh_ctx);
                % Keep only printable ASCII to avoid binary garbage
                ctx_text = char(ctx_raw(ctx_raw >= 32 & ctx_raw < 128)');
                % CAL-01x: Parse spectrum window center offset (ppm relative to standard
                % chemical shift reference: TMS for 1H/13C, CFCl3 for 19F).
                % Used as ref_ppm when the parameter table has no X_OFFSET.
                tok_xoff = regexp(ctx_text, ...
                    'x_offset\s*=>\s*(-?\d+\.?\d*)\s*\[ppm\]', 'tokens', 'once');
                if ~isempty(tok_xoff)
                    ctx_x_offset_ppm = str2double(tok_xoff{1});
                    nmr.util.log.debug( ...
                        'JDF context block: x_offset=%g ppm (ref_ppm origin)', ...
                        ctx_x_offset_ppm);
                end
            end
        end
    end

    % --- Pass 2: scan named 64-byte parameter blocks ---
    scan = scanParamBlocks(filepath, filesize);

    % --- J-03: Detect old-format arrayed JEOL JDF ---
    % Old JEOL Delta format (T1/T2 arrayed experiments) stores:
    %   x_offset  = carrier offset in kHz  (NOT BF in Hz)
    %   y_offset  = BF in MHz              (NOT empty as in standard 2D JDF)
    %   y_freq    = SW in kHz              (standard JDF uses Hz)
    %   x_points  = nF1 - 1               (number of arrayed increments)
    % Detection: X_OFFSET found but < 1e7 Hz (wrong range), Y_OFFSET > 1 (MHz), no TOTAL_SCANS,
    %            AND X_POINTS block present (x_points_u32 > 0).
    %            Without X_POINTS, the file is a standard 2D experiment (e.g., HSQC), not arrayed.
    isOldFormat = (~isnan(scan.bf_hz) && scan.bf_hz < 1e7) && ...
                  (~isnan(scan.bf2_hz) && scan.bf2_hz > 1) && ...
                  (scan.npts == 0) && ...
                  (~isnan(scan.sw2_hz) && scan.sw2_hz > 0) && ...
                  (scan.x_points_u32 > 0);
    if layout.ndim == 2
        % The header tells the shape; a real F1 axis means arrayed FIDs.
        % (complex, complex) is always a plane: the named-block scan behind
        % isOldFormat can read a converted HSQC as a legacy arrayed file
        scan.is_arrayed   = (isOldFormat && ~isequal(layout.axis, [3 3])) || ...
                            layout.axis(2) == 1;
        scan.nF2_arr      = layout.valid(1) * scan.is_arrayed;
        scan.nF1_arr      = layout.valid(2) * scan.is_arrayed;
        scan.data_off_arr = binhdr_data_start * scan.is_arrayed;
    elseif isOldFormat
        scan.bf_hz  = scan.bf2_hz * 1e6;    % Y_OFFSET MHz -> Hz
        scan.sw_hz  = scan.sw2_hz * 1e3;    % Y_FREQ kHz -> Hz
        nF1_arr     = scan.x_points_u32 + 1;
        if nF1_arr < 2
            error('nmr:io:loadJeol:badArrayedF1', ...
                'Old-format JDF: x_points=%d -> nF1=%d (need >=2) in: %s', ...
                scan.x_points_u32, nF1_arr, filepath);
        end
        dataOff_arr = scan.last_block_off + 64;
        nDataFloat64 = (filesize - dataOff_arr) / 8;
        nF2_arr = nDataFloat64 / (nF1_arr * 2);
        if abs(nF2_arr - round(nF2_arr)) > 1e-6 || nF2_arr < 2
            error('nmr:io:loadJeol:badArrayedF2', ...
                ['Old-format JDF: filesize=%d, dataOff=%d, nF1=%d -> nF2=%.2f (not integer). ' ...
                 'File may be truncated or format unknown.'], ...
                filesize, dataOff_arr, nF1_arr, nF2_arr);
        end
        nF2_arr = round(nF2_arr);
        scan.npts       = nF2_arr;
        scan.is_arrayed = true;
        scan.nF1_arr    = nF1_arr;
        scan.nF2_arr    = nF2_arr;
        scan.data_off_arr = dataOff_arr;
    else
        scan.is_arrayed = false;
        scan.nF1_arr    = 0;
        scan.nF2_arr    = 0;
        scan.data_off_arr = 0;
    end

    % --- BIN-HDR: Override npts (and nF2 for 2D) from binary header ---
    % The binary header (big-endian) contains the authoritative F2 complex
    % point count for non-arrayed files. Old-format arrayed JDF (J-03) uses a
    % different layout and is excluded here.
    %
    % For 2D JDF, a named parameter block stores the scans/experiment
    % count rather than the actual F2 data-point count.
    % The binary header F2 data-points field is the authoritative F2
    % point count for both 1D and 2D new-format JDF.
    if ~scan.is_arrayed && binhdr_npts > 0
        if scan.npts ~= binhdr_npts
            nmr.util.log.debug( ...
                'JDF: npts %d -> %d (binary header data_points[0] override)', ...
                scan.npts, binhdr_npts);
        end
        scan.npts = binhdr_npts;
        % Override F2 point count for 2D files
        if scan.nF2 > 0 && scan.nF2 ~= binhdr_npts
            nmr.util.log.info( ...
                'JDF 2D: nF2 %d -> %d (binary header data_points[0] override, MOD_RETURN ignored)', ...
                scan.nF2, binhdr_npts);
            scan.nF2 = binhdr_npts;
        end
    end

    % --- Parameter table: the authoritative source when present ---
    % scanParamBlocks reads each value from the record that follows the name.
    % For the sweep width that record is X_SWEEP_CLIPPED (the display width),
    % which is narrower than the sampled width X_SWEEP (JEOL-SW-01).
    table = readParamTable(filepath, filesize);
    scan.bf_hz = tableFrequency(table, 'x_freq',  scan.bf_hz);
    scan.sw_hz = tableFrequency(table, 'x_sweep', scan.sw_hz);
    if isfield(table, 'x_domain') && ~isempty(table.x_domain.value)
        scan.nucleus = table.x_domain.value;
    end

    % The first axis of an FID is in seconds, that of a processed spectrum in
    % ppm (unit code 26) or Hz (13, with an SI prefix in the first byte)
    if layout.ndim == 1 && ismember(layout.unit(2), [13 26])
        error('nmr:io:loadJeol:unsupportedProcessed', ...
            ['Processed JEOL spectra (axis in ppm or Hz) are not supported; ' ...
             'load the measured FID instead: %s'], filepath);
    end
    if layout.ndim > 2
        error('nmr:io:loadJeol:unsupportedLayout', ...
            '%d-dimensional JDF data are not supported: %s', layout.ndim, filepath);
    end
    if layout.ndim == 2 && isNusTable(table)
        error('nmr:io:loadJeol:unsupportedNus', ...
            'Non-uniformly sampled (NUS) 2D data are not supported: %s', filepath);
    end
    if layout.ndim == 2
        % F1 parameters from the table; point counts from the header
        if ~isempty(fieldnames(table))
            scan.bf2_hz = tableFrequency(table, 'y_freq',  NaN);
            scan.sw2_hz = tableFrequency(table, 'y_sweep', scan.sw2_hz);
            if isfield(table, 'y_domain')
                scan.nucleus2 = table.y_domain.value;
            end
        end
        scan.npts = layout.valid(1);
        scan.nF2  = layout.valid(1);
        scan.nF1  = layout.valid(2);
        % The text does not hold the F1 centre, or writes it as an expression
        % such as "y_offset = x_offset"
        y_offset_ppm = tablePpm(table, 'y_offset', NaN);
    end
    % Group delay of the digital filter (1-D, 2-D and arrayed data alike)
    [grpdly, filterKnown] = filterDelay(table);
    if ~filterKnown
        warning('nmr:io:loadJeol:filterUnknown', ...
            ['The digital filter parameters (digital_filter, orders, factors) are ' ...
             'missing or unreadable; the group delay is not corrected: %s'], filepath);
    end

    % Spectrum centre in ppm; the pulse program text is the fallback
    ctx_x_offset_ppm = tablePpm(table, 'x_offset', ctx_x_offset_ppm);

    % --- Validate required fields ---
    if isnan(scan.bf_hz)
        error('nmr:io:loadJeol:noXOffset', ...
            'Carrier frequency parameter block not found in: %s', filepath);
    end
    if isnan(scan.sw_hz)
        error('nmr:io:loadJeol:noXSweep', ...
            'Spectral width parameter block not found in: %s', filepath);
    end
    if scan.npts == 0
        error('nmr:io:loadJeol:noTotalScans', ...
            'FID point count parameter block not found in: %s', filepath);
    end

    % --- Detect 2D ---
    % 2D condition: F1 nucleus block found, nF2 and nF1 > 0
    % For 2D JEOL JDF: data_offset = filesize - nF1 * nF2 * 2 * 4  (float32, single)
    % For 1D JEOL JDF: data_offset = filesize - npts * 2 * 8        (float64, double)
    % For arrayed: data_offset derived from last-block position (scan.is_arrayed)
    is2D = layout.ndim == 2;

    if scan.is_arrayed
        % J-03: arrayed format uses forward data_offset (last block + 64)
        dataOff = scan.data_off_arr;
    elseif is2D
        % 2D: use data_start from binary header.
        % Both float32 (e.g. COSY) and float64 (e.g. HSQC, HMBC) 2D JDF store FID
        % data at data_start.  Fallback to float32 filesize formula only when
        % binhdr_data_start was not parsed (very old or non-standard JDF).
        if binhdr_data_start > 0
            dataOff = binhdr_data_start;
        else
            dataOff = filesize - scan.nF1 * scan.nF2 * 2 * 4;   % float32 fallback
        end
    else
        % 1D: use data_start from binary header as the authoritative offset.
        % Fall back to filesize approximation only when the binary header could
        % not be read (very old or non-standard JDF).
        if binhdr_data_start > 0
            dataOff = binhdr_data_start;
        else
            dataOff = filesize - scan.npts * 2 * 8;
        end
    end

    if dataOff <= 0
        if is2D
            error('nmr:io:loadJeol:partialAcquisition', ...
                ['Partial/truncated 2D acquisition: nF1=%d, nF2=%d require %d FID bytes ' ...
                 'but filesize=%d.'], ...
                scan.nF1, scan.nF2, scan.nF1 * scan.nF2 * 2 * 4, filesize);
        elseif ~scan.is_arrayed
            error('nmr:io:loadJeol:partialAcquisition', ...
                ['Partial/truncated acquisition: declared npts=%d requires %d FID bytes ' ...
                 'but filesize=%d. Use the complete acquisition file.'], ...
                scan.npts, scan.npts * 2 * 8, filesize);
        end
    elseif dataOff >= filesize
        error('nmr:io:loadJeol:badDataOffset', ...
            'Derived data_offset=%d is invalid (filesize=%d)', dataOff, filesize);
    end

    % Default nucleus
    nucleus = scan.nucleus;
    if isempty(nucleus)
        nucleus = '1H';
        nmr.util.log.warn('JDF nucleus not found in param blocks; defaulting to 1H');
    end

    % --- Pack output ---
    params.bf          = scan.bf_hz / 1e6;   % Hz -> MHz
    params.sw_hz       = scan.sw_hz;
    params.layout      = layout;
    params.npts        = double(scan.npts);
    params.at          = double(scan.npts) / scan.sw_hz;
    params.nucleus     = nucleus;
    params.solvent     = scan.solvent;
    params.grpdly        = grpdly;  % digital filter group delay (complex pts)
    params.x_offset_ppm  = ctx_x_offset_ppm;  % NaN = not in context block; ref_ppm=0 fallback
    params.is_arrayed    = scan.is_arrayed;
    params.nF1_arr     = scan.nF1_arr;
    params.nF2_arr     = scan.nF2_arr;
    params.data_off_arr = scan.data_off_arr;
    % DOSY-D4: gradient/diffusion parameters from header blocks
    params.experiment_tag = scan.experiment_tag;
    params.dosy_delta_s   = scan.dosy_delta_s;
    params.dosy_Delta_s   = scan.dosy_Delta_s;
    params.grad_amp_Gcm   = scan.grad_amp_Gcm;
    % DOSY detection: experiment_tag contains 'dosy'/'pfg'/'diff'
    params.is_dosy = scan.is_arrayed && ...   
        (contains(scan.experiment_tag, {'dosy', 'pfg', 'diff'}) || ...
         isfinite(scan.dosy_delta_s) || isfinite(scan.grad_amp_Gcm));

    % CAL-01g: JEOL 'SOLVENT' block often stores the spinner status ('SPIN OFF'),
    % not the actual NMR solvent. Use 'SHIM_DELAY_STATE' as fallback when SOLVENT
    % contains a non-chemical spin/lock status string.
    spinStatuses = {'SPIN OFF', 'SPIN ON', 'LOADED', 'LOAD', 'LOCKED', 'AUTO'};
    if any(strcmpi(strtrim(params.solvent), spinStatuses)) && ~isempty(scan.shim_solvent)
        nmr.util.log.info( ...
            'JDF: SOLVENT="%s" is spinner status; using shim_delay_state="%s" as solvent', ...
            params.solvent, scan.shim_solvent);
        params.solvent = strtrim(scan.shim_solvent);
    end
    params.data_offset = dataOff;
    params.endian      = double(endianByte);
    params.version     = sprintf('%d.%d', double(majVer), double(minVer));

    % 2D-specific fields (present only for 2D JDF)
    % Note: is_arrayed takes priority; arrayed files are never treated as 2D
    if scan.is_arrayed
        is2D = false;
    end
    params.is2D = is2D;
    if is2D
        params.bf2_hz        = scan.bf2_hz;
        params.sw2_hz        = scan.sw2_hz;
        params.nucleus2      = scan.nucleus2;
        params.nF2           = scan.nF2;
        params.nF1           = scan.nF1;
        params.y_offset_ppm  = y_offset_ppm;
    end
end

%% ====================================================================
%  readParamTable - Read the parameter table of a JDF file
%  ====================================================================
function table = readParamTable(filepath, filesize)
% The fixed header gives the position of the table (big-endian uint32 at byte
% 1212). The table starts with four uint32 values (record size, first index,
% last index, total size) followed by 64-byte records:
%   6 bytes scaler | 10 bytes unit | 16 bytes value | uint32 type | 28 bytes name
% Returns a struct with one field per parameter (lowercase name), each with
% .value (char or double), .prefix (power of 1000) and .unit (unit code).
% The struct is empty when the file has no table in this layout.

    table = struct();
    fh = fopen(filepath, 'rb', 'ieee-be');
    if fh == -1 || filesize < 1296
        return
    end
    fseek(fh, 8, 'bof');
    littleEndian = fread(fh, 1, 'uint8') == 1;
    fseek(fh, 1212, 'bof');
    start = fread(fh, 1, 'uint32');
    fclose(fh);
    if start <= 0 || start + 16 >= filesize
        return
    end

    fh = fopen(filepath, 'rb', dataByteOrder(littleEndian));
    c = onCleanup(@() fclose(fh));
    fseek(fh, start, 'bof');
    head = fread(fh, 4, 'uint32');
    if numel(head) < 4 || head(1) ~= 64 || head(3) >= (filesize - start) / 64
        return
    end

    for k = 0:head(3)
        fseek(fh, start + 16 + 64 * k, 'bof');
        record = fread(fh, 64, '*uint8')';
        if numel(record) < 64, break; end
        name = strtrim(char(record(37:64)));
        name = lower(strtrim(strtok(name, char(0))));
        if isempty(name), continue; end
        field = matlab.lang.makeValidName(name);
        if isfield(table, field), continue; end

        fseek(fh, start + 16 + 64 * k + 16, 'bof');
        switch double(typecastValue(record(33:36), 'uint32', littleEndian))
            case 0
                value = strtrim(strtok(char(record(17:32)), char(0)));
            case 1
                value = double(fread(fh, 1, 'int32'));
            case 2
                value = fread(fh, 1, 'float64');
            otherwise
                continue
        end

        % unit byte 1: high nibble = signed SI prefix, unit byte 2: unit code
        prefix = floor(double(record(7)) / 16);
        if prefix > 7, prefix = prefix - 16; end
        table.(field) = struct('value', value, 'prefix', -prefix, 'unit', double(record(8)));
    end
end

function order = dataByteOrder(endianByte)
% Byte order of the parameter and data sections (header byte 8: 1 = little).
% The fixed header itself is always big-endian.
    order = 'ieee-be';
    if endianByte == 1, order = 'ieee-le'; end
end

function v = typecastValue(bytes, type, littleEndian)
    v = typecast(uint8(bytes), type);
    if ~littleEndian, v = swapbytes(v); end
end

function hz = tableFrequency(table, name, fallback)
% Value of a frequency parameter in Hz, or fallback when it is not available.
    hz = fallback;
    if isfield(table, name) && table.(name).unit == 13 && isnumeric(table.(name).value)
        hz = table.(name).value * 1000^table.(name).prefix;
    end
end

function tf = isNusTable(table)
% A NUS data set carries a sampling list (Y_nuslist) or says so in its method.
    tf = isfield(table, 'y_nuslist');
    name = matlab.lang.makeValidName('method.linear_or_nus');
    if ~tf && isfield(table, name)
        tf = strcmpi(table.(name).value, 'nus');
    end
end

function ppm = tablePpm(table, name, fallback)
% Value of a parameter given in ppm, or fallback when it is not available.
    ppm = fallback;
    if isfield(table, name) && table.(name).unit == 26 && isnumeric(table.(name).value)
        ppm = table.(name).value;
    end
end

%% ====================================================================
%  scanParamBlocks - Scan file at 64-byte boundaries for named blocks
%  ====================================================================
function scan = scanParamBlocks(filepath, filesize)
% Each named parameter block is a fixed-size binary record.
% Fields include: type code, name (ASCII), flags, value bytes, and padding.
% Value bytes are interpreted as float64 or uint32 depending on the block type.
%
% On x86 (little-endian) hosts, typecast() correctly interprets LE data.

    scan.bf_hz   = NaN;
    scan.sw_hz   = NaN;
    scan.npts    = 0;
    scan.nucleus = '';
    scan.solvent = '';
    scan.shim_solvent = '';  % CAL-01g: fallback from SHIM_DELAY_STATE
    % 2D fields
    scan.bf2_hz  = NaN;
    scan.sw2_hz  = NaN;
    scan.nucleus2 = '';
    scan.nF2     = 0;
    scan.nF1     = 0;
    % Arrayed data fields (J-03: old JEOL Delta format)
    scan.x_points_u32  = 0;    % X_POINTS block: number of arrayed increments minus 1
    scan.last_block_off = 0;   % offset of last named block found (for data_offset)
    % DOSY-D4: gradient/diffusion parameter blocks (old-format JDF)
    scan.experiment_tag = '';  % FIELD_STRENGTH ASCII value (e.g. 't1ir', 'dosy')
    scan.dosy_delta_s   = NaN; % gradient pulse width delta (s)
    scan.dosy_Delta_s   = NaN; % diffusion delay Delta (s)
    scan.grad_amp_Gcm   = NaN; % max gradient amplitude (G/cm)

    fh = fopen(filepath, 'rb');
    if fh == -1; return; end
    c = onCleanup(@() fclose(fh));

    for off = 0 : 64 : (filesize - 64)
        fseek(fh, off, 'bof');
        blk = fread(fh, 64, '*uint8');
        if numel(blk) < 64; break; end

        nameBytes = blk(5:32);    % name field (1-indexed)
        vBytes    = blk(49:56);   % value field (1-indexed)

        % Validate: every byte in name field must be NUL or printable ASCII [32,127)
        if ~all(nameBytes == 0 | (nameBytes >= 32 & nameBytes < 127))
            continue
        end

        % Extract name: trim both NUL and trailing spaces.
        % Real JEOL Delta files use space-padding (28 ASCII chars, no NUL within);
        % synthetic/older files use NUL-termination. Both are handled by strtrim.
        nulIdx = find(nameBytes == 0, 1);
        if isempty(nulIdx); nulIdx = 29; end
        blockName = strtrim(char(nameBytes(1:nulIdx-1)'));
        if length(blockName) < 4; continue; end  % require name >= 4 chars after trim
        if ~any(isletter(blockName)); continue; end

        % Interpret value bytes in different ways
        f64_le = typecast(vBytes(:)', 'double');               % 8B -> float64
        u32_le = double(typecast(vBytes(1:4)', 'uint32'));     % 4B -> uint32
        vstr   = strtrim(char(vBytes(vBytes > 0 & vBytes < 128)'));  % ASCII text (trimmed)

        % Track last named block for data_offset computation (J-03)
        scan.last_block_off = off;

        % Normalize to uppercase for case-insensitive matching
        % (older JEOL Delta versions use lowercase block names, e.g. 'x_offset')
        blockNameUpper = upper(blockName);

        switch blockNameUpper
            case 'X_OFFSET'
                scan.bf_hz = f64_le;
            case 'X_SWEEP'
                scan.sw_hz = f64_le;
            case 'TOTAL_SCANS'
                if u32_le > 0
                    scan.npts = u32_le;
                end
            case 'X_PRESCANS'
                if ~isempty(vstr)
                    scan.nucleus = vstr;
                end
            case 'SOLVENT'
                if ~isempty(vstr)
                    scan.solvent = vstr;
                end
            case 'SHIM_DELAY_STATE'  % CAL-01g: stores actual NMR solvent ('DMSO-D6' etc.)
                if ~isempty(vstr)
                    scan.shim_solvent = vstr;
                end
            % --- 2D dimension parameters ---
            case 'Y_OFFSET'
                scan.bf2_hz = f64_le;
            case 'Y_FREQ'
                % Y_FREQ stores the F1 spectral width in Hz (Y_SWEEP has different meaning)
                scan.sw2_hz = f64_le;
            case 'Y_PRESCANS'
                if ~isempty(vstr)
                    scan.nucleus2 = vstr;
                end
            case 'MOD_RETURN'
                if u32_le > 0
                    scan.nF2 = u32_le;    % F2 complex points (overridden by binhdr later)
                end
            case 'Y_LOOP'
                % Y_LOOP = user-set t1 evolution count.  For echo-antiecho acquisition,
                % Y_POINTS stores the actual 2×Y_LOOP stored FIDs; use max() so that
                % a later Y_POINTS block can raise the count correctly.
                if round(f64_le) > 0
                    scan.nF1 = max(scan.nF1, round(f64_le));
                end
            case 'Y_POINTS'
                % Y_POINTS is the authoritative count of actually-stored F1 FID blocks.
                % For gradient-selected HSQC/HMBC using echo-antiecho acquisition, JEOL
                % Delta stores Y_LOOP/2 evolution times × 2 (echo+anti-echo) = Y_POINTS.
                % Y_LOOP alone would under-count by 2×.  Use max() to override Y_LOOP.
                if u32_le > 0
                    scan.nF1 = max(scan.nF1, u32_le);
                end
            case 'X_POINTS'
                % J-03: old-format arrayed JDF stores number of indirect-dimension
                % increments here (nF1 - 1). E.g. x_points=7 -> 8 arrayed FIDs.
                if u32_le > 0
                    scan.x_points_u32 = u32_le;
                end
            % --- DOSY-D4: experiment classification and diffusion parameters ---
            case 'FIELD_STRENGTH'
                % Old-format JDF: value bytes encode experiment type as 4-char ASCII
                % (e.g. 't1ir', 'dosy', 'pfgd', 'diff'). f64 is garbage; use vstr.
                if ~isempty(vstr)
                    scan.experiment_tag = lower(vstr);
                end
            case {'DIFF_DELTA', 'GRAD_PULSE_WIDTH', 'DIFF_DEL'}
                % Small delta: gradient pulse duration (s)
                if isfinite(f64_le) && f64_le > 0 && f64_le < 1
                    scan.dosy_delta_s = f64_le;
                end
            case {'DIFF_BIGDELTA', 'DIFF_DELTA2', 'DIFF_DELAY', 'DIFF_BIGDEL'}
                % Big Delta: diffusion delay (s)
                if isfinite(f64_le) && f64_le > 0 && f64_le < 10
                    scan.dosy_Delta_s = f64_le;
                end
            case {'GRAD_AMP', 'Z_GRAD', 'GRADIENT_AMP', 'GRAD_FACTOR', 'GRAD_MAX'}
                % Maximum gradient amplitude (G/cm) — used for linear ramp fallback
                if isfinite(f64_le) && f64_le > 0
                    scan.grad_amp_Gcm = f64_le;
                end
        end
    end
end

%% ====================================================================
%  readJdfFid - Read sequential float64 FID from data_offset
%  ====================================================================
function fidOut = readJdfFid(filepath, params)
% JEOL Delta stores 1D FID in non-interleaved format:
% all real samples followed by all imaginary samples.
% The data block may contain ASCII pulse-program/metadata text appended
% after the FID samples. These bytes, interpreted as float64, produce
% absurdly large values (|v| > 1e100). We detect this to find valid data length.

    fh = fopen(filepath, 'rb', dataByteOrder(params.endian));
    if fh == -1
        error('nmr:io:loadJeol:cantOpen', 'Cannot open FID from: %s', filepath);
    end
    c = onCleanup(@() fclose(fh));

    fseek(fh, params.data_offset, 'bof');
    N       = params.npts;       % complex point count from header
    nTotal  = N * 2;             % total float64 values to read
    rawData = fread(fh, nTotal, 'float64');

    if numel(rawData) < 2
        error('nmr:io:loadJeol:truncatedData', ...
            'JDF FID truncated: expected %d values, got %d', nTotal, numel(rawData));
    end

    % --- Detect ASCII garbage tail (|value| > 1e100) ---
    absRaw       = abs(rawData);
    firstGarbage = find(absRaw > 1e100, 1, 'first');
    if isempty(firstGarbage)
        firstGarbage = numel(rawData) + 1;   % no garbage
    end

    % --- Sequential assembly ---
    % Valid imaginary values: raw[N+1 .. firstGarbage-1]
    validImag = firstGarbage - 1 - N;   % count of valid imag values
    if validImag < 1
        % Fallback: all data might be in the real block only, or file is
        % truncated. Use up to what we have.
        validImag = max(0, min(N, firstGarbage - 1) - N);
    end
    nValid = min(N, validImag);

    if nValid < 1
        error('nmr:io:loadJeol:noValidImag', ...
            'JDF FID: no valid imaginary data found (firstGarbage=%d, N=%d)', ...
            firstGarbage, N);
    end

    realPart = rawData(1:nValid);
    imagPart = rawData(N+1 : N+nValid);
    fidOut   = complex(realPart, imagPart);

    if nValid < N
        nmr.util.log.warn( ...
            'JDF FID: metadata tail detected; truncated from %d to %d complex pts.', ...
            N, nValid);
    end
end

%% ====================================================================
%  readJdfLayout - Shape of the data block, from the fixed header
%  ====================================================================
function layout = readJdfLayout(filepath, filesize)
% Fields: ndim, format (1 = 1-D, 2 = 2-D, 12 = small 2-D), precision, axis
% (type per dimension: 1 real, 3 complex, 4 real_complex), points (stored),
% valid (points up to data_offset_stop) and data_length (bytes).
    layout = struct('ndim', 0, 'format', 0, 'precision', 'float64', ...
        'axis', [0 0], 'points', [0 0], 'valid', [0 0], 'data_length', 0, ...
        'unit', [0 0]);
    if filesize < 1296, return; end

    fh = fopen(filepath, 'rb', 'ieee-be');
    if fh == -1, return; end
    c = onCleanup(@() fclose(fh));

    fseek(fh, 12, 'bof');
    layout.ndim = fread(fh, 1, 'uint8');
    fseek(fh, 14, 'bof');
    typeByte = fread(fh, 1, 'uint8');
    layout.format = mod(typeByte, 64);
    if floor(typeByte / 64) == 1, layout.precision = 'float32'; end
    fseek(fh, 24, 'bof');
    layout.axis = fread(fh, 2, 'uint8').';
    fseek(fh, 176, 'bof');
    layout.points = fread(fh, 2, 'uint32').';
    fseek(fh, 240, 'bof');
    stop = fread(fh, 2, 'uint32').';
    fseek(fh, 32, 'bof');
    layout.unit = fread(fh, 2, 'uint8').';   % unit of the first axis
    layout.valid = layout.points;
    partial = stop < layout.points;     % stop is the 0-based last valid point
    layout.valid(partial) = stop(partial) + 1;
    fseek(fh, 1288, 'bof');
    layout.data_length = double(fread(fh, 1, 'uint64'));
end

%% ====================================================================
%  readJdfSections - Read the tiled data block of 2-D (and arrayed) JDF
%  ====================================================================
function sections = readJdfSections(filepath, params)
% The data block holds one (nF2 x nF1) matrix per section: real and imaginary
% for (real_complex, real_complex) and (complex, real) data, four sections for
% (complex, complex). Each matrix is stored as square submatrices, x running
% fastest inside a submatrix and submatrices running x first. The edge is 32
% points (Two_D) or 4 points (Small_Two_D).

    layout = params.layout;
    switch layout.format
        case 2,  edge = 32;
        case 12, edge = 4;
        otherwise, edge = 0;
    end
    if isequal(layout.axis, [3 3])
        nSections = 4;
    elseif isequal(layout.axis, [4 4]) || isequal(layout.axis, [3 1])
        nSections = 2;
    else
        nSections = 0;
    end
    nx = layout.points(1);
    ny = layout.points(2);
    if edge == 0 || nSections == 0 || mod(nx, edge) ~= 0 || mod(ny, edge) ~= 0
        error('nmr:io:loadJeol:unsupportedLayout', ...
            ['Unsupported JDF data layout (data format %d, axis types %d and %d, ' ...
             '%d x %d points): %s'], ...
            layout.format, layout.axis(1), layout.axis(2), nx, ny, filepath);
    end

    nTotal = nx * ny * nSections;
    width = 8;
    if strcmp(layout.precision, 'float32'), width = 4; end
    % Bytes after the data block hold other things and are not FID points
    if layout.data_length > 0 && nTotal * width > layout.data_length
        error('nmr:io:loadJeol:truncatedData2D', ...
            'JDF 2D data block is too short: %d bytes declared, %d needed: %s', ...
            layout.data_length, nTotal * width, filepath);
    end

    fh = fopen(filepath, 'rb', dataByteOrder(params.endian));
    if fh == -1
        error('nmr:io:loadJeol:cantOpen', 'Cannot open 2D FID from: %s', filepath);
    end
    c = onCleanup(@() fclose(fh));
    fseek(fh, params.data_offset, 'bof');

    values = fread(fh, nTotal, layout.precision);
    if numel(values) < nTotal
        error('nmr:io:loadJeol:truncatedData2D', ...
            'JDF 2D FID truncated: expected %d values (%s), got %d', ...
            nTotal, layout.precision, numel(values));
    end

    sections = cell(1, nSections);
    for s = 1:nSections
        tiles  = values((s-1) * nx * ny + (1:nx*ny));
        tiles  = reshape(tiles, edge, edge, nx/edge, ny/edge);
        matrix = reshape(permute(tiles, [1 3 2 4]), nx, ny);
        sections{s} = matrix(1:layout.valid(1), 1:layout.valid(2));
    end
    nmr.util.log.debug('JDF: read %d section(s) of %d x %d (%s)', ...
        nSections, nx, ny, layout.precision);
end

%% ====================================================================
%  filterDelay - Group delay of the digital filter, from its parameters
%  ====================================================================
function [delay, known] = filterDelay(table)
% 'orders' is "n o1 ... on" (number of stages and their filter orders) and
% 'factors' the decimation factor of each stage. In output points:
%   delay = sum_i (o_i - 1) / prod(factors(i:n)) / 2
% The delay is 0 when digital_filter is not TRUE. known is false when the
% parameters needed to decide are missing or unreadable.
    delay = 0;
    known = false;
    if ~isfield(table, 'digital_filter'), return; end
    if ~strcmpi(table.digital_filter.value, 'TRUE')
        known = true;
        return
    end
    if ~all(isfield(table, {'orders', 'factors'})), return; end
    orders  = sscanf(table.orders.value, '%f').';
    factors = sscanf(table.factors.value, '%f').';
    if isempty(orders), return; end
    n = orders(1);
    if n < 1 || n ~= round(n) || numel(orders) < n + 1 || numel(factors) < n || ...
            any(factors(1:n) <= 0)
        return
    end
    for i = 1:n
        delay = delay + (orders(i+1) - 1) / prod(factors(i:n)) / 2;
    end
    known = true;
end

%% ====================================================================
%  correctGrpdly - Remove JEOL digital filter group delay
%  Same algorithm as Bruker correctGrpdly (ADR-002 analog for JEOL).
%  ====================================================================
function [fidOut, corrected] = correctGrpdly(fidIn, grpdly)
    if grpdly <= 0
        fidOut    = fidIn;
        corrected = false;
        return;
    end

    shift = round(grpdly);
    npts  = size(fidIn, 1);

    if shift >= npts
        nmr.util.log.warn('JEOL GRPDLY shift (%d) >= npts (%d); skipping', shift, npts);
        fidOut    = fidIn;
        corrected = false;
        return;
    end

    % Circular left-shift; zero the wrapped tail
    idx    = [(shift+1:npts), (1:shift)]';
    fidOut = fidIn(idx, :);
    fidOut(end-shift+1:end, :) = 0;
    corrected = true;
    nmr.util.log.debug('JEOL GRPDLY: left-shift %d pts (delay %.3f)', shift, grpdly);
end

%% ====================================================================
%  normalizeJeolNucleus - Map JEOL long-form nucleus names to standard NMR notation
%% ====================================================================
function std = normalizeJeolNucleus(nucleus)
% Convert JEOL Delta long-form element names to standard NMR notation.
% e.g. 'Fluorine' -> '19F', 'Proton' -> '1H'
% Strings already in standard form (e.g. '1H', '13C') are returned unchanged.
    map = { ...
        'Proton',      '1H'; ...
        'Deuterium',   '2H'; ...
        'Deuteriu',    '2H'; ...   % JDF 8-byte truncation: 'Deuterium' -> 'Deuteriu'
        'Carbon',      '13C'; ...
        'Carbon13',    '13C'; ...
        'Fluorine',    '19F'; ...
        'Fluorine19',  '19F'; ...
        'Phosphorus',  '31P'; ...
        'Phosphorus31','31P'; ...
        'Phosphor',    '31P'; ...  % JDF 8-byte truncation: 'Phosphorus' -> 'Phosphor'
        'Silicon',     '29Si'; ...
        'Silicon29',   '29Si'; ...
        'Boron',       '11B'; ...
        'Boron11',     '11B'; ...
        'Sodium',      '23Na'; ...
        'Sodium23',    '23Na'; ...
        'Nitrogen',    '15N'; ...
        'Nitrogen15',  '15N'; ...
    };
    for k = 1:size(map, 1)
        if strcmpi(nucleus, map{k,1})
            std = map{k,2};
            return;
        end
    end
    std = nucleus;  % already standard or unknown -> return as-is
end

%% ====================================================================
%  attachJeolDosyParams - Attach DOSY gradient/diffusion fields (ADR-030)
%  ====================================================================
function nmrData = attachJeolDosyParams(nmrData, dataPath, params)
% Populate nmrData.raw.grad, params.dosy_delta, params.dosy_Delta
% for JEOL arrayed DOSY experiments.
%
% Gradient value source priority (highest to lowest):
%   1. Companion gradient table file in JDF directory:
%        gradient_table.gdt / .gtb / .txt, gradients.txt, grad_table.txt
%        (one G/cm value per line, '#'/'%' comment lines skipped)
%   2. GRAD_AMP / Z_GRAD header block -> linear ramp 0..GRAD_AMP over nGrad steps
%   3. Not found -> warn; no raw.grad set (user must set manually)
%
% For JEOL old-format JDF, gradient values are NOT stored in 64-byte named
% blocks. They reside in a companion file that JEOL Delta writes alongside
% the JDF. If the companion file is absent, this function falls back to an
% estimated linear ramp (approximate) or does nothing.
%
% DIFF_DELTA and DIFF_BIGDELTA header blocks are used for dosy_delta and
% dosy_Delta when available; otherwise warnings are logged.

    % Skip entirely if not DOSY and no companion/header gradient data
    jdfDir = fileparts(dataPath);

    % 1. Search for companion gradient table file
    gradCandidates = {'gradient_table.gdt', 'gradient_table.gtb', ...
                      'gradient_table.txt', 'gradients.txt', 'grad_table.txt'};
    gradGcm = [];
    gradFileUsed = '';
    for k = 1:numel(gradCandidates)
        gpath = fullfile(jdfDir, gradCandidates{k});
        if isfile(gpath)
            gradGcm = readJeolGradTable(gpath);
            if ~isempty(gradGcm)
                gradFileUsed = gradCandidates{k};
                nmr.util.log.info('JEOL DOSY: gradient table from "%s" (%d steps)', ...
                    gradFileUsed, numel(gradGcm));
                break;
            end
        end
    end

    % 2. Fallback: GRAD_AMP header block -> linear ramp
    if isempty(gradGcm) && isfinite(params.grad_amp_Gcm) && params.grad_amp_Gcm > 0
        nGrad   = params.nF1_arr;
        gradGcm = linspace(params.grad_amp_Gcm / nGrad, params.grad_amp_Gcm, nGrad)';
        nmr.util.log.warn( ...
            ['JEOL DOSY: no gradient table file found; derived linear ramp ' ...
             'from GRAD_AMP=%.2f G/cm (%d steps). ' ...
             'Set nmrData.raw.grad (T/m) manually if incorrect.'], ...
            params.grad_amp_Gcm, nGrad);
    end

    % 3. Nothing found: skip silently for non-DOSY arrayed experiments
    if isempty(gradGcm)
        if params.is_dosy
            nmr.util.log.warn( ...
                ['JEOL DOSY: no gradient data in header or companion files. ' ...
                 'Set nmrData.raw.grad (T/m) and nmrData.params.dosy_delta, ' ...
                 'nmrData.params.dosy_Delta manually before calling fitDOSY.']);
        else
            nmr.util.log.debug( ...
                'JEOL arrayed: no DOSY gradient data (experiment_tag="%s"). Assuming T1/T2 arrayed; raw.grad not set.', ...
                params.experiment_tag);
        end
        return;
    end

    % G/cm -> T/m  (1 G/cm = 0.01 T/m)
    nmrData.raw.grad = gradGcm(:) * 0.01;

    % Trim or warn if gradient count does not match nF1_arr
    nGrad   = numel(nmrData.raw.grad);
    nBlocks = params.nF1_arr;
    if nGrad ~= nBlocks
        nmr.util.log.warn( ...
            'JEOL DOSY: gradient table has %d values but nF1_arr=%d. Using first min(%d,%d) values.', ...
            nGrad, nBlocks, nGrad, nBlocks);
        n = min(nGrad, nBlocks);
        nmrData.raw.grad = nmrData.raw.grad(1:n);
    end

    % dosy_delta (small delta): gradient pulse duration (s)
    if isfinite(params.dosy_delta_s) && params.dosy_delta_s > 0
        nmrData.params.dosy_delta = params.dosy_delta_s;
        nmr.util.log.debug('JEOL DOSY: dosy_delta = %.6f s (DIFF_DELTA block)', ...
            nmrData.params.dosy_delta);
    else
        nmr.util.log.warn('JEOL DOSY: DIFF_DELTA not found in header. Set nmrData.params.dosy_delta (s) manually.');
    end

    % dosy_Delta (big Delta): diffusion delay (s)
    if isfinite(params.dosy_Delta_s) && params.dosy_Delta_s > 0
        nmrData.params.dosy_Delta = params.dosy_Delta_s;
        nmr.util.log.debug('JEOL DOSY: dosy_Delta = %.6f s (DIFF_BIGDELTA block)', ...
            nmrData.params.dosy_Delta);
    else
        nmr.util.log.warn('JEOL DOSY: DIFF_BIGDELTA not found in header. Set nmrData.params.dosy_Delta (s) manually.');
    end

    nmr.util.log.info('JEOL DOSY: nGrad=%d, gradRange=[%.4f, %.4f] T/m', ...
        numel(nmrData.raw.grad), min(nmrData.raw.grad), max(nmrData.raw.grad));
end

%% ====================================================================
%  readJeolGradTable - Read JEOL companion gradient table file
%  ====================================================================
function gradVals = readJeolGradTable(filepath)
% Read a JEOL gradient table file: one floating-point value per line (G/cm).
% Comment lines starting with '#' or '%' are skipped.
    fid = fopen(filepath, 'r');
    if fid == -1
        gradVals = [];
        return;
    end
    cleanupObj = onCleanup(@() fclose(fid));

    gradVals = zeros(512, 1);
    n = 0;
    while ~feof(fid)
        line = strtrim(fgetl(fid));
        if ~ischar(line) || isempty(line)
            continue;
        end
        if startsWith(line, '#') || startsWith(line, '%')
            continue;
        end
        [tok, ~] = strtok(line);
        val = str2double(tok);
        if ~isnan(val)
            n = n + 1;
            gradVals(n) = val;
        end
    end
    gradVals = gradVals(1:n);
end
