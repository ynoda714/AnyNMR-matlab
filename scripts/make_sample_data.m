function make_sample_data(outDir)
%MAKE_SAMPLE_DATA Generate deterministic synthetic Bruker example data.
%   make_sample_data() writes to data/sample under the project root.
%   make_sample_data(outDir) writes the examples under outDir.

    root = fileparts(fileparts(mfilename('fullpath')));
    addpath(fullfile(root, 'src'));
    if nargin < 1 || isempty(outDir)
        outDir = fullfile(root, 'data', 'sample');
    end
    oneDir = fullfile(outDir, 'bruker_1h', '1');
    cosyDir = fullfile(outDir, 'bruker_cosy', '1');
    if ~isfolder(oneDir), mkdir(oneDir); end
    if ~isfolder(cosyDir), mkdir(cosyDir); end

    writeHeader(fullfile(oneDir, 'acqus'), 32768, 'zg30', false);
    writeHeader(fullfile(cosyDir, 'acqus'), 1024, 'cosygpqf', false);
    writeHeader(fullfile(cosyDir, 'acqu2s'), 128, 'cosygpqf', true);

    stream = RandStream('mt19937ar', 'Seed', 12345);
    t = (0:16383)' / 4000;
    ppm = [0, 1.2, 3.6, 7.3];
    offsets = {0, [-7 0 7], [-10.5 -3.5 3.5 10.5], 0};
    weights = {1, [1 2 1]*3/4, [1 3 3 1]*2/8, 1};
    signal = complex(zeros(size(t)));
    for k = 1:numel(ppm)
        for j = 1:numel(offsets{k})
            f = (ppm(k) - 4) * 400 + offsets{k}(j);
            signal = signal + weights{k}(j) * exp(1i * 2*pi*f*t);
        end
    end
    signal = signal .* exp(-pi*t);
    signal = signal + 0.001 * (randn(stream, size(t)) + 1i*randn(stream, size(t)));
    writeBinary(fullfile(oneDir, 'fid'), signal * 1e6);

    t2 = (0:511)' / 4000;
    t1 = (0:127) / 4000;
    pairs = [0 0; 1.2 1.2; 3.6 3.6; 7.3 7.3; 1.2 3.6; 3.6 1.2];
    signal = complex(zeros(numel(t2), numel(t1)));
    for k = 1:size(pairs, 1)
        f2 = (pairs(k,1) - 4) * 400;
        f1 = (pairs(k,2) - 4) * 400;
        signal = signal + exp(-((t2-0.064)/0.025).^2 + 1i*2*pi*f2*t2) * ...
            exp(-((t1-0.016)/0.007).^2 + 1i*2*pi*f1*t1);
    end
    signal = signal + 0.02 * (randn(stream, size(signal)) + 1i*randn(stream, size(signal)));
    writeBinary(fullfile(cosyDir, 'ser'), signal * 1e6);
    nmr.util.log.info('Synthetic sample data written to %s', char(outDir));
end

function writeHeader(path, td, pulse, isIndirect)
    fid = fopen(path, 'wb');
    if fid < 0
        error('nmr:sampleData:openFailed', 'Cannot open %s', path);
    end
    cleaner = onCleanup(@() fclose(fid));
    fprintf(fid, ['##TITLE= Synthetic NMR sample data\n' ...
        '##$TD= %d\n##$NUC1= <1H>\n##$BF1= 400\n' ...
        '##$SW_h= 4000\n##$O1= 1600\n##$DTYPA= 0\n' ...
        '##$BYTORDA= 0\n##$GRPDLY= 0\n##$SOLVENT= <CDCl3>\n' ...
        '##$PULPROG= <%s>\n##$TE= 298\n'], td, pulse);
    if isIndirect
        fprintf(fid, '##$FnMODE= 1\n');
    end
    fprintf(fid, '##END=\n');
end

function writeBinary(path, signal)
    fid = fopen(path, 'wb', 'ieee-le');
    if fid < 0
        error('nmr:sampleData:openFailed', 'Cannot open %s', path);
    end
    cleaner = onCleanup(@() fclose(fid));
    samples = zeros(2*size(signal,1), size(signal,2));
    samples(1:2:end,:) = real(signal);
    samples(2:2:end,:) = imag(signal);
    count = fwrite(fid, int32(round(samples)), 'int32');
    if count ~= numel(samples)
        error('nmr:sampleData:writeFailed', 'Cannot write all samples to %s', path);
    end
end
