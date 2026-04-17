function synthPath = generateSyntheticBruker(baseDir, varargin)
% generateSyntheticBruker - Create a minimal synthetic Bruker experiment folder
%
% Usage:
%   synthPath = generateSyntheticBruker(baseDir, 'BF1', 400, 'SW_h', 4000, ...)
%
% Options (name-value):
%   BF1         - Observation frequency MHz  (default: 400.0)
%   SW_h        - Sweep width Hz             (default: 4000.0)
%   npComplex   - Complex points             (default: 1024)
%   GRPDLY      - Digital filter delay       (default: 0, no correction)
%   frequencies - Signal frequencies Hz      (default: [100])
%   amplitudes  - Signal amplitudes          (default: [1.0])
%   T2          - T2 relaxation times s      (default: [0.5])
%   nucleus     - Nucleus string             (default: '1H')
%   DTYPA       - Data type: 0=int32, 2=float64 (default: 0)
%
% Output:
%   synthPath - Path to created experiment folder (contains fid + acqus)

    p = inputParser;
    addParameter(p, 'BF1',        400.0);
    addParameter(p, 'SW_h',       4000.0);
    addParameter(p, 'npComplex',  1024);
    addParameter(p, 'GRPDLY',     0);
    addParameter(p, 'frequencies', [100]);
    addParameter(p, 'amplitudes',  [1.0]);
    addParameter(p, 'T2',          [0.5]);
    addParameter(p, 'nucleus',    '1H');
    addParameter(p, 'DTYPA',       0);
    addParameter(p, 'omitDTYPA',   false);   % P10: if true, skip DTYPA line in acqus
    addParameter(p, 'O1',          NaN);     % CAL-02: carrier offset Hz (NaN = omit field)
    addParameter(p, 'D1',          NaN);     % ADR-014: D[1] repetition delay (s), NaN = omit D array
    addParameter(p, 'P1',          NaN);     % ADR-014: P[1] excitation pulse width (us), NaN = omit P array
    parse(p, varargin{:});
    opt = p.Results;

    synthPath = fullfile(baseDir, 'synthetic_bruker');
    if ~isfolder(synthPath); mkdir(synthPath); end

    npts   = opt.npComplex;
    sw     = opt.SW_h;
    bf     = opt.BF1;
    TD     = npts * 2;
    at     = npts / sw;
    t      = linspace(0, at, npts)';

    % --- Generate synthetic FID ---
    fid = zeros(npts, 1);
    for k = 1:numel(opt.frequencies)
        fid = fid + opt.amplitudes(k) * ...
              exp(1i * 2 * pi * opt.frequencies(k) * t) .* ...
              exp(-t / opt.T2(k));
    end

    % --- Prepend GRPDLY artefact if needed ---
    grpdly = opt.GRPDLY;
    if grpdly > 0
        shift = round(grpdly);
        % Insert zeros at beginning to simulate the digital filter delay
        fid = [zeros(shift, 1); fid(1:end-shift)];
    end

    % --- Write acqus ---
    acqusPath = fullfile(synthPath, 'acqus');
    fout = fopen(acqusPath, 'w');
    fprintf(fout, '##TITLE= Synthetic Bruker acqus\n');
    fprintf(fout, '##JCAMP-DX= 5.00 Bruker JCAMP library\n');
    fprintf(fout, '##$BF1= %.6f\n', bf);
    fprintf(fout, '##$SW_h= %.6f\n', sw);
    fprintf(fout, '##$TD= %d\n', TD);
    fprintf(fout, '##$GRPDLY= %.4f\n', grpdly);
    if ~isnan(opt.O1)
        fprintf(fout, '##$O1= %.6f\n', opt.O1);
    end
    if ~opt.omitDTYPA
        fprintf(fout, '##$DTYPA= %d\n', opt.DTYPA);
    end
    fprintf(fout, '##$BYTORDA= 0\n');   % little-endian
    fprintf(fout, '##$NUC1= <%s>\n', opt.nucleus);
    fprintf(fout, '##$PULPROG= <zg>\n');
    fprintf(fout, '##$TE= 298.0\n');
    fprintf(fout, '##$SOLVENT= <CDCl3>\n');
    if ~isnan(opt.D1)
        % Write minimal D array (0..1): D[0]=0, D[1]=d1
        fprintf(fout, '##$D= (0..1)\n');
        fprintf(fout, '0 %.10g\n', opt.D1);
    end
    if ~isnan(opt.P1)
        % Write minimal P array (0..1): P[0]=0, P[1]=pw
        fprintf(fout, '##$P= (0..1)\n');
        fprintf(fout, '0 %.10g\n', opt.P1);
    end
    fprintf(fout, '##END=\n');
    fclose(fout);

    % --- Write fid (Little-endian int32 or float64) ---
    fidPath = fullfile(synthPath, 'fid');
    if opt.DTYPA == 2
        precision = 'float64';
        rawData   = zeros(TD, 1);
        rawData(1:2:end) = real(fid);
        rawData(2:2:end) = imag(fid);
    else
        precision = 'int32';
        % Scale to int32 range (~50% saturation)
        scale   = 0.5 * double(intmax('int32')) / max(abs(fid(:)));
        fidScaled = fid * scale;
        rawData   = zeros(TD, 1);
        rawData(1:2:end) = real(fidScaled);
        rawData(2:2:end) = imag(fidScaled);
        rawData = int32(round(rawData));
    end

    fout = fopen(fidPath, 'wb', 'ieee-le');
    fwrite(fout, rawData, precision);
    fclose(fout);
end
