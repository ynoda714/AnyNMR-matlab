function synthPath = generateSyntheticBruker2D(baseDir, varargin)
% generateSyntheticBruker2D - Create a minimal synthetic Bruker 2D experiment folder
%
% Usage:
%   synthPath = generateSyntheticBruker2D(baseDir, 'BF1', 600, 'npF2', 256, 'npF1', 32)
%
% Options (name-value):
%   BF1       - F2 observer frequency MHz           (default: 600.0)
%   SW_h      - F2 sweep width Hz                   (default: 6000.0)
%   npF2      - F2 complex points                   (default: 256)
%   SW_h2     - F1 sweep width Hz                   (default: 6000.0)
%   npF1      - F1 increments (t1 count)            (default: 32)
%   GRPDLY    - Digital filter delay                (default: 0)
%   nucleus1  - F2 nucleus                          (default: '1H')
%   nucleus2  - F1 nucleus                          (default: '1H')
%   FnMODE    - F1 mode: 0=UND,1=QF,3=TPPI,4=States (default: 4)
%   frequencies - [nPeaks x 2] matrix [f2_Hz, f1_Hz] (default: [100, 80])
%   amplitudes  - peak amplitudes (default: [1.0])
%   T2          - F2 T2 relaxation times s (default: [0.1])
%   T1          - F1 T1 relaxation times s (default: [0.05])
%   DTYPA     - Data type: 0=int32, 2=float64 (default: 0)
%   XDIM      - Sub-matrix tile size (0 = no tiling)  (default: 0)
%   O1_f1     - acqu2s O1 carrier offset Hz (NaN = omit field)  (default: NaN)
%   BF1_f1    - F1 observer frequency MHz  (default: same as BF1)
%
% Output:
%   synthPath - Path to created experiment folder (contains ser+acqus+acqu2s)

    p = inputParser;
    addParameter(p, 'BF1',        600.0);
    addParameter(p, 'SW_h',       6000.0);
    addParameter(p, 'npF2',       256);
    addParameter(p, 'SW_h2',      6000.0);
    addParameter(p, 'npF1',       32);
    addParameter(p, 'GRPDLY',     0);
    addParameter(p, 'nucleus1',   '1H');
    addParameter(p, 'nucleus2',   '1H');
    addParameter(p, 'FnMODE',     4);    % States
    addParameter(p, 'frequencies', [100, 80]);
    addParameter(p, 'amplitudes',  [1.0]);
    addParameter(p, 'T2',          [0.1]);
    addParameter(p, 'T1',          [0.05]);
    addParameter(p, 'DTYPA',       0);
    addParameter(p, 'XDIM',        0);   % 0 = standard sequential storage
    addParameter(p, 'O1_f1',       NaN); % acqu2s O1 carrier offset Hz; NaN = omit
    addParameter(p, 'BF1_f1',      NaN); % F1 observer freq MHz; NaN = same as BF1
    parse(p, varargin{:});
    opt = p.Results;

    synthPath = fullfile(baseDir, 'synthetic_bruker2d');
    if ~isfolder(synthPath); mkdir(synthPath); end

    nF2  = opt.npF2;
    nF1  = opt.npF1;
    swF2 = opt.SW_h;
    swF1 = opt.SW_h2;
    bf   = opt.BF1;

    % Time axes
    t2 = (0:nF2-1)' / swF2;    % F2 (direct) time axis
    t1 = (0:nF1-1)' / swF1;    % F1 (indirect) time axis

    % Frequencies: ensure matrix is [nPeaks x 2]
    freqs = opt.frequencies;
    if isvector(freqs)
        freqs = freqs(:)';           % (1 x 2) if two values given
        if numel(freqs) == 2
            freqs = [freqs(1), freqs(2)];
        else
            freqs = [freqs(1), freqs(1)];
        end
    end
    if size(freqs, 2) ~= 2
        error('frequencies must be [nPeaks x 2] with [f2_Hz, f1_Hz] columns');
    end
    nPeaks = size(freqs, 1);

    amps = opt.amplitudes;
    if numel(amps) < nPeaks; amps(end+1:nPeaks) = amps(end); end

    T2 = opt.T2;
    if numel(T2) < nPeaks; T2(end+1:nPeaks) = T2(end); end

    T1 = opt.T1;
    if numel(T1) < nPeaks; T1(end+1:nPeaks) = T1(end); end

    % --- Generate 2D FID matrix (nF2 x nF1 complex) ---
    % For States mode (FnMODE=4): nF1 rows, alternating cos/sin encoding
    % For QF mode:                nF1 rows, real-only encoding
    fnMode = opt.FnMODE;

    fidMatrix = zeros(nF2, nF1);
    for k = 1:nPeaks
        f2k = freqs(k, 1);
        f1k = freqs(k, 2);
        % F2 FID template for this peak
        fid_f2 = amps(k) * exp(1i * 2*pi * f2k .* t2) .* exp(-t2 / T2(k));

        for m = 1:nF1
            t1_m = t1(m);
            if fnMode == 4   % States: cos / sin pairs that share one t1
                t1_p = t1(floor((m-1)/2) + 1);   % t1 advances once per pair
                if mod(m, 2) == 1   % odd row → cosine encoding
                    phase_f1 = cos(2*pi * f1k * t1_p) * exp(-t1_p / T1(k));
                else                % even row → sine encoding
                    phase_f1 = sin(2*pi * f1k * t1_p) * exp(-t1_p / T1(k));
                end
            elseif fnMode == 5  % States-TPPI: States with 90° step per increment
                baseT1 = floor((m-1)/2);
                phaseStep = pi/2 * (m-1);
                t1_b = t1(baseT1+1);
                if mod(m, 2) == 1
                    phase_f1 = cos(2*pi * f1k * t1_b + phaseStep) * exp(-t1_b / T1(k));
                else
                    phase_f1 = sin(2*pi * f1k * t1_b + phaseStep) * exp(-t1_b / T1(k));
                end
            elseif fnMode == 3  % TPPI
                phaseStep = pi/2 * (m-1);
                phase_f1 = cos(2*pi * f1k * t1_m + phaseStep) * exp(-t1_m / T1(k));
            else              % QF (fnMode==1 or 0)
                phase_f1 = cos(2*pi * f1k * t1_m) * exp(-t1_m / T1(k));
            end
            fidMatrix(:, m) = fidMatrix(:, m) + fid_f2 * phase_f1;
        end
    end

    % --- Write acqus (F2 parameters) ---
    tdF2 = nF2 * 2;   % Bruker TD = real+imag count
    acqusContent = sprintf(['##TITLE= Synthetic Bruker 2D acqus\n' ...
        '##JCAMP-DX= 5.00 Bruker JCAMP library\n' ...
        '##$BF1= %.6f\n' ...
        '##$SW_h= %.6f\n' ...
        '##$TD= %d\n' ...
        '##$GRPDLY= %.4f\n' ...
        '##$DTYPA= %d\n' ...
        '##$XDIM= %d\n' ...
        '##$BYTORDA= 0\n' ...
        '##$NUC1= <%s>\n' ...
        '##$PULPROG= <cosygpprqf>\n' ...
        '##$FnMODE= 0\n' ...
        '##$TE= 298.0\n' ...
        '##$SOLVENT= <CDCl3>\n' ...
        '##END=\n'], ...
        bf, swF2, tdF2, opt.GRPDLY, opt.DTYPA, opt.XDIM, opt.nucleus1);

    fout = fopen(fullfile(synthPath, 'acqus'), 'w');
    fprintf(fout, '%s', acqusContent);
    fclose(fout);

    % --- Write acqu2s (F1 parameters) ---
    bf_f1_val = bf;
    if ~isnan(opt.BF1_f1)
        bf_f1_val = opt.BF1_f1;
    end
    acqu2sBase = sprintf(['##TITLE= Synthetic Bruker 2D acqu2s\n' ...
        '##JCAMP-DX= 5.00 Bruker JCAMP library\n' ...
        '##$BF1= %.6f\n' ...
        '##$SW_h= %.6f\n' ...
        '##$TD= %d\n' ...
        '##$GRPDLY= 0\n' ...
        '##$DTYPA= %d\n' ...
        '##$BYTORDA= 0\n' ...
        '##$NUC1= <%s>\n' ...
        '##$FnMODE= %d\n'], ...
        bf_f1_val, swF1, nF1, opt.DTYPA, opt.nucleus2, fnMode);
    if ~isnan(opt.O1_f1)
        acqu2sBase = [acqu2sBase, sprintf('##$O1= %.6f\n', opt.O1_f1)];
    end
    acqu2sContent = [acqu2sBase, '##END=\n'];

    fout = fopen(fullfile(synthPath, 'acqu2s'), 'w');
    fprintf(fout, '%s', acqu2sContent);
    fclose(fout);

    % --- Write ser binary file ---
    serPath = fullfile(synthPath, 'ser');
    tdF1 = nF1;       % number of t1 increments

    if opt.DTYPA == 2
        precision = 'float64';
        rawMatrix = zeros(tdF2, tdF1);
        rawMatrix(1:2:end, :) = real(fidMatrix);
        rawMatrix(2:2:end, :) = imag(fidMatrix);
    else
        precision = 'int32';
        maxVal = max(abs(fidMatrix(:)));
        if maxVal > 0
            scale = 0.5 * double(intmax('int32')) / maxVal;
        else
            scale = 1;
        end
        fidScaled = fidMatrix * scale;
        rawMatrix = zeros(tdF2, tdF1, 'int32');
        rawMatrix(1:2:end, :) = int32(round(real(fidScaled)));
        rawMatrix(2:2:end, :) = int32(round(imag(fidScaled)));
    end

    fout = fopen(serPath, 'wb', 'ieee-le');
    fwrite(fout, rawMatrix, precision);
    fclose(fout);
end
