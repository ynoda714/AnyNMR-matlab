function jdfPath = generateSyntheticJeol2D(baseDir, varargin)
% generateSyntheticJeol2D - Create a minimal synthetic JEOL 2D .jdf file
%
% Usage:
%   jdfPath = generateSyntheticJeol2D(baseDir, 'bf', 400, ...)
%
% Options (name-value):
%   bf          - F2 transmitter frequency MHz   (default: 400.0)
%   sw_hz       - F2 spectral width Hz           (default: 4000.0)
%   nF2         - F2 complex points              (default: 128)
%   bf2_hz      - F1 base frequency Hz; NaN = omit Y_OFFSET block (default: bf * 1e6)
%   sw2_hz      - F1 spectral width Hz           (default: 4000.0)
%   nF1         - F1 increments (t1 count)       (default: 16)
%   nucleus     - F2 nucleus (X_PRESCANS)        (default: '1H')
%   nucleus2    - F1 nucleus (Y_PRESCANS)        (default: '1H')
%   solvent     - Solvent string                 (default: 'CDCl3')
%   frequencies - [nPeaks x 2]: [f2_Hz, f1_Hz]  (default: [100, 80])
%   amplitudes  - Peak amplitudes                (default: [1.0])
%   T2          - F2 T2 relaxation times s       (default: [0.1])
%   T1          - F1 T1 relaxation times s       (default: [0.05])
%
% Output:
%   jdfPath - Absolute path to the created synthetic_2d.jdf file
%
% File layout:
%   64-byte preamble
%   9 named 64-byte parameter blocks:
%     X_OFFSET    (F2 BF in Hz, float64)
%     X_SWEEP     (F2 SW in Hz, float64)
%     X_PRESCANS  (F2 nucleus, string)
%     TOTAL_SCANS (nF2, uint32) 
%     solvent     (solvent, string)
%     Y_OFFSET    (F1 BF in Hz, float64)
%     Y_FREQ      (F1 SW in Hz, float64)
%     Y_PRESCANS  (F1 nucleus, string)
%     Y_LOOP      (nF1, float64)
%     MOD_RETURN  (nF2, uint32)
%   FID: nF1 rows, each row = real[nF2] then imag[nF2] (LE float32 / single)
%   NOTE: JEOL Delta 2D instruments store FID as float32 (single precision),
%         unlike 1D FID which is float64. loadJeol derives:
%   data_offset = filesize - nF1 * nF2 * 2 * 4

    p = inputParser;
    addParameter(p, 'bf',          400.0);
    addParameter(p, 'sw_hz',       4000.0);
    addParameter(p, 'nF2',         128);
    addParameter(p, 'bf2_hz',      -1);        % -1 = use bf * 1e6
    addParameter(p, 'sw2_hz',      4000.0);
    addParameter(p, 'nF1',         16);
    addParameter(p, 'nucleus',     '1H');
    addParameter(p, 'nucleus2',    '1H');
    addParameter(p, 'solvent',     'CDCl3');
    addParameter(p, 'frequencies', [100, 80]);
    addParameter(p, 'amplitudes',  [1.0]);
    addParameter(p, 'T2',          [0.1]);
    addParameter(p, 'T1',          [0.05]);
    addParameter(p, 'dtype',       'float32');  % BUG-02c: 'float32'|'float64'
    addParameter(p, 'nativeSign',  false);     % true = conj(fidMatrix) to simulate
                                              % JEOL-FID-01 inverted imag convention
    parse(p, varargin{:});
    opt = p.Results;

    if ~isfolder(baseDir); mkdir(baseDir); end
    jdfPath = fullfile(baseDir, 'synthetic_2d.jdf');

    nF2  = opt.nF2;
    nF1  = opt.nF1;
    swF2 = opt.sw_hz;
    swF1 = opt.sw2_hz;
    bfF2 = opt.bf;                    % MHz
    omitYOffset = isnan(opt.bf2_hz);
    if omitYOffset
        bfF1_hz = NaN;               % will be omitted from file
    elseif opt.bf2_hz < 0
        bfF1_hz = bfF2 * 1e6;        % Hz (default: same as F2)
    else
        bfF1_hz = opt.bf2_hz;        % Hz
    end

    % Time axes
    atF2 = nF2 / swF2;
    atF1 = nF1 / swF1;
    tF2  = linspace(0, atF2, nF2)';   % (nF2 x 1)
    tF1  = linspace(0, atF1, nF1);    % (1 x nF1)

    % --- Generate 2D FID matrix (nF2 x nF1) ---
    % Each column k: F2 FID modulated by F1 frequency at increment k
    nPeaks = numel(opt.amplitudes);
    freqs  = opt.frequencies;
    if size(freqs, 1) == 1 && nPeaks == 1
        freqs = freqs(:)';    % ensure row [1 x 2]
    end

    fidMatrix = complex(zeros(nF2, nF1));
    for pk = 1:nPeaks
        f2 = freqs(pk, 1);
        f1 = freqs(pk, 2);
        T2 = opt.T2(min(pk, end));
        T1 = opt.T1(min(pk, end));
        A  = opt.amplitudes(pk);

        % F2: decaying sinusoid for each column
        f2col = A * exp(1i * 2*pi * f2 * tF2) .* exp(-tF2 / T2);  % (nF2 x 1)
        % F1: amplitude modulation along t1 increments (States: complex)
        f1row = exp(1i * 2*pi * f1 * tF1) .* exp(-tF1 / T1);       % (1 x nF1)

        fidMatrix = fidMatrix + f2col .* f1row;
    end

    % --- Write JEOL JDF file ---
    fout = fopen(jdfPath, 'wb', 'ieee-le');
    if fout == -1
        error('generateSyntheticJeol2D:cantCreate', ...
            'Cannot create file: %s', jdfPath);
    end
    cleanupObj = onCleanup(@() fclose(fout)); %#ok<NASGU>

    % ===== 64-byte preamble =====
    fwrite(fout, uint8('JEOL.NMR'),        'uint8');  % bytes  0-7
    fwrite(fout, uint8(1),                  'uint8');  % byte   8: endian=LE
    fwrite(fout, uint8(1),                  'uint8');  % byte   9: major=1
    fwrite(fout, uint8(0),                  'uint8');  % byte  10: minor=0
    fwrite(fout, uint8(2),                  'uint8');  % byte  11: dt_byte
    fwrite(fout, zeros(1, 52, 'uint8'),    'uint8');  % bytes 12-63: padding

    % ===== Named parameter blocks (64 bytes each) =====
    % F2 parameters (matching 1D JEOL format)
    writeParamBlockF64_2D(fout, 'X_OFFSET',    bfF2 * 1e6);      % F2 BF in Hz
    writeParamBlockF64_2D(fout, 'X_SWEEP',     swF2);             % F2 SW in Hz
    writeParamBlockStr_2D(fout, 'X_PRESCANS',  opt.nucleus);      % F2 nucleus
    writeParamBlockU32_2D(fout, 'TOTAL_SCANS', uint32(nF2));      % F2 npts

    % Solvent
    writeParamBlockStr_2D(fout, 'solvent',     opt.solvent);

    % F1 parameters (2D specific)
    if ~omitYOffset
        writeParamBlockF64_2D(fout, 'Y_OFFSET', bfF1_hz);         % F1 BF in Hz (optional)
    end
    writeParamBlockF64_2D(fout, 'Y_FREQ',      swF1);             % F1 SW in Hz
    writeParamBlockStr_2D(fout, 'Y_PRESCANS',  opt.nucleus2);     % F1 nucleus
    writeParamBlockF64_2D(fout, 'Y_LOOP',      double(nF1));      % F1 increments
    writeParamBlockU32_2D(fout, 'MOD_RETURN',  uint32(nF2));      % F2 size (uint32)

    % ===== 2D FID data =====
    % Layout: nF1 rows, each row = real[nF2] then imag[nF2]
    % Precision: float32 by default (JEOL Delta), float64 for newer JEOL (BUG-02c).
    %
    % JEOL-FID-01 nativeSign mode: real JEOL Delta instruments store the FID with
    % inverted imaginary sign (imag = -sin instead of +sin).  This is equivalent to
    % writing conj(fidMatrix).  When nativeSign=true the test file accurately
    % reproduces the on-disk layout of an actual JEOL 2D JDF, so that loading the
    % file with loadJeol (which applies conj() to correct JEOL-FID-01) and then
    % running doFFT2D produces peaks at the expected POSITIVE Hz positions.
    writeMatrix = fidMatrix;
    if opt.nativeSign
        writeMatrix = conj(fidMatrix);  % simulate JEOL inverted imag convention
    end
    useFl64 = strcmpi(opt.dtype, 'float64');
    for k = 1:nF1
        if useFl64
            fwrite(fout, double(real(writeMatrix(:, k))), 'float64');
            fwrite(fout, double(imag(writeMatrix(:, k))), 'float64');
        else
            fwrite(fout, single(real(writeMatrix(:, k))), 'float32');
            fwrite(fout, single(imag(writeMatrix(:, k))), 'float32');
        end
    end
end

function writeParamBlockF64_2D(fout, name, value)
    fwrite(fout, uint32(1),             'uint32');
    writeBlockName_2D(fout, name);
    fwrite(fout, zeros(1,16,'uint8'),   'uint8');
    fwrite(fout, value,                 'float64');
    fwrite(fout, zeros(1, 8, 'uint8'), 'uint8');
end

function writeParamBlockU32_2D(fout, name, value)
    fwrite(fout, uint32(2),             'uint32');
    writeBlockName_2D(fout, name);
    fwrite(fout, zeros(1,16,'uint8'),   'uint8');
    fwrite(fout, value,                 'uint32');
    fwrite(fout, zeros(1, 4, 'uint8'), 'uint8');
    fwrite(fout, zeros(1, 8, 'uint8'), 'uint8');
end

function writeParamBlockStr_2D(fout, name, str)
    fwrite(fout, uint32(3),             'uint32');
    writeBlockName_2D(fout, name);
    fwrite(fout, zeros(1,16,'uint8'),   'uint8');
    buf    = zeros(1, 8, 'uint8');
    src    = uint8(str);
    n      = min(numel(src), 8);
    buf(1:n) = src(1:n);
    fwrite(fout, buf,                   'uint8');
    fwrite(fout, zeros(1, 8, 'uint8'), 'uint8');
end

function writeBlockName_2D(fout, name)
    buf    = zeros(1, 28, 'uint8');
    src    = uint8(name);
    n      = min(numel(src), 28);
    buf(1:n) = src(1:n);
    fwrite(fout, buf, 'uint8');
end
