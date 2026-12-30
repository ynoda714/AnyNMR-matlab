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
%   nucleus     - F2 nucleus (X_DOMAIN)          (default: '1H')
%   nucleus2    - F1 nucleus (Y_DOMAIN)          (default: '1H')
%   solvent     - Solvent string                 (default: 'CDCl3')
%   frequencies - [nPeaks x 2]: [f2_Hz, f1_Hz]  (default: [100, 80])
%   amplitudes  - Peak amplitudes                (default: [1.0])
%   T2          - F2 T2 relaxation times s       (default: [0.1])
%   T1          - F1 T1 relaxation times s       (default: [0.05])
%   dtype       - 'float32' or 'float64'         (default: 'float32')
%   nativeSign  - true = store the signs as JEOL Delta does, so that the
%                 loaded and transformed peak is at +f2, +f1 (default: false)
%
% Output:
%   jdfPath - Absolute path to the created synthetic_2d.jdf file
%
% File layout (see writeSyntheticJdf): a (real_complex, real_complex) data
% set, i.e. two sections (real, imaginary), each stored as square submatrices
% of edge 32 (Two_D) or 4 (Small_Two_D, when the size is not a multiple of 32).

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
    writeMatrix = fidMatrix;
    if opt.nativeSign
        % JEOL stores the F2 sign inverted; the N-type F1 sign is as written
        writeMatrix = complex(zeros(nF2, nF1));
        for pk = 1:nPeaks
            f2col = opt.amplitudes(pk) * exp(-1i * 2*pi * freqs(pk, 1) * tF2) ...
                .* exp(-tF2 / opt.T2(min(pk, end)));
            f1row = exp(1i * 2*pi * freqs(pk, 2) * tF1) .* exp(-tF1 / opt.T1(min(pk, end)));
            writeMatrix = writeMatrix + f2col .* f1row;
        end
    end

    edge = 32;
    format = 2;
    if mod(nF2, edge) ~= 0 || mod(nF1, edge) ~= 0
        edge = 4;
        format = 12;
    end
    payload = [toSubmatrices(real(writeMatrix), edge); ...
               toSubmatrices(imag(writeMatrix), edge)];

    params = { ...
        'X_POINTS', int32(nF2),     ''; ...
        'X_DOMAIN', opt.nucleus,    ''; ...
        'X_OFFSET', 0,              'ppm'; ...
        'X_FREQ',   bfF2 * 1e6,     'Hz'; ...
        'X_SWEEP',  swF2,           'Hz'; ...
        'Y_POINTS', int32(nF1),     ''; ...
        'Y_DOMAIN', opt.nucleus2,   ''; ...
        'Y_OFFSET', 0,              'ppm'};
    if ~omitYOffset
        params(end+1, :) = {'Y_FREQ', bfF1_hz, 'Hz'};
    end
    params = [params; { ...
        'Y_SWEEP',  swF1,           'Hz'; ...
        'solvent',  opt.solvent,    ''}];

    writeSyntheticJdf(jdfPath, params, payload, ...
        'points', [nF2, nF1], 'axisType', [4, 4], ...
        'dataFormat', format, 'precision', lower(opt.dtype));
end

function v = toSubmatrices(matrix, edge)
% Order an (nx x ny) matrix as JEOL Delta stores it: square tiles of the
% given edge, x running fastest inside a tile and tiles running x first.
    [nx, ny] = size(matrix);
    tiles = reshape(matrix, edge, nx/edge, edge, ny/edge);
    v = reshape(permute(tiles, [1 3 2 4]), [], 1);
end
