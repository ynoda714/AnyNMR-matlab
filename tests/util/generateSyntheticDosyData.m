function data = generateSyntheticDosyData(opts)
% generateSyntheticDosyData  Synthetic DOSY dataset with known diffusion coefficients
%
% Usage:
%   data = generateSyntheticDosyData();
%   data = generateSyntheticDosyData('nPts', 512, 'nGrad', 24)
%
% Generates a synthetic pseudo-2D DOSY spectrum matrix using the
% Stejskal-Tanner equation.  Peak intensities decay as:
%
%   I(b) = I0 * exp(-b * D),   b = (gamma * delta * g)^2 * (Delta - delta/3)
%
% Name-Value options:
%   'nPts'     int > 0  - number of spectral points (default: 256)
%   'nGrad'    int >= 4 - number of gradient steps  (default: 16)
%   'nucleus'  char     - nucleus string used for gamma lookup (default: '1H')
%   'delta'    double   - gradient pulse width (s)  (default: 0.002)
%   'Delta'    double   - diffusion delay (s)        (default: 0.1)
%   'gMin'     double   - minimum gradient strength (T/m) (default: 0.02)
%   'gMax'     double   - maximum gradient strength (T/m) (default: 0.60)
%   'seed'     int      - rng seed for noise (default: 42)
%   'noiseAmp' double   - Gaussian noise amplitude added to specMatrix (default: 0)
%                         Set to a fraction of peak I0 (e.g. 0.01 = 1%).
%   'species'  struct array with fields:
%                 .ppmIdx  (int)    spectral index for this species [1, nPts]
%                 .I0      (double) extrapolated intensity at b=0
%                 .D       (double) true diffusion coefficient (m^2/s)
%              Default: two species mimicking a small molecule (D=1e-9) and
%              a macromolecule (D=5e-10).
%
% Output data struct:
%   .bValues    [nGrad x 1] double - b-factors (s/m^2)
%   .specMatrix [nPts x nGrad] double - signal matrix (real, possibly + noise)
%   .gradients  [nGrad x 1] double - gradient strengths used (T/m)
%   .gamma      double - gyromagnetic ratio used (rad/s/T)
%   .delta      double - gradient pulse width (s)
%   .Delta      double - diffusion delay time (s)
%   .nucleus    char   - nucleus string
%   .nPts       int    - number of spectral points
%   .nGrad      int    - number of gradient steps
%   .species    struct array - per-species ground truth (.ppmIdx, .I0, .D)
%   .D_true     [nPts x 1] double - ground truth D at each point (NaN if no species)
%   .I0_true    [nPts x 1] double - ground truth I0 at each point (NaN if no species)

    arguments
        opts.nPts     (1,1) double {mustBePositive, mustBeInteger} = 256
        opts.nGrad    (1,1) double {mustBeGreaterThanOrEqual(opts.nGrad, 4)} = 16
        opts.nucleus  (1,1) string = "1H"
        opts.delta    (1,1) double {mustBePositive} = 0.002
        opts.Delta    (1,1) double {mustBePositive} = 0.1
        opts.gMin     (1,1) double {mustBePositive} = 0.02
        opts.gMax     (1,1) double {mustBePositive} = 0.60
        opts.seed     (1,1) double = 42
        opts.noiseAmp (1,1) double {mustBeNonnegative} = 0
        opts.species  = []      % struct array with .ppmIdx / .I0 / .D
    end

    nPts  = opts.nPts;
    nGrad = opts.nGrad;

    % --- Gyromagnetic ratio (rad/s/T) ---
    GAMMA_1H = 2.6752218744e8;
    nucleus  = char(opts.nucleus);
    if nmr.util.nucleusTable.isKnown(nucleus)
        tbl   = nmr.util.nucleusTable.get(nucleus);
        gamma = tbl.gamma_rel * GAMMA_1H;
    else
        gamma = GAMMA_1H;
        warning('generateSyntheticDosyData:unknownNucleus', ...
            'Nucleus ''%s'' not in table; using 1H gamma.', nucleus);
    end

    % --- Gradient steps & b-factors ---
    gradients = linspace(opts.gMin, opts.gMax, nGrad)';   % [nGrad x 1] T/m
    bValues   = (gamma .* opts.delta .* gradients).^2 .* (opts.Delta - opts.delta/3);

    % --- Default species (if not provided) ---
    if isempty(opts.species)
        sp(1).ppmIdx = round(nPts * 0.25);    % 1/4 into spectrum
        sp(1).I0     = 1.0;
        sp(1).D      = 1e-9;                   % fast-diffusing small molecule
        sp(2).ppmIdx = round(nPts * 0.75);    % 3/4 into spectrum
        sp(2).I0     = 0.8;
        sp(2).D      = 5e-10;                  % slower macromolecule-like
    else
        sp = opts.species;
        for k = 1:numel(sp)
            if sp(k).ppmIdx < 1 || sp(k).ppmIdx > nPts
                error('generateSyntheticDosyData:badPpmIdx', ...
                    'species(%d).ppmIdx=%d is out of range [1, %d].', k, sp(k).ppmIdx, nPts);
            end
        end
    end

    % --- Build spectrum matrix ---
    specMatrix = zeros(nPts, nGrad);
    D_true  = NaN(nPts, 1);
    I0_true = NaN(nPts, 1);
    for k = 1:numel(sp)
        row = sp(k).ppmIdx;
        specMatrix(row, :) = specMatrix(row, :) + sp(k).I0 * exp(-bValues' * sp(k).D);
        D_true(row)  = sp(k).D;
        I0_true(row) = sp(k).I0;
    end

    % --- Add Gaussian noise ---
    if opts.noiseAmp > 0
        rng(opts.seed);
        specMatrix = specMatrix + opts.noiseAmp * randn(nPts, nGrad);
    end

    % --- Assemble output ---
    data.bValues    = bValues;
    data.specMatrix = specMatrix;
    data.gradients  = gradients;
    data.gamma      = gamma;
    data.delta      = opts.delta;
    data.Delta      = opts.Delta;
    data.nucleus    = nucleus;
    data.nPts       = nPts;
    data.nGrad      = nGrad;
    data.species    = sp;
    data.D_true     = D_true;
    data.I0_true    = I0_true;
end
