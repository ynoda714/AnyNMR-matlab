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
%   nmrData - Standard nmrData structure (see docs/nmr_data_spec.md)
%
% JEOL Delta (.jdf) binary format (reverse-engineered from real data):
%   Offset  0-7:   Magic "JEOL.NMR" (8 ASCII bytes, period not underscore)
%   Offset  8:     Endian flag (1 = little-endian, 0 = big-endian)
%   Offset  9-10:  Version (major, minor)
%   Offset  11:    dt_byte (meaning differs from old implementations)
%
%   Named 64-byte parameter blocks (scattered throughout header):
%     [tc:4B][name:28B][flags:16B][value:8B][pad:8B]
%   Key blocks:
%     X_OFFSET    - bytes 48-55 as LE float64: transmitter freq in Hz  (BF = /1e6)
%     X_SWEEP     - bytes 48-55 as LE float64: spectral width in Hz
%     X_PRESCANS  - bytes 48-55 as ASCII:      nucleus string (e.g. "1H")
%     TOTAL_SCANS - bytes 48-51 as LE uint32:  number of complex FID points
%     solvent     - bytes 48-55 as ASCII:      solvent name
%
%   FID data: starts at (filesize - npts * 2 * 8), LE float64 sequential
%   (real[0], real[1], ..., real[N-1], imag[0], imag[1], ..., imag[N-1])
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

    % --- Parse header (named 64-byte block format) ---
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
    % --- Read FID binary (LE float64) ---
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
    % After correctGrpdly, FID(1) is at t=grpdly (not t=0). The standard
    % NMR first-point correction (FID(1)/2) does not apply here because the
    % DC half-point artifact only arises at the true t=0 sample.
    % Set this flag so doFFT can skip its firstPointCorr for JEOL data.
    nmrData.proc.first_point_corr_skip = true;          % S03-T3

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

    nmr.util.log.info('JEOL data loaded: %s (%d pts, %s, %.1f MHz) [DECIMATION_REG=%.3f]', ...
        dataPath, nmrData.params.npts, nmrData.params.nucleus, params.bf, params.grpdly);
end

% ====================================================================
%  buildJeol2D - Build nmrData struct for 2D JEOL JDF
% ====================================================================
function nmrData = buildJeol2D(dataPath, params)
    % --- Read 2D FID matrix ---
    % Layout: nF1 rows, each row = real[0..nF2-1] then imag[0..nF2-1]
    [fidMatrix, dtype2d] = readJdfFid2D(dataPath, params);
    [nF2actual, nF1actual] = size(fidMatrix);
    nmr.util.log.debug('JDF 2D FID read: %d x %d (F2 x F1)', nF2actual, nF1actual);

    % --- GRPDLY-01b: Apply digital filter group delay correction (F2 direction only) ---
    [fidMatrix, grpdlyApplied] = correctGrpdly(fidMatrix, params.grpdly);

    % F2 time axis (acquisition dimension)
    time_f2 = (0:nF2actual-1)' / params.sw_hz;

    % F1 time axis (evolution dimension): sw2_hz is F1 spectral width
    time_f1 = (0:nF1actual-1) / params.sw2_hz;

    % F1 BF in MHz (Y_OFFSET is stored in Hz)
    bf2_mhz = params.bf2_hz / 1e6;
    % Fallback: if Y_OFFSET is NaN or 0, distinguish homo/heteronuclear
    if isnan(bf2_mhz) || bf2_mhz <= 0
        isHetero = ~strcmp(params.nucleus, params.nucleus2);
        if isHetero
            % Heteronuclear (HSQC/HMBC): F1 and F2 operate at different frequencies.
            % Using F2 BF as F1 BF would give a fundamentally wrong F1 ppm axis.
            error('nmr:io:loadJeol:missingF1BF', ...
                ['JDF 2D: Y_OFFSET (F1 carrier frequency) not found in header, ' ...
                 'but F1/F2 nuclei differ (%s vs %s). ' ...
                 'Cannot construct a valid F1 ppm axis for a heteronuclear experiment.'], ...
                params.nucleus2, params.nucleus);
        else
            % Homonuclear (COSY/TOCSY/NOESY): F1 BF == F2 BF is physically correct.
            bf2_mhz = params.bf;
            nmr.util.log.warn( ...
                'JDF 2D: Y_OFFSET not found; using F2 BF (%.4f MHz) for F1 [homonuclear: %s]', ...
                bf2_mhz, params.nucleus);
        end
    end

    % Determine FnMODE for JEOL 2D data
    % JEOL Delta JDF stores each t1 increment as a complex FID
    % (real = cos-modulated component, imag = sin-modulated component)
    % encoded within the real/imag interleave of readJdfFid2D.
    % This means the F1 signal is ALREADY complex; no Bruker-style
    % odd/even States interleaving is needed. Use 'QF' (direct complex FFT)
    % for all JEOL 2D datasets.
    fnmode = 'QF';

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
    nmrData.params.ref_ppm_f1 = 0;
    nmrData.params.fnmode_f1  = fnmode;  % 'QF'
    nmrData.params.dtype_2d   = dtype2d; % BUG-02b: 'float32' or 'float64' as detected

    % proc
    nmrData.proc.isFT              = false;
    nmrData.proc.isPhased          = false;
    nmrData.proc.ph0               = 0;
    nmrData.proc.ph1               = 0;
    nmrData.proc.grpdly_corrected  = grpdlyApplied;  % GRPDLY-01b

    % info
    nmrData.info.vendor           = 'JEOL';
    nmrData.info.source_path      = dataPath;
    nmrData.info.orig_header      = params;
    nmrData.info.carrier_relative = ~isfinite(params.x_offset_ppm);  % CAL-01f/CAL-01x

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
% Old-format storage layout (float64, LE):
%   For each i in 1..nF1_arr:
%     real[0..nF2-1]      (LE float64)
%     imag[0..nF2-1]      (LE float64)
%   Total: nF1_arr * 2 * nF2 float64 values starting at data_off_arr.
%
% Output: nmrData.raw.fid is (nF2 x nF1_arr) complex double matrix.
%   dim=1 with nblocks=nF1_arr (each column = one FID at one arrayed delay).

    nF1 = params.nF1_arr;
    nF2 = params.nF2_arr;

    % --- Read arrayed FIDs (LE float64) ---
    fh = fopen(dataPath, 'rb', 'ieee-le');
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

    % Reshape: each FID stored as re[nF2] + im[nF2] sequentially
    % rawData layout: [FID1_re(nF2), FID1_im(nF2), FID2_re(nF2), FID2_im(nF2), ...]
    raw2d    = reshape(rawData, nF2 * 2, nF1);  % (2*nF2) x nF1
    realPart = raw2d(1:nF2, :);                  % nF2 x nF1
    imagPart = raw2d(nF2+1:end, :);              % nF2 x nF1
    fidMatrix = complex(realPart, imagPart);      % nF2 x nF1 complex double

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

    % info
    nmrData.info.vendor           = 'JEOL';
    nmrData.info.source_path      = dataPath;
    nmrData.info.orig_header      = params;
    nmrData.info.carrier_relative = ~isfinite(params.x_offset_ppm);  % CAL-01f/CAL-01x

    % --- DOSY-D4: Attach gradient/diffusion parameters (ADR-030) ---
    % Attempt attachment for all arrayed JEOL JDF:
    %   - If experiment_tag indicates DOSY, or companion gradient file found,
    %     or GRAD_AMP header block found, raw.grad / dosy_delta / dosy_Delta are set.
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
%   1) Checking magic "JEOL.NMR" and endian flag
%   2) Reading fixed binary header fields (always big-endian):
%        data_points[0] at byte 176  -- authoritative FID complex point count
%        data_start      at byte 1284 -- authoritative byte offset of FID data
%   3) Reading the context block (pulse-program text) immediately after the
%      FID data for the DECIMATION_REG "r:NNN,g:GGG" pattern; the g: field
%      is the authoritative group delay in complex output points (S03-T3).
%      NOTE: the 8-byte value in the DECIMATION_REG parameter block contains
%      the X90 pulse width (µs), NOT the group delay.
%   4) Scanning every 64-byte aligned position for named 64-byte parameter
%      blocks; extracting BF, SW, nucleus, solvent, GRPDLY, 2D dims, etc.
%   5) Overriding param-block-derived npts, 1D data_offset, and grpdly with
%      binary header / context block values (Steps 2-3 > Step 4).
%
% Background (S03-T1): TOTAL_SCANS in parameter blocks = number of scan
% accumulations (NS), NOT the FID complex point count. The authoritative
% FID length is data_points[0] in the fixed binary header at byte 176.
%
% Background (S03-T3): DECIMATION_REG parameter block bytes 48-55 contain
% the X90 pulse width (µs), not group delay. The context block text uses
% format "r: NNN( MMM),g: GGG" where g is the digital filter group delay in
% complex output points. Ref: JEOL Delta pulse program documentation.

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

    % --- Pass 0: Read fixed binary header (always big-endian) ---
    % JDF fixed binary header layout (big-endian, independent of endian flag):
    %   Byte 176:  data_points[0] (uint32 BE) -- complex FID points in F2
    %   Byte 1284: data_start     (uint32 BE) -- byte offset of first FID section
    % Verified against nmrglue jeol.py read_header() on 1-butanol, 2-butanone,
    % Rutin qHNMR, and Chalcone 13C (chemserv_jeol dataset, 2026-04-05).
    binhdr_npts        = 0;
    binhdr_data_start  = 0;
    binhdr_data_length = 0;   % data_length field (byte 1292, BE uint32) — authoritative 2D FID byte count
    if filesize >= 1296    % minimum size to contain all fixed header fields (byte 1292 + 4)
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
                nmr.util.log.debug( ...
                    'JDF binary header: data_length=%d (byte 1292)', binhdr_data_length);
            end
        end
    end

    % --- Pass 0b: Read context block for DECIMATION_REG group delay ---
    % Context block begins immediately after the FID data sections:
    %   ctx_start = binhdr_data_start + binhdr_npts * 2 * 8
    % It contains the JEOL Delta pulse program text, which encodes the
    % digital filter parameters as "r: NNN( MMM),g: GGG" where:
    %   r = decimation rate, NNN = OS rate, GGG = group delay (complex pts).
    % The 8-byte value in DECIMATION_REG param block = X90 pulse width (µs),
    % not group delay.  This context block text is authoritative (S03-T3).
    ctx_grpdly = 0;
    ctx_decimation_rate = -1;   % -1 = not found; 0 = found and is 0; N = found and is N
    ctx_x_offset_ppm = NaN;     % NaN until parsed from context block (CAL-01x)
    if binhdr_npts > 0 && binhdr_data_start > 0
        ctx_start_off = binhdr_data_start + double(binhdr_npts) * 2 * 8;
        if ctx_start_off > 0 && ctx_start_off < filesize
            ctx_read_len = min(filesize - ctx_start_off, 30000);
            fh_ctx = fopen(filepath, 'rb');
            if fh_ctx ~= -1
                fseek(fh_ctx, ctx_start_off, 'bof');
                ctx_raw  = fread(fh_ctx, ctx_read_len, '*uint8');
                fclose(fh_ctx);
                % Keep only printable ASCII to avoid binary garbage
                ctx_text = char(ctx_raw(ctx_raw >= 32 & ctx_raw < 128)');
                % Parse decimation_rate field (S03-T3 extension):
                %   decimation_rate = 0  → no digital decimation; DECIMATION_REG float
                %                         is the X90 pulse width (µs), NOT group delay.
                %                         When = 0, the r:NNN,g:GGG line in the pulse
                %                         program text describes the inactive filter and
                %                         must NOT be used for grpdly.
                %   decimation_rate = N  → oversampling active; use r:NNN,g:GGG pattern.
                tok_dr = regexp(ctx_text, 'decimation_rate\s*[=>\s]+(\d+)', 'tokens', 'once');
                if ~isempty(tok_dr)
                    ctx_decimation_rate = round(str2double(tok_dr{1}));
                    nmr.util.log.debug( ...
                        'JDF context block: decimation_rate=%d', ctx_decimation_rate);
                end
                % Only parse pulse-program filter notation when decimation is active.
                % When decimation_rate == 0, the r:NNN(MMM),g:GGG line describes an
                % INACTIVE filter and its g: value must not be used as group delay.
                if ctx_decimation_rate ~= 0   % active (>0) or not found (-1)
                    % Pattern: r: NNN( MMM),g: GGG  (spaces are flexible)
                    tok = regexp(ctx_text, ...
                        'r:\s*\d+\s*\(\s*\d+\s*\)\s*,\s*g:\s*(\d+)', ...
                        'tokens', 'once');
                    if ~isempty(tok) && ~isempty(tok{1})
                        val = str2double(tok{1});
                        if val > 0 && val < 10000
                            ctx_grpdly = round(val);
                            nmr.util.log.debug( ...
                                'JDF context block: DECIMATION_REG g=%d (S03-T3)', ...
                                ctx_grpdly);
                        end
                    end
                    if ctx_grpdly == 0
                        % Fallback: rate-only "r:NNN" when g: is absent; use r/4
                        tok2 = regexp(ctx_text, 'r:\s*(\d+)', 'tokens', 'once');
                        if ~isempty(tok2)
                            rate = str2double(tok2{1});
                            if rate > 0 && rate < 100000
                                ctx_grpdly = round(rate / 4);
                                nmr.util.log.debug( ...
                                    'JDF context block: g: absent; using r/4=%d', ...
                                    ctx_grpdly);
                            end
                        end
                    end
                end
                % CAL-01x: Parse x_offset: spectrum window center (ppm relative to standard
                % chemical shift reference: TMS for 1H/13C, CFCl3 for 19F).
                % This defines the absolute ppm origin and is set as ref_ppm.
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

    % --- Pass 0c: FID onset detection as grpdly fallback (S03-T3 extension) ---
    % When the context block does not provide an explicit group delay
    % (ctx_grpdly == 0 after Pass 0b), and the acquisition is non-decimated
    % (ctx_decimation_rate == 0 or absent), the DECIMATION_REG parameter block
    % float64 value is the X90 pulse width (µs), NOT the group delay.
    %
    % In this case, estimate grpdly from the FID envelope maximum in the first
    % 500 complex points. The hardware dead-time / low-order FIR delay shifts
    % the FID onset away from pt 1; the max amplitude position approximates
    % the group delay. Verified against nmrglue for chemserv_jeol datasets:
    %   1-butanol FID max at 0-based pt 21 = grpdly 21
    %   2-butanone FID max at 0-based pt 21 = grpdly 21
    %   Rutin qHNMR FID max at 0-based pt 20 = grpdly 20
    %   Chalcone 13C FID max at 0-based pt 63 = grpdly 63   (S03-T3)
    if ctx_grpdly == 0 && binhdr_data_start > 0 && binhdr_npts > 0
        onset_check_max = min(double(binhdr_npts), 500);
        fh_onset = fopen(filepath, 'rb', 'ieee-le');
        if fh_onset ~= -1
            fseek(fh_onset, binhdr_data_start, 'bof');
            onset_real = fread(fh_onset, onset_check_max, 'float64');
            fseek(fh_onset, binhdr_data_start + double(binhdr_npts) * 8, 'bof');
            onset_imag = fread(fh_onset, onset_check_max, 'float64');
            fclose(fh_onset);
            if numel(onset_real) == onset_check_max && numel(onset_imag) == onset_check_max
                onset_fid = onset_real - 1i * onset_imag;
                [~, max_k] = max(abs(onset_fid));
                % Only apply if:
                %   (a) peak is clearly not at pt 1 (max_k > 3 guards against noise)
                %   (b) peak is in the first half (suggests hardware dead-time,
                %       not a legitimate multi-peak FID that peaks late)
                if max_k > 3 && max_k <= onset_check_max / 2
                    ctx_grpdly = max_k - 1;
                    nmr.util.log.debug( ...
                        'JDF: FID onset detection: grpdly=%d (max at pt %d, S03-T3 fallback)', ...
                        ctx_grpdly, max_k);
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
    if isOldFormat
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
    % data_points[0] at byte 176 (big-endian) is the authoritative F2 complex
    % point count for non-arrayed files. Old-format arrayed JDF (J-03) uses a
    % different layout and is excluded here.
    %
    % For 2D JDF, MOD_RETURN in the params block stores the scans/experiment
    % count (e.g. 2048 = total_scans) rather than the actual F2 data-point count.
    % The binary header byte 176 ("data_points[0]") is the authoritative F2
    % point count for both 1D and 2D new-format JDF.  Override scan.nF2 here so
    % that readJdfFid2D receives the correct value (NUC-A8 Phase 2, 2026-04-09).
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

    % --- BIN-HDR: Override nF1 from data_length (NUC-A8 BUG-03b) ---
    % For echo-antiecho gradient-selected 2D experiments (sensitivity-enhanced HSQC
    % etc.), JEOL Delta writes Y_LOOP = number of t1 evolution periods, not the
    % number of stored FID rows.  Echo-antiecho stores 2 FIDs per t1 period, so
    % actual stored rows = 2×Y_LOOP.  Y_POINTS also reflects Y_LOOP in this case.
    % data_length (byte 1292) = nF1_actual × nF2 × 2 × bytes_per_value is authoritative.
    % Override ONLY when neither float32 nor float64 nF1 from data_length matches
    % the Y_LOOP/Y_POINTS param-block value; otherwise trust param blocks.
    if scan.nF1 > 0 && scan.nF2 > 0 && binhdr_data_length > 0
        nF1_f64 = binhdr_data_length / (scan.nF2 * 16);   % float64: 2×8 bytes/complex pt
        nF1_f32 = binhdr_data_length / (scan.nF2 * 8);    % float32: 2×4 bytes/complex pt
        f64_int = abs(nF1_f64 - round(nF1_f64)) < 0.01;
        f32_int = abs(nF1_f32 - round(nF1_f32)) < 0.01;
        f64_matches = f64_int && (round(nF1_f64) == scan.nF1);
        f32_matches = f32_int && (round(nF1_f32) == scan.nF1);
        if ~f64_matches && ~f32_matches && f64_int
            % Neither f32 nor f64 nF1 matches param block; derive from float64 data_length
            % (float64 is dominant for JEOL 2D; echo-antiecho doubles the row count)
            nF1_dl = round(nF1_f64);
            if nF1_dl > 0
                nmr.util.log.info( ...
                    'JDF 2D: nF1 %d -> %d (data_length=%d echo-antiecho override, BUG-03b)', ...
                    scan.nF1, nF1_dl, binhdr_data_length);
                scan.nF1 = nF1_dl;
            end
        end
    end

    % --- CTX-GRPDLY: Override grpdly from context block (S03-T3) ---
    % The 8-byte value in the DECIMATION_REG parameter block contains the
    % X90 pulse width (µs), which is NOT the group delay.  Use the g: value
    % extracted from the context block text (Pass 0b), or the FID onset
    % position (Pass 0c), as authoritative.
    if ctx_grpdly > 0
        if scan.grpdly ~= ctx_grpdly
            nmr.util.log.debug( ...
                'JDF: grpdly %.3f -> %d (context/onset override, S03-T3)', ...
                scan.grpdly, ctx_grpdly);
        end
        scan.grpdly = ctx_grpdly;
    end

    % --- Validate required fields ---
    if isnan(scan.bf_hz)
        error('nmr:io:loadJeol:noXOffset', ...
            'X_OFFSET block not found in: %s', filepath);
    end
    if isnan(scan.sw_hz)
        error('nmr:io:loadJeol:noXSweep', ...
            'X_SWEEP block not found in: %s', filepath);
    end
    if scan.npts == 0
        error('nmr:io:loadJeol:noTotalScans', ...
            'TOTAL_SCANS block not found in: %s', filepath);
    end

    % --- Detect 2D ---
    % 2D condition: Y_PRESCANS block found (F1 nucleus), nF2 and nF1 > 0
    % For 2D JEOL JDF: data_offset = filesize - nF1 * nF2 * 2 * 4  (float32, single)
    % For 1D JEOL JDF: data_offset = filesize - npts * 2 * 8        (float64, double)
    % For arrayed: data_offset derived from last-block position (scan.is_arrayed)
    is2D = ~isempty(scan.nucleus2) && scan.nF2 > 0 && scan.nF1 > 0;

    if scan.is_arrayed
        % J-03: arrayed format uses forward data_offset (last block + 64)
        dataOff = scan.data_off_arr;
    elseif is2D
        % 2D: use data_start from binary header (byte 1284, big-endian).
        % Both float32 (e.g. COSY) and float64 (e.g. HSQC, HMBC) 2D JDF store FID
        % data at data_start.  Fallback to float32 filesize formula only when
        % binhdr_data_start was not parsed (very old or non-standard JDF).
        if binhdr_data_start > 0
            dataOff = binhdr_data_start;
        else
            dataOff = filesize - scan.nF1 * scan.nF2 * 2 * 4;   % float32 fallback
        end
    else
        % 1D: use data_start from binary header (byte 1284, big-endian) as the
        % authoritative offset. Fall back to filesize approximation only when
        % the binary header could not be read (very old or non-standard JDF).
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
    params.npts        = double(scan.npts);
    params.at          = double(scan.npts) / scan.sw_hz;
    params.nucleus     = nucleus;
    params.solvent     = scan.solvent;
    params.grpdly        = scan.grpdly;  % digital filter group delay (complex pts)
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
        params.data_length_2d = binhdr_data_length;  % BUG-03b: authoritative FID byte count
    end
end

%% ====================================================================
%  scanParamBlocks - Scan file at 64-byte boundaries for named blocks
%  ====================================================================
function scan = scanParamBlocks(filepath, filesize)
% Each block is 64 bytes:
%   Bytes  0- 3: type_code (uint32 LE) -- stored but interpretation varies
%   Bytes  4-31: name (28 bytes, ASCII, zero- OR space-padded depending on JEOL version)
%   Bytes 32-47: flags/type (16 bytes, skipped)
%   Bytes 48-55: value (float64 LE  -or-  uint32 LE depending on block)
%   Bytes 56-63: padding
%
% On x86 (little-endian) hosts, typecast() correctly interprets LE data.

    scan.bf_hz   = NaN;
    scan.sw_hz   = NaN;
    scan.npts    = 0;
    scan.nucleus = '';
    scan.solvent = '';
    scan.shim_solvent = '';  % CAL-01g: fallback from SHIM_DELAY_STATE
    scan.grpdly  = 0;    % DECIMATION_REG (digital filter group delay in complex pts)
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
    scan.dosy_delta_s   = NaN; % DIFF_DELTA: gradient pulse width delta (s)
    scan.dosy_Delta_s   = NaN; % DIFF_BIGDELTA: diffusion delay Delta (s)
    scan.grad_amp_Gcm   = NaN; % GRAD_AMP / Z_GRAD: max gradient amplitude (G/cm)

    fh = fopen(filepath, 'rb');
    if fh == -1; return; end
    c = onCleanup(@() fclose(fh));

    for off = 0 : 64 : (filesize - 64)
        fseek(fh, off, 'bof');
        blk = fread(fh, 64, '*uint8');
        if numel(blk) < 64; break; end

        nameBytes = blk(5:32);    % bytes 4-31 (1-indexed: 5-32)
        vBytes    = blk(49:56);   % bytes 48-55 (1-indexed: 49-56)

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
            case 'DECIMATION_REG'
                % Digital filter group delay in complex points (fractional).
                % Applied as circular left-shift (ADR-002 analog for JEOL).
                if isfinite(f64_le) && f64_le > 0 && f64_le < 256
                    scan.grpdly = f64_le;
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
%  readJdfFid - Read sequential LE float64 FID from data_offset
%  ====================================================================
function fidOut = readJdfFid(filepath, params)
% JEOL Delta stores FID in sequential format:
%   raw[0..N-1]   = real parts   (LE float64)
%   raw[N..2N-1]  = imaginary parts (LE float64)
% where N = TOTAL_SCANS (number of complex points).
%
% The data block may contain ASCII pulse-program/metadata text appended
% after the FID. These bytes, interpreted as float64, produce absurdly
% large values (|v| > 1e100). We detect this to find valid data length.

    fh = fopen(filepath, 'rb', 'ieee-le');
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
%  readJdfFid2D - Read sequential LE 2D FID matrix with auto float32/float64 detection
%  ====================================================================
function [fidMatrix, dtypeUsed] = readJdfFid2D(filepath, params)
% JEOL Delta 2D FID layout (per row, row = one F1 increment):
%   real[0..nF2-1]   (LE float32 or float64)
%   imag[0..nF2-1]   (LE float32 or float64)
% nF1 such rows; stored sequentially after data_offset.
%
% Auto-detection (BUG-02a): try float32 first; if probe row contains NaN
% or extreme values (>1e20) fall back to float64 with recalculated offset.
%
% Returns: (nF2 x nF1) complex double matrix, and dtypeUsed ('float32'|'float64').

    nF2 = params.nF2;
    nF1 = params.nF1;
    nTotal = nF1 * nF2 * 2;   % real + imag for all rows

    fh = fopen(filepath, 'rb', 'ieee-le');
    if fh == -1
        error('nmr:io:loadJeol:cantOpen', 'Cannot open 2D FID from: %s', filepath);
    end
    c = onCleanup(@() fclose(fh));

    fseek(fh, 0, 'eof');
    filesize = ftell(fh);

    offset = params.data_offset;   % data_start from JDF binary header (authoritative)

    % --- Determine dtype from data_length when available (NUC-A8 BUG-03b) ---
    % If data_length_2d is known, resolve float32 vs float64 without probing:
    %   float32: data_length == nF1 × nF2 × 2 × 4
    %   float64: data_length == nF1 × nF2 × 2 × 8
    % Avoids ambiguity when float64 data is probed as float32 at data_start.
    rawData   = [];
    dtypeUsed = '';
    if isfield(params, 'data_length_2d') && params.data_length_2d > 0
        dl = params.data_length_2d;
        if dl == int64(nF1) * int64(nF2) * 2 * 8
            dtypeUsed = 'float64';
        elseif dl == int64(nF1) * int64(nF2) * 2 * 4
            dtypeUsed = 'float32';
        end
    end

    if ~isempty(dtypeUsed)
        % dtype resolved from data_length --- read directly at data_start
        fseek(fh, offset, 'bof');
        rawData = fread(fh, nTotal, dtypeUsed);
        nmr.util.log.debug( ...
            'JDF 2D: reading %d×%d as %s from offset=%d (data_length match)', ...
            nF2, nF1, dtypeUsed, offset);
    else
        % dtype unknown: probe float32 first, fall back to float64
        % (legacy path for JDF without data_length in header)
        offset32 = offset;
        offset64 = filesize - int64(nF1) * int64(nF2) * 2 * 8;
        dtypeUsed = 'float32';

        if offset32 >= 0
            fseek(fh, offset32, 'bof');
            probeRow = fread(fh, nF2 * 2, 'float32');
            finiteVals = probeRow(isfinite(probeRow));
            hasNaN     = numel(finiteVals) < numel(probeRow);
            hasExtreme = ~isempty(finiteVals) && max(abs(finiteVals)) > 1e20;

            if ~hasNaN && ~hasExtreme
                fseek(fh, offset32, 'bof');
                rawData = fread(fh, nTotal, 'float32');
                dtypeUsed = 'float32';
            end
        end

        if isempty(rawData)
            if offset64 < 0
                error('nmr:io:loadJeol:truncatedData2D', ...
                    'JDF 2D: float64 offset=%d invalid (filesize=%d, nF1=%d, nF2=%d)', ...
                    offset64, filesize, nF1, nF2);
            end
            nmr.util.log.info( ...
                'JDF 2D: float32 probe inconclusive; retrying as float64 (offset32=%d, offset64=%d)', ...
                offset32, offset64);
            fseek(fh, offset64, 'bof');
            rawData = fread(fh, nTotal, 'float64');
            dtypeUsed = 'float64';
        end
    end

    if numel(rawData) < nTotal
        error('nmr:io:loadJeol:truncatedData2D', ...
            'JDF 2D FID truncated: expected %d values (%s), got %d', ...
            nTotal, dtypeUsed, numel(rawData));
    end

    % Reshape: each row is (real[nF2] + imag[nF2]) = 2*nF2 values
    % rawData layout: [row1_real(nF2), row1_imag(nF2), row2_real(nF2), ...]
    raw2d    = reshape(rawData, nF2 * 2, nF1);   % (2*nF2) x nF1
    realPart = raw2d(1:nF2, :);                   % nF2 x nF1
    imagPart = raw2d(nF2+1:end, :);               % nF2 x nF1
    fidMatrix = complex(double(realPart), double(imagPart));  % nF2 x nF1

    nmr.util.log.debug('JDF 2D: read %d x %d FID as %s', nF2, nF1, dtypeUsed);

    % --- Sanity check: detect F1 columns with corrupted (Inf/NaN or extreme) values
    % JEOL Delta sometimes writes metadata or zero-padding into the last t1 increment
    % which, when cast to float64, produces astronomically large values.
    colMax   = max(abs(fidMatrix), [], 1);           % [1 x nF1] per-column max
    finiteVals = colMax(isfinite(colMax));
    if ~isempty(finiteVals)
        % Use 90th percentile so outlier columns don't inflate the reference
        normalMax = prctile(finiteVals, 90);
        if normalMax < eps; normalMax = 1; end
        badCols = ~isfinite(colMax) | (colMax > normalMax * 1e6);
        nBad = sum(badCols);
        if nBad > 0
            nmr.util.log.warn( ...
                'JDF 2D: %d corrupted F1 column(s) detected and zeroed (colMax > 1e6 x normal)', ...
                nBad);
            fidMatrix(:, badCols) = 0;
        end
    end
end

%% ====================================================================
%  correctGrpdly - Remove JEOL digital filter group delay (DECIMATION_REG)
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
    nmr.util.log.debug('JEOL GRPDLY: left-shift %d pts (DECIMATION_REG=%.3f)', shift, grpdly);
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
