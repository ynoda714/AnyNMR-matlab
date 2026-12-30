function result = fitDOSY(bValues, specMatrix, varargin)
% nmr.relax.fitDOSY  Diffusion coefficient fitting via Stejskal-Tanner equation (ADR-030)
%
%   result = nmr.relax.fitDOSY(bValues, specMatrix)
%   result = nmr.relax.fitDOSY(bValues, specMatrix, Name, Value)
%
% Fits I(b) = I0 * exp(-b * D) independently at each spectral point using
% Curve Fitting Toolbox (Phase 1: mono-exponential).
%
% Arguments:
%   bValues    : [nGrad x 1] double - b-factor vector (s/m^2), non-negative, ascending.
%                The order is not checked; the first and last columns are
%                used as the low-b and high-b spectra.
%                Compute with nmr.relax.computeDosyB(nmrData).
%   specMatrix : [nPts x nGrad] double - real spectrum matrix (FFT done, real part only).
%                Each column is the spectrum at the corresponding gradient step.
%
% Name-Value options:
%   'MinSNR'  double >= 0 - minimum peak SNR to attempt fitting (default: 3.0).
%                          Points below this threshold are skipped; D set to NaN.
%   'MaxIter' integer >= 1 - maximum iterations for fit() (default: 1000)
%   'TolFun'  double > 0   - function tolerance (default: 1e-9)
%   'TolX'    double > 0   - parameter tolerance (default: 1e-9)
%
% Output result : struct (ADR-030)
%   .bValues     : [nGrad x 1] double - input b-factors (s/m^2)
%   .D           : [nPts x 1] double  - diffusion coefficients (m^2/s); NaN where not fitted
%   .D_ci        : [nPts x 2] double  - 95% CI [lower upper]; NaN where not fitted
%   .I0          : [nPts x 1] double  - extrapolated intensity at b=0
%   .r_squared   : [nPts x 1] double  - coefficient of determination R^2
%   .converged   : [nPts x 1] logical - convergence flag
%   .signalMask  : [nPts x 1] logical - true where SNR >= MinSNR (fitting was attempted)
%   .method      : char               - 'mono_exp'
%   .fitOptions  : struct             - options used
%   .timestamp   : char               - execution datetime
%
% Example:
%   % Synthetic DOSY data (two species with D = 1e-9 and 5e-10 m^2/s)
%   gamma = 2.6752e8;  delta = 0.002;  Delta = 0.1;
%   g = linspace(0.02, 0.6, 16)';        % T/m
%   b = (gamma * delta * g).^2 .* (Delta - delta/3);
%   ppm = linspace(10, 0, 256)';
%   spec = zeros(256, 16);
%   spec(64, :)  = 1.0 * exp(-b' * 1e-9);   % peak at 8.5 ppm, D=1e-9
%   spec(192, :) = 0.8 * exp(-b' * 5e-10);  % peak at 2.5 ppm, D=5e-10
%   spec = spec + 0.005 * randn(size(spec));
%   result = nmr.relax.fitDOSY(b, spec, 'MinSNR', 3);
%   fprintf('D(peak1) = %.2e m^2/s\n', result.D(64));
%
% See also: nmr.relax.computeDosyB, nmr.relax.attachDosy,
%           nmr.visualization.plotDOSY, nmr.relax.fitRelaxation

% --- Input validation ---
p = inputParser;
addRequired(p, 'bValues',    @(x) isnumeric(x) && isvector(x) && all(x >= 0));
addRequired(p, 'specMatrix', @(x) isnumeric(x) && ismatrix(x) && isreal(x));
addParameter(p, 'MinSNR',  3.0,  @(x) isnumeric(x) && isscalar(x) && x >= 0);
addParameter(p, 'MaxIter', 1000, @(x) isnumeric(x) && isscalar(x) && x >= 1);
addParameter(p, 'TolFun',  1e-9, @(x) isnumeric(x) && isscalar(x) && x > 0);
addParameter(p, 'TolX',    1e-9, @(x) isnumeric(x) && isscalar(x) && x > 0);
parse(p, bValues, specMatrix, varargin{:});
opts = p.Results;

bValues = bValues(:);   % ensure column vector
nGrad = numel(bValues);
[nPts, nCols] = size(specMatrix);

if nCols ~= nGrad
    error('nmr:relax:fitDOSY:sizeMismatch', ...
        'specMatrix has %d columns but bValues has %d elements.', nCols, nGrad);
end

% --- Toolbox check ---
if ~license('test', 'curve_fitting_toolbox')
    error('nmr:relax:fitDOSY:noToolbox', ...
        'Curve Fitting Toolbox is required for fitDOSY.');
end

% --- Pre-allocate outputs ---
D          = NaN(nPts, 1);
D_ci       = NaN(nPts, 2);
I0         = NaN(nPts, 1);
r_squared  = NaN(nPts, 1);
converged  = false(nPts, 1);
signalMask = false(nPts, 1);

% --- Noise floor estimate (median-based) ---
noiseLevel = median(abs(specMatrix(:, end)));   % last gradient has strongest attenuation

% --- b-value scaling (improves convergence and CI computation) ---
% Scale b so that D_scaled = D / bScale is O(1), i.e., Ds ~ 0.1-100
% bs = b * bScale (b * 1e-10 → bs range ~0 to ~100 for typical DOSY)
% Ds = D / bScale  e.g., D=1e-9 → Ds=10
% bs * Ds = b * bScale * (D / bScale) = b * D  ✓
bScale  = 1e-10;
bScaled = bValues * bScale;    % [nGrad x 1], dimensionless order

% --- Fit model: I = I0 * exp(-bs * Ds), Ds = D / bScale ---
ft = fittype('I0 * exp(-bs * Ds)', ...
    'independent', 'bs', ...
    'coefficients', {'I0', 'Ds'});
fitOpts = fitoptions('Method', 'NonlinearLeastSquares', ...
    'MaxIter', opts.MaxIter, ...
    'TolFun',  opts.TolFun, ...
    'TolX',    opts.TolX,   ...
    'Lower',   [0, 0], ...
    'Upper',   [Inf, 1e3]);    % Ds upper: 1e3 → D < 1e-7 m^2/s

% --- Point-by-point fitting ---
for k = 1:nPts
    intens = specMatrix(k, :)';   % [nGrad x 1]

    % SNR check: use peak intensity at b=0 (first gradient)
    peakAmp = abs(intens(1));
    if peakAmp == 0
        continue  % Truly empty point — skip
    end
    if noiseLevel > 0 && peakAmp / noiseLevel < opts.MinSNR
        continue  % SNR below threshold
    end
    signalMask(k) = true;

    % Initial estimate via log-linear regression
    posIdx = intens > 0;
    if sum(posIdx) >= 2
        p_log  = polyfit(bValues(posIdx), log(intens(posIdx)), 1);
        D_init = max(-p_log(1), 1e-12);   % slope should be negative
        I0_init = exp(p_log(2));
    else
        D_init  = 1e-10;
        I0_init = peakAmp;
    end
    % StartPoint in scaled space (Ds = D / bScale)
    fitOpts.StartPoint = [I0_init, D_init / bScale];

    try
        [fo, gof] = fit(bScaled, intens, ft, fitOpts);
        ci = confint(fo, 0.95);
        D(k)          = fo.Ds * bScale;          % unscale: D = Ds * bScale
        D_ci(k, :)    = ci(:, 2)' * bScale;      % unscale CI
        I0(k)         = fo.I0;
        r_squared(k)  = gof.rsquare;
        converged(k)  = true;
    catch ME
        nmr.util.log.warn('fitDOSY: point %d failed — %s', k, ME.message);
        converged(k) = false;
    end
end

nFitted = sum(signalMask);
nConv   = sum(converged);
nmr.util.log.info('fitDOSY: fitted %d/%d points (%d converged).', nFitted, nPts, nConv);

% --- Assemble result ---
result.bValues    = bValues;
result.D          = D;
result.D_ci       = D_ci;
result.I0         = I0;
result.r_squared  = r_squared;
result.converged  = converged;
result.signalMask = signalMask;
result.method     = 'mono_exp';
result.fitOptions = struct('MinSNR',  opts.MinSNR,  ...
                           'MaxIter', opts.MaxIter, ...
                           'TolFun',  opts.TolFun,  ...
                           'TolX',    opts.TolX);
result.timestamp  = datestr(now, 'yyyy-mm-dd HH:MM:SS'); %#ok<DATST,TNOW1>
end
