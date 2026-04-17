function jdfPath = generateSyntheticJeol(baseDir, varargin)
% generateSyntheticJeol - Create a minimal synthetic JEOL .jdf file
%
% Usage:
%   jdfPath = generateSyntheticJeol(baseDir, 'bf', 400, 'sw_hz', 4000, ...)
%
% Options (name-value):
%   bf             - Transmitter frequency MHz      (default: 400.0)
%   sw_hz          - Spectral width Hz              (default: 4000.0)
%   npComplex      - Complex data points            (default: 1024)
%   nucleus        - Nucleus string (max 8 chars)   (default: '1H')
%   solvent        - Solvent string (max 8 chars)   (default: 'CDCl3')
%   frequencies    - Signal frequencies in Hz       (default: [100])
%   amplitudes     - Signal amplitudes              (default: [1.0])
%   T2             - T2 relaxation times s          (default: [0.5])
%   data_start     - When > 0, use "real layout" mode (S03-T1/T2):
%                    embed binary header fields at fixed byte positions:
%                      byte 176: data_points[0] (npts) as BE uint32
%                      byte 1284: data_start as BE uint32
%                    param blocks are placed starting at byte 256
%                    FID data starts at data_start (must be >= 1288)
%                    (default: 0 = legacy auto-offset mode)
%   context_grpdly         - When > 0, append context block text after FID:
%                            "r: 832( 831),g: N" to test S03-T3 context parsing
%                            Only used when data_start > 0  (default: 0)
%   context_decimation_rate - When >= 0, prepend "decimation_rate = N;" line to
%                            context block text (before r:NNN,g:GGG line).
%                            -1 = omit (default: -1)
%   fid_onset_delay         - When > 0, prepend N complex zeros before FID data.
%                            Shifts FID peak to position (fid_onset_delay+1).
%                            Used to test Pass 0c onset-based grpdly detection.
%                            Only used when data_start > 0  (default: 0)
%
% Output:
%   jdfPath - Absolute path to the created synthetic.jdf file
%
% File layout (legacy mode, data_start == 0):
%   Bytes    0-63:   64-byte preamble  (magic + version flags + zeros)
%   Bytes  64-127:   Block 1: X_OFFSET    (BF in Hz, float64 value)
%   Bytes 128-191:   Block 2: X_SWEEP     (SW in Hz, float64 value)
%   Bytes 192-255:   Block 3: X_PRESCANS  (nucleus string in value field)
%   Bytes 256-319:   Block 4: TOTAL_SCANS (npts as uint32 value)
%   Bytes 320-383:   Block 5: solvent     (solvent string in value field)
%   Bytes 384-end:   FID data (LE float64, sequential: all reals then all imags)
%
%   loadJeol.m derives data_offset = filesize - npts * 2 * 8 = 384 (correct).
%
% File layout (real layout mode, data_start > 0):
%   Bytes    0-63:   64-byte preamble
%   Bytes  64-255:   padding zone 1 (zeros; byte 176 = npts as BE uint32)
%   Bytes 256-...:   named 64-byte param blocks
%   Bytes  ...-1287: padding zone 2 (zeros; byte 1284 = data_start as BE uint32)
%   Bytes data_start-...: FID data (LE float64, sequential)
%   Bytes [after FID]:    optional context block text (when context_grpdly > 0)

    p = inputParser;
    addParameter(p, 'bf',               400.0);
    addParameter(p, 'sw_hz',            4000.0);
    addParameter(p, 'npComplex',        1024);
    addParameter(p, 'nucleus',          '1H');
    addParameter(p, 'solvent',          'CDCl3');
    addParameter(p, 'shim_delay_state', '');      % CAL-01g: write SHIM_DELAY_STATE block
    addParameter(p, 'frequencies',      [100]);
    addParameter(p, 'amplitudes',       [1.0]);
    addParameter(p, 'T2',               [0.5]);
    addParameter(p, 'grpdly',           0);       % GRPDLY-01c: DECIMATION_REG value (0 = omit block)
    addParameter(p, 'data_start',                0);  % S03-T1/T2: 0=legacy, >0=real layout mode
    addParameter(p, 'context_grpdly',               0);  % S03-T3: 0=none, >0=append context block
    addParameter(p, 'context_decimation_rate',     -1);  % S03-T3b: -1=omit; >=0=include line
    addParameter(p, 'context_x_offset_ppm',        NaN); % CAL-01x: NaN=omit; numeric=write x_offset line
    addParameter(p, 'fid_onset_delay',              0);  % S03-T3b: prepend N zero pts before FID
    parse(p, varargin{:});
    opt = p.Results;

    if ~isfolder(baseDir); mkdir(baseDir); end
    jdfPath = fullfile(baseDir, 'synthetic.jdf');

    npts = opt.npComplex;
    sw   = opt.sw_hz;
    bf   = opt.bf;
    at   = npts / sw;
    t    = linspace(0, at, npts)';

    % --- Generate synthetic FID (sum of damped complex exponentials) ---
    fid = complex(zeros(npts, 1));
    for k = 1:numel(opt.frequencies)
        fid = fid + opt.amplitudes(k) * ...
              exp(1i * 2 * pi * opt.frequencies(k) * t) .* ...
              exp(-t / opt.T2(k));
    end

    % --- Always write LE float64 (matches real JEOL Delta format) ---
    fout = fopen(jdfPath, 'wb', 'ieee-le');
    if fout == -1
        error('generateSyntheticJeol:cantCreate', 'Cannot create file: %s', jdfPath);
    end
    cleanupObj = onCleanup(@() fclose(fout)); %#ok<NASGU>

    if opt.data_start > 0
        % ===== Real layout mode (S03-T1/T2) =====
        % Param blocks start at byte 256 (after 64-byte preamble + 192-byte padding).
        % Byte 176 holds npts as BE uint32 (within padding zone 1).
        % Byte 1284 holds data_start as BE uint32 (within padding zone 2).
        % This mimics the fixed binary header structure of real JEOL Delta files.
        data_start_val = opt.data_start;
        if data_start_val < 1288
            error('generateSyntheticJeol:dataStartTooSmall', ...
                'data_start must be >= 1288 (need byte 1284 to be within header)');
        end

        % Build param block bytes using make* helpers
        block_buf = [makeParamBlockF64('X_OFFSET', bf * 1e6), ...
                     makeParamBlockF64('X_SWEEP',  sw), ...
                     makeParamBlockStr('X_PRESCANS', opt.nucleus), ...
                     makeParamBlockU32('TOTAL_SCANS', uint32(npts)), ...
                     makeParamBlockStr('solvent', opt.solvent)];
        if ~isempty(opt.shim_delay_state)
            block_buf = [block_buf, makeParamBlockStr('SHIM_DELAY_STATE', opt.shim_delay_state)];
        end
        if opt.grpdly > 0
            block_buf = [block_buf, makeParamBlockF64('DECIMATION_REG', opt.grpdly)];
        end

        % Layout: preamble(64) | pad1(192) | blocks | pad2 | FID
        % Param blocks start at byte 256 (= 64-byte aligned boundary).
        block_start = 256;
        block_end   = block_start + numel(block_buf);  % exclusive
        pad2_len    = data_start_val - block_end;
        if pad2_len < 0
            error('generateSyntheticJeol:dataStartTooSmall', ...
                'data_start=%d cannot fit preamble(256) + param blocks(%d bytes). Increase data_start.', ...
                data_start_val, numel(block_buf));
        end

        % --- Preamble (64 bytes) ---
        preamble = zeros(1, 64, 'uint8');
        preamble(1:8)  = uint8('JEOL.NMR');
        preamble(9)    = uint8(1);  % LE endian
        preamble(10)   = uint8(1);  % major_version
        preamble(11)   = uint8(0);  % minor_version
        preamble(12)   = uint8(2);  % dt_byte
        fwrite(fout, preamble, 'uint8');

        % --- Padding zone 1 (192 bytes: bytes 64-255) with npts at byte 176 ---
        % npts as big-endian uint32 at file byte 176 (0-indexed)
        % = index 176-64+1 = 113 (1-indexed within pad1, since pad1 starts at byte 64)
        % When fid_onset_delay > 0, total written pts = npts + fid_onset_delay
        total_npts = npts + opt.fid_onset_delay;
        pad1 = zeros(1, 192, 'uint8');
        npts_be = flip(typecast(uint32(total_npts), 'uint8'));   % big-endian
        pad1_npts_idx = 176 - 64 + 1;  % = 113
        pad1(pad1_npts_idx : pad1_npts_idx + 3) = npts_be;
        fwrite(fout, pad1, 'uint8');  % file position now = 256

        % --- Param blocks ---
        fwrite(fout, block_buf, 'uint8');  % file position now = block_end

        % --- Padding zone 2 (bytes block_end .. data_start-1) with data_start at byte 1284 ---
        % data_start as big-endian uint32 at file byte 1284 (0-indexed)
        % = index (1284 - block_end + 1) within pad2 (1-indexed)
        pad2 = zeros(1, pad2_len, 'uint8');
        ds_be       = flip(typecast(uint32(data_start_val), 'uint8'));  % big-endian
        pad2_ds_idx = 1284 - block_end + 1;  % 1-indexed within pad2
        if pad2_ds_idx >= 1 && pad2_ds_idx + 3 <= pad2_len
            pad2(pad2_ds_idx : pad2_ds_idx + 3) = ds_be;
        end
        fwrite(fout, pad2, 'uint8');  % file position now = data_start_val

        % --- FID data (sequential LE float64: all reals then all imags) ---
        % Optional prepend: fid_onset_delay zero pts shift FID peak to position (delay+1)
        if opt.fid_onset_delay > 0
            fid_to_write = [complex(zeros(opt.fid_onset_delay, 1)); fid];
        else
            fid_to_write = fid;
        end
        fwrite(fout, real(fid_to_write), 'float64');
        fwrite(fout, imag(fid_to_write), 'float64');

        % --- Optional context block text ---
        % decimation_rate line + r:NNN(MMM),g:GGG pattern (S03-T3 / S03-T3b)
        ctx_text = '';
        if opt.context_decimation_rate >= 0
            ctx_text = [ctx_text, sprintf('decimation_rate = %d;\n', opt.context_decimation_rate)];
        end
        if opt.context_grpdly > 0
            ctx_text = [ctx_text, sprintf('r: 832( 831),g: %d\n', opt.context_grpdly)];
        end
        if isfinite(opt.context_x_offset_ppm)
            ctx_text = [ctx_text, sprintf('acquisition\n    x_offset             => %d[ppm];\n', round(opt.context_x_offset_ppm))];
        end
        if ~isempty(ctx_text)
            fwrite(fout, uint8(ctx_text), 'uint8');
        end

    else
        % ===== Legacy mode (original behavior) =====
        % ===== 64-byte preamble =====
        fwrite(fout, uint8('JEOL.NMR'),        'uint8');  % bytes  0-7:  magic
        fwrite(fout, uint8(1),                  'uint8');  % byte   8:    endian=LE
        fwrite(fout, uint8(1),                  'uint8');  % byte   9:    major_version=1
        fwrite(fout, uint8(0),                  'uint8');  % byte  10:    minor_version=0
        fwrite(fout, uint8(2),                  'uint8');  % byte  11:    dt_byte=2
        fwrite(fout, zeros(1, 52, 'uint8'),    'uint8');  % bytes 12-63: padding

        % ===== 5 named parameter blocks (64 bytes each) =====
        writeParamBlockF64(fout, 'X_OFFSET',    bf * 1e6);        % BF in Hz
        writeParamBlockF64(fout, 'X_SWEEP',     sw);              % SW in Hz
        writeParamBlockStr(fout, 'X_PRESCANS',  opt.nucleus);     % nucleus
        writeParamBlockU32(fout, 'TOTAL_SCANS', uint32(npts));    % npts
        writeParamBlockStr(fout, 'solvent',     opt.solvent);     % solvent

        % CAL-01g: optionally write SHIM_DELAY_STATE block (for testing shim-solvent fallback)
        if ~isempty(opt.shim_delay_state)
            writeParamBlockStr(fout, 'SHIM_DELAY_STATE', opt.shim_delay_state);
        end

        % GRPDLY-01c: optionally write DECIMATION_REG block
        if opt.grpdly > 0
            writeParamBlockF64(fout, 'DECIMATION_REG', opt.grpdly);
        end

        % data_offset = filesize - npts*16 (automatically correct regardless of block count)

        % ===== FID data (sequential LE float64: all reals then all imags) =====
        fwrite(fout, real(fid), 'float64');
        fwrite(fout, imag(fid), 'float64');
    end
end

%% ====================================================================
%  makeParamBlockF64 - Return 64-byte block (as uint8 row vector) with float64 value
%  ====================================================================
function buf = makeParamBlockF64(name, value)
    buf = zeros(1, 64, 'uint8');
    buf(1:4)   = typecast(uint32(1), 'uint8');        % tc = 1
    buf(5:32)  = makeBlockNameBytes(name);             % name (28 B)
    % flags: bytes 33-48 = zeros (default)
    buf(49:56) = typecast(double(value), 'uint8');     % value (8 B, LE float64)
    % pad: bytes 57-64 = zeros (default)
end

%% ====================================================================
%  makeParamBlockU32 - Return 64-byte block (as uint8 row vector) with uint32 value
%  ====================================================================
function buf = makeParamBlockU32(name, value)
    buf = zeros(1, 64, 'uint8');
    buf(1:4)   = typecast(uint32(2), 'uint8');        % tc = 2
    buf(5:32)  = makeBlockNameBytes(name);             % name (28 B)
    % flags: bytes 33-48 = zeros (default)
    buf(49:52) = typecast(uint32(value), 'uint8');    % value (4 B, LE uint32)
    % bytes 53-64 = zeros (extra pad)
end

%% ====================================================================
%  makeParamBlockStr - Return 64-byte block (as uint8 row vector) with ASCII string value
%  ====================================================================
function buf = makeParamBlockStr(name, str)
    buf = zeros(1, 64, 'uint8');
    buf(1:4)   = typecast(uint32(3), 'uint8');        % tc = 3
    buf(5:32)  = makeBlockNameBytes(name);             % name (28 B)
    % flags: bytes 33-48 = zeros (default)
    src = uint8(str);
    n   = min(numel(src), 8);
    buf(49:48+n) = src(1:n);                           % value (8 B, ASCII+NUL)
    % pad: bytes 57-64 = zeros (default)
end

%% ====================================================================
%  makeBlockNameBytes - Return 28-byte null-padded ASCII name as uint8 row vector
%  ====================================================================
function buf = makeBlockNameBytes(name)
    buf = zeros(1, 28, 'uint8');
    src = uint8(name);
    n   = min(numel(src), 28);
    buf(1:n) = src(1:n);
end

%% ====================================================================
%  writeParamBlockF64 - 64-byte block with float64 value (bytes 48-55)
%  ====================================================================
function writeParamBlockF64(fout, name, value)
    fwrite(fout, uint32(1),             'uint32');  % tc (4 B)
    writeBlockName(fout, name);                      % name (28 B)
    fwrite(fout, zeros(1,16,'uint8'),   'uint8');   % flags (16 B)
    fwrite(fout, value,                 'float64'); % value (8 B)
    fwrite(fout, zeros(1, 8, 'uint8'), 'uint8');   % pad   (8 B)
end

%% ====================================================================
%  writeParamBlockU32 - 64-byte block with uint32 value (bytes 48-51)
%  ====================================================================
function writeParamBlockU32(fout, name, value)
    fwrite(fout, uint32(2),             'uint32');  % tc (4 B)
    writeBlockName(fout, name);                      % name (28 B)
    fwrite(fout, zeros(1,16,'uint8'),   'uint8');   % flags (16 B)
    fwrite(fout, value,                 'uint32'); % value (4 B)
    fwrite(fout, zeros(1, 4, 'uint8'), 'uint8');   % +4 zeros ↁE8 B total
    fwrite(fout, zeros(1, 8, 'uint8'), 'uint8');   % pad   (8 B)
end

%% ====================================================================
%  writeParamBlockStr - 64-byte block with ASCII string in value field
%  ====================================================================
function writeParamBlockStr(fout, name, str)
    fwrite(fout, uint32(3),             'uint32');  % tc (4 B)
    writeBlockName(fout, name);                      % name (28 B)
    fwrite(fout, zeros(1,16,'uint8'),   'uint8');   % flags (16 B)
    buf    = zeros(1, 8, 'uint8');
    src    = uint8(str);
    n      = min(numel(src), 8);
    buf(1:n) = src(1:n);
    fwrite(fout, buf,                   'uint8');   % value (8 B, ASCII+NUL)
    fwrite(fout, zeros(1, 8, 'uint8'), 'uint8');   % pad   (8 B)
end

%% ====================================================================
%  writeBlockName - Write a 28-byte null-padded ASCII block name
%  ====================================================================
function writeBlockName(fout, name)
    buf    = zeros(1, 28, 'uint8');
    src    = uint8(name);
    n      = min(numel(src), 28);
    buf(1:n) = src(1:n);
    fwrite(fout, buf, 'uint8');
end
