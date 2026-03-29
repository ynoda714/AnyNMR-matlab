function jdfPath = generateSyntheticJeol(baseDir, varargin)
% generateSyntheticJeol - Create a minimal synthetic JEOL .jdf file
%
% Usage:
%   jdfPath = generateSyntheticJeol(baseDir, 'bf', 400, 'sw_hz', 4000, ...)
%
% Options (name-value):
%   bf          - Transmitter frequency MHz      (default: 400.0)
%   sw_hz       - Spectral width Hz              (default: 4000.0)
%   npComplex   - Complex data points            (default: 1024)
%   nucleus     - Nucleus string (max 8 chars)   (default: '1H')
%   solvent     - Solvent string (max 8 chars)   (default: 'CDCl3')
%   frequencies - Signal frequencies in Hz       (default: [100])
%   amplitudes  - Signal amplitudes              (default: [1.0])
%   T2          - T2 relaxation times s          (default: [0.5])
%
% Output:
%   jdfPath - Absolute path to the created synthetic.jdf file
%
% File layout (real JEOL Delta format):
%   Bytes    0-63:   64-byte preamble  (magic + version flags + zeros)
%   Bytes  64-127:   Block 1: X_OFFSET    (BF in Hz, float64 value)
%   Bytes 128-191:   Block 2: X_SWEEP     (SW in Hz, float64 value)
%   Bytes 192-255:   Block 3: X_PRESCANS  (nucleus string in value field)
%   Bytes 256-319:   Block 4: TOTAL_SCANS (npts as uint32 value)
%   Bytes 320-383:   Block 5: solvent     (solvent string in value field)
%   Bytes 384-end:   FID data (LE float64, sequential: all reals then all imags)
%
% loadJeol.m derives data_offset = filesize - npts * 2 * 8 = 384 (correct).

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
    addParameter(p, 'grpdly',           0);  % GRPDLY-01c: DECIMATION_REG value (0 = omit block)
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
