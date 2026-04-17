function synthPath = generateSyntheticBrukerDOSY(baseDir, varargin)
% generateSyntheticBrukerDOSY - Create a minimal synthetic Bruker DOSY folder
%
% Usage:
%   synthPath = generateSyntheticBrukerDOSY(baseDir)
%   synthPath = generateSyntheticBrukerDOSY(baseDir, 'npF2', 64, 'nGrad', 8)
%
% Options (name-value):
%   BF1         - F2 observer frequency MHz            (default: 500.0)
%   SW_h        - F2 sweep width Hz                    (default: 5000.0)
%   npF2        - F2 complex points                    (default: 64)
%   nGrad       - Number of gradient steps             (default: 8)
%   GRPDLY      - Digital filter delay                 (default: 0)
%   nucleus     - Nucleus string                       (default: '1H')
%   PULPROG     - Pulse program name                   (default: 'ledbpgp2s')
%   p30_us      - P[30] gradient pulse duration (us)   (default: 2000)
%   D20_s       - D[20] diffusion delay (s)            (default: 0.1)
%   gradMin_gcm - Min gradient (G/cm)                  (default: 2.0)
%   gradMax_gcm - Max gradient (G/cm)                  (default: 28.0)
%   D_coeff     - True diffusion coefficient (m^2/s)   (default: 1e-9)
%   T2          - T2 decay time (s)                    (default: 0.1)
%
% Output:
%   synthPath   - Path to created experiment folder (ser+acqus+acqu2s+difflist)

    p = inputParser;
    addParameter(p, 'BF1',         500.0);
    addParameter(p, 'SW_h',        5000.0);
    addParameter(p, 'npF2',        64);
    addParameter(p, 'nGrad',       8);
    addParameter(p, 'GRPDLY',      0);
    addParameter(p, 'nucleus',     '1H');
    addParameter(p, 'PULPROG',     'ledbpgp2s');
    addParameter(p, 'p30_us',      2000);     % P[30] in microseconds
    addParameter(p, 'D20_s',       0.1);      % D[20] in seconds
    addParameter(p, 'gradMin_gcm', 2.0);      % G/cm
    addParameter(p, 'gradMax_gcm', 28.0);     % G/cm
    addParameter(p, 'D_coeff',     1e-9);     % true D (m^2/s)
    addParameter(p, 'T2',          0.1);      % T2 (s)
    parse(p, varargin{:});
    opt = p.Results;

    synthPath = fullfile(baseDir, 'dosy_synth');
    mkdir(synthPath);

    bf     = opt.BF1;
    sw     = opt.SW_h;
    nF2    = opt.npF2;
    nGrad  = opt.nGrad;
    at     = nF2 / (2 * sw);

    % --- Gradient ramp (linear, G/cm) ---
    gradGcm = linspace(opt.gradMin_gcm, opt.gradMax_gcm, nGrad)';

    % --- Compute DOSY b-factors (Stejskal-Tanner) ---
    % b = (gamma * delta * g)^2 * (Delta - delta/3)
    % gamma_H = 2.6752e8 rad/s/T
    % delta = 2 * p30 / 1e6   (OneShot convention: p30 = delta/2)
    % For generic ledbpgp2s convention: delta = p30 / 1e6
    gamma_H = 2.6752e8;
    delta   = opt.p30_us / 1e6;   % s
    Delta   = opt.D20_s;           % s
    g_Tm    = gradGcm * 0.01;      % G/cm -> T/m
    b = (gamma_H * delta .* g_Tm).^2 .* (Delta - delta/3);

    % --- Generate FID matrix: (nF2 x nGrad) ---
    % I(t, g_k) = exp(-t/T2) * exp(-b_k * D_coeff) (single peak at center)
    t  = linspace(0, at, nF2)';
    peakFreq = sw * 0.1;   % 10% of sweep width from carrier
    fid0 = exp(1i * 2*pi * peakFreq * t) .* exp(-t / opt.T2);

    dosyDecay = exp(-b * opt.D_coeff);   % [nGrad x 1]
    fidMatrix = fid0 * dosyDecay';       % [nF2 x nGrad]

    % --- Write difflist (G/cm, one value per line) ---
    difflistPath = fullfile(synthPath, 'difflist');
    fout = fopen(difflistPath, 'w');
    for k = 1:nGrad
        fprintf(fout, '%.6f\n', gradGcm(k));
    end
    fclose(fout);

    % --- Write acqus (F2 + DOSY P/D arrays) ---
    tdF2 = nF2 * 2;

    % Build P array (0..63): P[30] = p30_us, others = 0
    pArr = zeros(1, 64);
    pArr(31) = opt.p30_us;   % P[30] (0-indexed) -> index 31 in MATLAB

    % Build D array (0..63): D[20] = D20_s, others = 0
    dArr = zeros(1, 64);
    dArr(21) = opt.D20_s;    % D[20] (0-indexed) -> index 21 in MATLAB

    pStr = sprintf('%.3g ', pArr);
    dStr = sprintf('%.6g ', dArr);

    acqusContent = sprintf([...
        '##TITLE= Synthetic Bruker DOSY acqus\n' ...
        '##JCAMP-DX= 5.00 Bruker JCAMP library\n' ...
        '##$BF1= %.6f\n' ...
        '##$SW_h= %.6f\n' ...
        '##$SW= %.10f\n' ...
        '##$TD= %d\n' ...
        '##$GRPDLY= %.4f\n' ...
        '##$DTYPA= 0\n' ...
        '##$XDIM= 0\n' ...
        '##$BYTORDA= 0\n' ...
        '##$NUC1= <%s>\n' ...
        '##$PULPROG= <%s>\n' ...
        '##$FnMODE= 0\n' ...
        '##$TE= 298.0\n' ...
        '##$SOLVENT= <D2O>\n' ...
        '##$P= (0..63)\n%s\n' ...
        '##$D= (0..63)\n%s\n' ...
        '##END=\n'], ...
        bf, sw, sw/bf, tdF2, opt.GRPDLY, opt.nucleus, opt.PULPROG, pStr, dStr);

    fout = fopen(fullfile(synthPath, 'acqus'), 'w');
    fprintf(fout, '%s', acqusContent);
    fclose(fout);

    % --- Write acqu2s (F1 = gradient dimension) ---
    acqu2sContent = sprintf([...
        '##TITLE= Synthetic Bruker DOSY acqu2s\n' ...
        '##JCAMP-DX= 5.00 Bruker JCAMP library\n' ...
        '##$BF1= %.6f\n' ...
        '##$SW_h= 1.0\n' ...
        '##$TD= %d\n' ...
        '##$GRPDLY= 0\n' ...
        '##$DTYPA= 0\n' ...
        '##$BYTORDA= 0\n' ...
        '##$NUC1= <%s>\n' ...
        '##$FnMODE= 1\n' ...
        '##END=\n'], ...
        bf, nGrad, opt.nucleus);

    fout = fopen(fullfile(synthPath, 'acqu2s'), 'w');
    fprintf(fout, '%s', acqu2sContent);
    fclose(fout);

    % --- Write ser binary (little-endian int32, interleaved real/imag) ---
    serPath = fullfile(synthPath, 'ser');
    maxVal = max(abs(fidMatrix(:)));
    if maxVal > 0
        scale = 0.45 * double(intmax('int32')) / maxVal;
    else
        scale = 1;
    end
    fidScaled  = fidMatrix * scale;
    rawMatrix  = zeros(tdF2, nGrad, 'int32');
    rawMatrix(1:2:end, :) = int32(round(real(fidScaled)));
    rawMatrix(2:2:end, :) = int32(round(imag(fidScaled)));

    fout = fopen(serPath, 'wb', 'ieee-le');
    fwrite(fout, rawMatrix, 'int32');
    fclose(fout);
end
