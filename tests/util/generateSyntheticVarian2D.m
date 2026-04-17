function synthPath = generateSyntheticVarian2D(outputDir, opts)
% generateSyntheticVarian2D - Create a synthetic Varian 2D .fid dataset
%
% Usage:
%   synthPath = generateSyntheticVarian2D(tempdir);
%   synthPath = generateSyntheticVarian2D(tempdir, ...
%       sfrq=600.0, sw=6000.0, sw1=6000.0, npF2=256, ni=16, ...
%       frequencies=[100, 80], amplitudes=1.0, T2=0.1, T1=0.05);
%
% Options (arguments block):
%   sfrq        - F2 observer frequency MHz     (default: 600.0)
%   sw          - F2 sweep width Hz             (default: 6000.0)
%   npF2        - F2 complex points (np/2)      (default: 256)
%   sw1         - F1 sweep width Hz             (default: 6000.0)
%   ni          - Number of t1 increments       (default: 16)
%   dfrq        - F1 decoupler frequency MHz    (default: same as sfrq)
%   dn2         - Third-channel nucleus label    (default: "" = omit from procpar)
%                 Set to "N15" to test 15N indirect detection in loadVarian.
%                 When non-empty, the 'dn2' procpar entry is written; loadVarian
%                 uses dfrq2/sfrq gyromagnetic ratio to trigger is15N_f1 detection.
%   dfrq2       - Third-channel frequency MHz    (default: -1 = same as dfrq)
%                 Written as 'dfrq2' in procpar regardless of dn2.
%                 Set explicitly (e.g. 81.05 at sfrq=800) to simulate 15N channel.
%   nucleus1    - F2 nucleus                    (default: "H1")
%   nucleus2    - F1 nucleus                    (default: "H1")
%   seqfil      - Pulse sequence name           (default: "gCOSY")
%   frequencies - [nPeaks x 2]: [f2_Hz, f1_Hz] (default: [100, 80])
%   amplitudes  - peak amplitudes               (default: [1.0])
%   T2          - F2 T2 relaxation s            (default: [0.1])
%   T1          - F1 T1 relaxation s            (default: [0.05])
%   phaseMode   - 1=QF, 2=States               (default: 2)
%
% Output:
%   synthPath - Full path to the generated .fid folder

    arguments
        outputDir (1,1) string
        opts.sfrq       (1,1) double = 600.0
        opts.sw         (1,1) double = 6000.0
        opts.npF2       (1,1) double = 256
        opts.sw1        (1,1) double = 6000.0
        opts.ni         (1,1) double = 16
        opts.dfrq       (1,1) double = -1          % -1 = use sfrq
        opts.reffrq     (1,1) double = -1          % F2 TMS reference freq MHz (-1 = omit from procpar)
        opts.reffrq1    (1,1) double = -1          % F1 TMS reference freq MHz (-1 = omit from procpar)
        opts.dn2        (1,1) string = ""           % third channel nucleus ('N15' etc.)  '' = omit
        opts.dfrq2      (1,1) double = -1          % third channel frequency MHz (-1 = same as dfrq)
        opts.nucleus1   (1,1) string = "H1"
        opts.nucleus2   (1,1) string = "H1"
        opts.seqfil     (1,1) string = "gCOSY"
        opts.frequencies (1,:) double = [100, 80]
        opts.amplitudes  (1,:) double = [1.0]
        opts.T2          (1,:) double = [0.1]
        opts.T1          (1,:) double = [0.05]
        opts.phaseMode  (1,1) double = 2           % 2=States
    end

    synthPath = fullfile(outputDir, 'synthetic2d.fid');
    if ~isfolder(synthPath); mkdir(synthPath); end

    nF2 = opts.npF2;
    ni  = opts.ni;
    swF2 = opts.sw;
    swF1 = opts.sw1;

    if opts.dfrq < 0
        dfrq = opts.sfrq;
    else
        dfrq = opts.dfrq;
    end

    if opts.dfrq2 < 0
        dfrq2 = dfrq;
    else
        dfrq2 = opts.dfrq2;
    end

    np = nF2 * 2;       % total real+imag points per FID
    at = nF2 / swF2;    % acquisition time in s

    % For States mode (phaseMode=2): nblocks = 2*ni (cos+sin per t1 inc)
    % For QF mode (phaseMode=1):     nblocks = ni
    if opts.phaseMode == 2
        nblocks = 2 * ni;
    else
        nblocks = ni;
    end

    % Time axes
    t2 = (0:nF2-1)' / swF2;
    t1 = (0:ni-1)' / swF1;

    % Frequencies
    freqs = opts.frequencies;
    if isvector(freqs)
        freqs = freqs(:)';
        if numel(freqs) == 2
            freqs = [freqs(1), freqs(2)];
        else
            freqs = [freqs(1), freqs(1)];
        end
    end
    if size(freqs, 2) ~= 2
        error('frequencies must be [nPeaks x 2]');
    end
    nPeaks = size(freqs, 1);

    amps = opts.amplitudes;
    if numel(amps) < nPeaks; amps(end+1:nPeaks) = amps(end); end

    T2 = opts.T2;
    if numel(T2) < nPeaks; T2(end+1:nPeaks) = T2(end); end

    T1vals = opts.T1;
    if numel(T1vals) < nPeaks; T1vals(end+1:nPeaks) = T1vals(end); end

    % --- Generate 2D FID blocks ---
    % Each block is one FID (nF2 complex points)
    % States mode: block 2m-1 = cos(f1*t1_m), block 2m = sin(f1*t1_m)
    fidBlocks = zeros(nF2, nblocks);    % (nF2 x nblocks) complex

    for k = 1:nPeaks
        f2k = freqs(k, 1);
        f1k = freqs(k, 2);
        fid_f2 = amps(k) * exp(1i * 2*pi * f2k .* t2) .* exp(-t2 / T2(k));

        for m = 1:ni
            t1_m = t1(m);
            decay = exp(-t1_m / T1vals(k));

            if opts.phaseMode == 2    % States
                % cos component (odd block: 2m-1)
                fidBlocks(:, 2*m-1) = fidBlocks(:, 2*m-1) + ...
                    fid_f2 * (cos(2*pi * f1k * t1_m) * decay);
                % sin component (even block: 2m)
                fidBlocks(:, 2*m)   = fidBlocks(:, 2*m) + ...
                    fid_f2 * (sin(2*pi * f1k * t1_m) * decay);
            else                      % QF
                fidBlocks(:, m) = fidBlocks(:, m) + ...
                    fid_f2 * (cos(2*pi * f1k * t1_m) * decay);
            end
        end
    end

    % --- Write procpar ---
    procparPath = fullfile(synthPath, 'procpar');
    writeProcpar(procparPath, opts, np, at, nblocks, ni, dfrq, dfrq2, opts.reffrq, opts.reffrq1);

    % --- Write fid binary (Big-endian, float32, Varian format) ---
    fidFilePath = fullfile(synthPath, 'fid');
    writeFidBinary(fidFilePath, fidBlocks, np, nblocks);
end

%% ====================================================================
function writeProcpar(filepath, opts, np, at, nblocks, ni, dfrq, dfrq2, reffrq, reffrq1)
    fid = fopen(filepath, 'w');
    c   = onCleanup(@() fclose(fid));

    % phase parameter: [1 2] for States, [1] for QF
    if opts.phaseMode == 2
        phaseValues = '2 1 2';   % nvals=2, val1=1, val2=2
    else
        phaseValues = '1 1';     % nvals=1, val1=1
    end

    writeNumParam(fid, 'sfrq',   1, opts.sfrq);
    writeNumParam(fid, 'sw',     1, opts.sw);
    writeNumParam(fid, 'np',     7, np);
    writeNumParam(fid, 'at',     1, at);
    writeNumParam(fid, 'sw1',    1, opts.sw1);
    writeNumParam(fid, 'ni',     7, ni);
    writeNumParam(fid, 'dfrq',   5, dfrq);
    writeNumParam(fid, 'dfrq2',  5, dfrq2);
    if reffrq >= 0
        writeNumParam(fid, 'reffrq',  1, reffrq);
    end
    if reffrq1 >= 0
        writeNumParam(fid, 'reffrq1', 1, reffrq1);
    end
    writeStrParam(fid, 'tn',     char(opts.nucleus1));
    writeStrParam(fid, 'dn',     char(opts.nucleus2));
    if opts.dn2 ~= ""
        writeStrParam(fid, 'dn2', char(opts.dn2));
    end
    writeStrParam(fid, 'seqfil', char(opts.seqfil));
    writeStrParam(fid, 'solvent','CDCl3');
    writeNumParam(fid, 'temp',   1, 25.0);
    % phase: special multi-value param
    fprintf(fid, 'phase 7 1 8 0 1 2 1 0 1 64\n');
    fprintf(fid, '%s\n', phaseValues);
    fprintf(fid, '0\n');
end

function writeNumParam(fid, name, type, value)
    fprintf(fid, '%s %d 1 1000000000 -1000000000 0 2 1 0 1 64\n', name, type);
    fprintf(fid, '1 %.10g\n', value);
    fprintf(fid, '0\n');
end

function writeStrParam(fid, name, value)
    fprintf(fid, '%s 2 2 8 0 0 2 1 0 1 64\n', name);
    fprintf(fid, '1 "%s"\n', value);
    fprintf(fid, '0\n');
end

%% ====================================================================
function writeFidBinary(filepath, fidBlocks, np, nblocks)
% Varian fid binary: big-endian, float32

    fid = fopen(filepath, 'wb', 'ieee-be');
    c   = onCleanup(@() fclose(fid));

    ebytes   = 4;            % float32
    tbytes   = np * ebytes;
    bbytes   = tbytes + 28;  % block size = data + block header
    vers_id  = 0;
    status   = 7;            % bits 0,1,2 = float32 FID
    nbheaders = 1;

    % --- File header (32 bytes) ---
    fwrite(fid, nblocks,  'int32');
    fwrite(fid, 1,        'int32');   % ntraces
    fwrite(fid, np,       'int32');
    fwrite(fid, ebytes,   'int32');
    fwrite(fid, tbytes,   'int32');
    fwrite(fid, bbytes,   'int32');
    fwrite(fid, vers_id, 'int16');
    fwrite(fid, status,  'int16');
    fwrite(fid, nbheaders,'int32');

    % --- Write each block ---
    for b = 1:nblocks
        % Block header (28 bytes)
        fwrite(fid, 1,    'int16');   % scale
        fwrite(fid, 0,    'int16');   % status
        fwrite(fid, b,    'int16');   % index
        fwrite(fid, 0,    'int16');   % mode
        fwrite(fid, 0,    'int32');   % ctcount
        fwrite(fid, 0.0,  'float32'); % lpval
        fwrite(fid, 0.0,  'float32'); % rpval
        fwrite(fid, 0.0,  'float32'); % lvl
        fwrite(fid, 0.0,  'float32'); % tlt

        % Data (interleaved real/imag)
        fidC = fidBlocks(:, b);        % (nF2 x 1) complex
        rawData = zeros(np, 1, 'single');
        rawData(1:2:end) = real(fidC);
        rawData(2:2:end) = imag(fidC);
        fwrite(fid, rawData, 'float32');
    end
end
