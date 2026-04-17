function outDir = generateSyntheticVarianDOSY(baseDir, opts)
% generateSyntheticVarianDOSY  Create a minimal synthetic Varian DOSY .fid folder
%
% Usage:
%   outDir = generateSyntheticVarianDOSY(baseDir)
%   outDir = generateSyntheticVarianDOSY(baseDir, Name, Value, ...)
%
% Parameters (Name-Value):
%   sfrq_MHz    - Spectrometer frequency (MHz).  Default: 500.0
%   sw_Hz       - Sweep width (Hz).              Default: 6000.0
%   npF2        - Complex data points (F2).      Default: 1024
%   nGrad       - Number of gradient levels.     Default: 16
%   gt1_s       - Gradient pulse width (little delta, s). Default: 0.005
%   del_s       - Diffusion delay (big Delta, s).         Default: 0.1
%   dacToG      - DAC-to-G calibration (G/cm/DAC).        Default: 0.00209
%   gradMin_DAC - Minimum gradient in DAC units.          Default: 2000
%   gradMax_DAC - Maximum gradient in DAC units.          Default: 27000
%   D_coeff     - Diffusion coefficient (m^2/s).          Default: 1e-9
%   T2_s        - Transverse relaxation time (s).         Default: 0.1
%
% Output:
%   outDir - Created .fid directory path
%
% Signal model (Stejskal-Tanner):
%   I(t, g) = exp(-t/T2) * exp(-b*D)
%   b = gamma^2 * delta^2 * (Delta - delta/3) * g^2   [g in T/m]
%   gamma(1H) = 2.6752e8 rad/(s*T)

    arguments
        baseDir     (1,:) char     = tempdir
        opts.sfrq_MHz   (1,1) double = 500.0
        opts.sw_Hz      (1,1) double = 6000.0
        opts.npF2       (1,1) double = 1024
        opts.nGrad      (1,1) double = 16
        opts.gt1_s      (1,1) double = 0.005
        opts.del_s      (1,1) double = 0.1
        opts.dacToG     (1,1) double = 0.00209
        opts.gradMin_DAC (1,1) double = 2000
        opts.gradMax_DAC (1,1) double = 27000
        opts.D_coeff    (1,1) double = 1e-9
        opts.T2_s       (1,1) double = 0.1
    end

    % --- Create output directory ---
    outDir = fullfile(baseDir, 'synthetic_varian_dosy.fid');
    if ~isfolder(outDir)
        mkdir(outDir);
    end

    nF2  = opts.npF2;
    nG   = opts.nGrad;
    at   = nF2 / opts.sw_Hz;           % seconds (acquisition time)
    tVec = linspace(0, at, nF2)';      % time vector (column)

    % Gradient array (DAC units, linearly spaced)
    gradDacVec = round(linspace(opts.gradMin_DAC, opts.gradMax_DAC, nG));

    % Gradient in T/m
    gradTmVec = gradDacVec(:) * opts.dacToG * 0.01;  % column vector

    % Physical constants
    gamma1H = 2.6752e8;   % rad/(s*T) for 1H

    delta  = opts.gt1_s;
    Delta  = opts.del_s;

    % --- Build FID matrix (nF2 x nGrad) ---
    % Signal: complex FID at 10 Hz offset + DOSY attenuation
    % I(t, g) = exp(i*2*pi*f0*t) * exp(-t/T2) * exp(-b*D)
    % b = gamma^2 * delta^2 * (Delta - delta/3) * g^2   [g in T/m]
    % gamma(1H) = 2.6752e8 rad/(s*T)
    f0 = 10.0;   % Hz offset ensures non-zero imaginary part
    fidMatrix = zeros(nF2, nG, 'single');
    for ig = 1:nG
        g  = gradTmVec(ig);
        bVal = gamma1H^2 * delta^2 * (Delta - delta/3) * g^2;
        amp  = exp(-bVal * opts.D_coeff);
        fid  = amp * exp(1i * 2*pi * f0 .* tVec) .* exp(-tVec / opts.T2_s);
        fidMatrix(:, ig) = single(fid);
    end

    % --- Write binary fid (Varian big-endian format) ---
    writeFidBinary(outDir, fidMatrix, nF2, nG);

    % --- Write procpar ---
    writeProcpar(outDir, opts, gradDacVec, nF2, nG, at);

    % --- Write log.xml (empty, for compatibility) ---
    xmlFile = fullfile(outDir, 'log');
    fid = fopen(xmlFile, 'w');
    if fid ~= -1
        fprintf(fid, 'Log\n');
        fclose(fid);
    end
end

% -------------------------------------------------------------------------
function writeFidBinary(outDir, fidMatrix, nF2, nGrad)
% Write Varian big-endian fid file
%   File header: 32 bytes
%   Per block: 28-byte block header + nF2*2 float32 values
%   Data layout: real/imag interleaved per block

    fid = fopen(fullfile(outDir, 'fid'), 'wb', 'ieee-be');
    cleanupObj = onCleanup(@() fclose(fid));

    npts      = nF2 * 2;  % total real+imag points per block
    ebytes    = 4;        % float32
    tbytes    = npts * ebytes;
    bhBytes   = 28;
    bbytes    = tbytes + bhBytes;  % block size (data + block header)
    status    = int16(9);          % S_DATA(1) | S_FLOAT(8)
    nbheaders = int32(1);

    % File header (32 bytes)
    fwrite(fid, int32(nGrad),    'int32');  % nblocks
    fwrite(fid, int32(1),        'int32');  % ntraces per block
    fwrite(fid, int32(npts),     'int32');  % np
    fwrite(fid, int32(ebytes),   'int32');  % ebytes
    fwrite(fid, int32(tbytes),   'int32');  % tbytes
    fwrite(fid, int32(bbytes),   'int32');  % bbytes
    fwrite(fid, int16(0),        'int16');  % vers_id
    fwrite(fid, status,          'int16');  % status
    fwrite(fid, nbheaders,       'int32');  % nbheaders

    for b = 1:nGrad
        % Block header (28 bytes)
        fwrite(fid, int16(0),    'int16');   % scale
        fwrite(fid, int16(0),    'int16');   % status
        fwrite(fid, int16(b),    'int16');   % index
        fwrite(fid, int16(0),    'int16');   % mode
        fwrite(fid, int32(1),    'int32');   % ctcount
        fwrite(fid, single(0),   'float32'); % lpval
        fwrite(fid, single(0),   'float32'); % rpval
        fwrite(fid, single(0),   'float32'); % lvl
        fwrite(fid, single(0),   'float32'); % tlt

        % Data: interleaved real/imag
        col = fidMatrix(:, b);
        interleaved = zeros(nF2 * 2, 1, 'single');
        interleaved(1:2:end) = real(col);
        interleaved(2:2:end) = imag(col);
        fwrite(fid, interleaved, 'float32');
    end
end

% -------------------------------------------------------------------------
function writeProcpar(outDir, opts, gradDacVec, nF2, nGrad, at)
% Write minimal procpar file for synthetic DOSY experiment

    fid = fopen(fullfile(outDir, 'procpar'), 'w');
    cleanupObj = onCleanup(@() fclose(fid));

    function writeReal(name, val)
        fprintf(fid, '%s 1 1 1e18 -1e18 0 2 1 0 1 64\n', name);
        fprintf(fid, '1 %.10g \n', val);
        fprintf(fid, '0 \n');
    end

    function writeInt(name, val)
        fprintf(fid, '%s 7 1 32767 0 1 2 1 0 1 64\n', name);
        fprintf(fid, '1 %d \n', val);
        fprintf(fid, '0 \n');
    end

    function writeStr(name, val)
        fprintf(fid, '%s 2 2 8 0 0 2 1 0 1 64\n', name);
        fprintf(fid, '1 "%s"\n', val);
        fprintf(fid, '0 \n');
    end

    function writeDelay(name, val)
        fprintf(fid, '%s 3 1 14 14 14 2 1 8192 1 64\n', name);
        fprintf(fid, '1 %.10g \n', val);
        fprintf(fid, '0 \n');
    end

    function writeIntArray(name, vals)
        n = numel(vals);
        fprintf(fid, '%s 7 1 32767 0 0 2 1 0 1 64\n', name);
        fprintf(fid, '%d', n);
        fprintf(fid, ' %d', vals);
        fprintf(fid, '\n');
        fprintf(fid, '0 \n');
    end

    % Basic acquisition params
    writeReal('sfrq',     opts.sfrq_MHz);
    writeReal('sw',       opts.sw_Hz);
    writeInt ('np',       nF2 * 2);          % procpar np = real+imag total
    writeReal('at',       at);
    writeStr ('tn',       'H1');
    writeDelay('d1',      1.0);
    writeInt ('nt',       1);
    writeReal('pw',       12.0);
    writeReal('pw90',     9.7);
    writeReal('tof',      0.0);
    writeStr ('seqfil',   'Doneshot');
    writeStr ('solvent',  'D2O');
    writeReal('temp',     25.0);

    % DOSY params
    writeDelay('gt1',     opts.gt1_s);
    writeDelay('del',     opts.del_s);
    writeReal ('DAC_to_G',opts.dacToG);

    % array parameter (arrayed parameter name)
    fprintf(fid, 'array 2 2 256 0 0 2 1 1 1 64\n');
    fprintf(fid, '1 "gzlvl1"\n');
    fprintf(fid, '0 \n');

    % gzlvl1 array values
    writeIntArray('gzlvl1', gradDacVec);

    % arraydim
    writeInt('arraydim', nGrad);

    % ni = 1 (not a 2D experiment)
    writeInt('ni', 1);

    % sw1 = 10 (default, not a spectral 2D)
    writeReal('sw1', 10.0);
end
