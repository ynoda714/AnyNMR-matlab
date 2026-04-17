function synthPath = generateSyntheticVarian(outputDir, opts)
% generateSyntheticVarian - Create a synthetic Varian .fid dataset
%
% Usage:
%   synthPath = generateSyntheticVarian(tempdir);
%   synthPath = generateSyntheticVarian(tempdir, 'sfrq', 400, 'frequencies', [100 250]);
%
% Generates a valid Varian .fid folder (fid + procpar) with a known sinusoidal
% FID signal for testing the loadVarian parser.
%
% Output:
%   synthPath - Full path to the generated .fid folder

    arguments
        outputDir (1,1) string
        opts.sfrq       (1,1) double = 400.0       % MHz
        opts.sw         (1,1) double = 4000.0       % Hz
        opts.npComplex  (1,1) double = 1024         % complex points
        opts.frequencies (1,:) double = [100, 250]   % Hz offsets
        opts.amplitudes  (1,:) double = [1.0, 0.5]
        opts.T2          (1,:) double = [0.5, 0.3]   % seconds
        opts.nucleus    (1,1) string = "H1"
        opts.solvent    (1,1) string = "CDCl3"
        opts.nblocks    (1,1) double = 1            % P11: >1 simulates array/averaging expt
        opts.dtype      (1,1) string = "float32"   % BUG-01b: 'float32'|'float64'|'int32'|'int16'
        opts.d1         (1,1) double = NaN          % ADR-014: repetition delay (s), NaN = omit
        opts.pw         (1,1) double = NaN          % ADR-014: excitation pulse width (us), NaN = omit
        opts.pw90       (1,1) double = NaN          % ADR-014: 90deg pulse width (us), NaN = omit
        opts.reffrq     (1,1) double = NaN          % ref frequency (MHz); NaN = omit
    end

    synthPath = fullfile(outputDir, 'synthetic.fid');
    if ~isfolder(synthPath)
        mkdir(synthPath);
    end

    np = opts.npComplex * 2;    % total real+imag points
    at = opts.npComplex / opts.sw;
    t  = linspace(0, at, opts.npComplex)';

    % --- Generate known FID ---
    fidComplex = zeros(opts.npComplex, 1);
    for k = 1:numel(opts.frequencies)
        fidComplex = fidComplex + opts.amplitudes(k) * ...
            exp(1i * 2 * pi * opts.frequencies(k) * t) .* ...
            exp(-t / opts.T2(k));
    end

    % --- Write procpar ---
    procparPath = fullfile(synthPath, 'procpar');
    writeProcpar(procparPath, opts, np, at);

    % --- Write fid binary (Big-endian, dtype) ---
    fidFilePath = fullfile(synthPath, 'fid');
    writeFidBinary(fidFilePath, fidComplex, np, opts.nblocks, opts.dtype);
end

%% --- Local functions ---

function writeProcpar(filepath, opts, np, at)
    fid = fopen(filepath, 'w');
    cleanupObj = onCleanup(@() fclose(fid));

    writeParam(fid, 'sfrq',    1, opts.sfrq);
    writeParam(fid, 'sw',      1, opts.sw);
    writeParam(fid, 'np',      7, np);
    writeParam(fid, 'at',      1, at);
    writeParam(fid, 'tn',      2, char(opts.nucleus));
    writeParam(fid, 'solvent', 2, char(opts.solvent));
    writeParam(fid, 'temp',    1, 25);
    writeParam(fid, 'seqfil',  2, 'SYNTHETIC');
    writeParam(fid, 'date',    2, datestr(now, 'mmm dd yyyy'));
    writeParam(fid, 'sample',  2, 'synthetic_test');
    writeParam(fid, 'dp',      4, 'y');
    writeParam(fid, 'rfl',     1, 0);
    writeParam(fid, 'rfp',     1, 0);
    if ~isnan(opts.reffrq)
        writeParam(fid, 'reffrq', 1, opts.reffrq);
    end
    if ~isnan(opts.d1)
        writeParam(fid, 'd1',  1, opts.d1);
    end
    if ~isnan(opts.pw)
        writeParam(fid, 'pw',  1, opts.pw);
    end
    if ~isnan(opts.pw90)
        writeParam(fid, 'pw90', 1, opts.pw90);
    end
end

function writeParam(fid, name, type, value)
    % Definition line: name type subtype max min step Ggroup Dgroup prot active intptr
    fprintf(fid, '%s %d 1 1000000000 -1000000000 0 2 1 0 1 64\n', name, type);

    if type == 2 || type == 4  % String/flag
        fprintf(fid, '1 "%s"\n', value);
    else  % Numeric
        if mod(value, 1) == 0
            fprintf(fid, '1 %d \n', value);
        else
            fprintf(fid, '1 %.10g \n', value);
        end
    end

    fprintf(fid, '0 \n');
end

function writeFidBinary(filepath, fidComplex, np, nblocks, dtype)
    if nargin < 4; nblocks = 1; end
    if nargin < 5; dtype = 'float32'; end
    dtype = char(dtype);

    fid = fopen(filepath, 'wb', 'ieee-be');   % Big-endian
    cleanupObj = onCleanup(@() fclose(fid));

    ntraces   = 1;
    vers_id   = 0;
    nbheaders = 1;

    % --- Determine ebytes and status bits from dtype ---
    % Varian status bits (S_DATA=bit0=1, S_32=bit2=4, S_FLOAT=bit3=8)
    switch lower(dtype)
        case 'float64'
            ebytes = 8;
            status = 1 + 8;       % S_DATA + S_FLOAT
            writeType  = 'float64';   % type for fwrite
            zeroClass  = 'double';    % class for zeros()
        case 'int32'
            ebytes = 4;
            status = 1 + 4;       % S_DATA + S_32
            writeType  = 'int32';
            zeroClass  = 'int32';
        case 'int16'
            ebytes = 2;
            status = 1;            % S_DATA only
            writeType  = 'int16';
            zeroClass  = 'int16';
        otherwise  % 'float32' (default)
            ebytes = 4;
            status = 1 + 4 + 8;   % S_DATA + S_32 + S_FLOAT
            writeType  = 'float32';
            zeroClass  = 'single';
    end

    tbytes    = np * ebytes;
    bbytes    = tbytes + 28;                    % data + block header

    % --- File Header (32 bytes) ---
    fwrite(fid, nblocks,   'int32');
    fwrite(fid, ntraces,   'int32');
    fwrite(fid, np,        'int32');
    fwrite(fid, ebytes,    'int32');
    fwrite(fid, tbytes,    'int32');
    fwrite(fid, bbytes,    'int32');
    fwrite(fid, vers_id,   'int16');
    fwrite(fid, status,    'int16');
    fwrite(fid, nbheaders, 'int32');

    % --- Interleaved data buffer ---
    interleaved = zeros(np, 1, zeroClass);
    interleaved(1:2:end) = cast(real(fidComplex), zeroClass);
    interleaved(2:2:end) = cast(imag(fidComplex), zeroClass);

    % --- Write each block ---
    for b = 1:nblocks
        % Block Header (28 bytes)
        fwrite(fid, 0,      'int16');      % scale
        fwrite(fid, status, 'int16');      % status
        fwrite(fid, b,      'int16');      % index (1-based)
        fwrite(fid, 0,      'int16');      % mode
        fwrite(fid, 1,      'int32');      % ctcount
        fwrite(fid, 0,      'float32');    % lpval
        fwrite(fid, 0,      'float32');    % rpval
        fwrite(fid, 0,      'float32');    % lvl
        fwrite(fid, 0,      'float32');    % tlt
        % Data
        fwrite(fid, interleaved, writeType);
    end
end
