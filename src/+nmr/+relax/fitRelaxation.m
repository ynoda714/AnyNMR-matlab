function result = fitRelaxation(delays, intensities, experiment, varargin)
% nmr.relax.fitRelaxation  T1/T2 relaxation fitting (Curve Fitting Toolbox)
%
%   result = nmr.relax.fitRelaxation(delays, intensities, experiment)
%   result = nmr.relax.fitRelaxation(delays, intensities, experiment, Name, Value)
%
% Arguments:
%   delays      : double vector (Nx1) - delay times or echo times (s). Non-negative.
%   intensities : double matrix (MxN) - integral intensities for M regions x N delays.
%                 If M=1, a vector (Nx1 or 1xN) is also accepted; orientation auto-detected.
%   experiment  : char - experiment type (ADR-019, ADR-028)
%                 'T1_IR'    : Inversion Recovery   M(tau) = M0*(1 - c*exp(-tau/T1))
%                 'T1_SR'    : Saturation Recovery  M(tau) = M0*(1 - exp(-tau/T1))
%                 'T2_CPMG'  : CPMG T2 decay        M(t) = M0*exp(-t/T2)
%                 'T2_biexp' : Bi-exponential T2    M(t) = A1*exp(-t/T2a) + A2*exp(-t/T2b)
%
% Name-Value options (ADR-019):
%   'MaxIter'  integer >= 1  - maximum iterations (default: 1000)
%   'TolFun'   double > 0    - function tolerance (default: 1e-9)
%   'TolX'     double > 0    - parameter tolerance (default: 1e-9)
%   'Robust'   char          - robust weighting: 'off' (default) | 'LAR' | 'Bisquare'
%
% Output result : struct (ADR-019)
%   .experiment      : char          - experiment type
%   .delays          : Nx1 double   - delay times (s)
%   .nRegions        : int           - number of fitted regions M
%   .nPoints         : int           - number of data points N
%   .model           : char          - model equation string
%   .fitOptions      : struct        - options used
%   .timestamp       : char          - execution datetime
%   .fits(k)         : struct array  - fit result for each region
%     .T_value       : double        - fitted T1 or T2 (s)
%     .T_ci          : 1x2 double   - 95% CI [lower upper]
%     .M0            : double        - asymptotic value
%     .M0_ci         : 1x2 double   - 95% CI
%     .c             : double        - coefficient (T1_IR only; NaN otherwise)
%     .c_ci          : 1x2 double   - 95% CI (T1_IR only; [NaN NaN] otherwise)
%     .T2b           : double        - long T2 component (T2_biexp only; NaN otherwise) (ADR-028)
%     .T2b_ci        : 1x2 double   - 95% CI (T2_biexp only; [NaN NaN] otherwise)
%     .A2            : double        - amplitude for T2b (T2_biexp only; NaN otherwise)
%     .A2_ci         : 1x2 double   - 95% CI (T2_biexp only; [NaN NaN] otherwise)
%     .fractions     : 1x2 double   - component fractions [f1 f2] (T2_biexp only; [NaN NaN] otherwise)
%     .aic           : double        - Akaike Information Criterion (ADR-028)
%     .bic           : double        - Bayesian Information Criterion
%     .nParams       : int           - number of model parameters
%     .intensities_obs : 1xN double - observed intensities
%     .intensities_fit : 1xN double - fitted values
%     .residuals       : 1xN double - residuals (obs - fit)
%     .r_squared       : double      - coefficient of determination R^2
%     .rmse            : double      - RMSE
%     .converged       : logical     - convergence flag
%
% Examples:
%   % Inversion Recovery T1 measurement
%   delays = [0.01; 0.05; 0.1; 0.2; 0.5; 1.0; 2.0; 5.0];
%   intensities = 100 * (1 - 2*exp(-delays/1.2));   % true T1=1.2 s
%   result = nmr.relax.fitRelaxation(delays, intensities, 'T1_IR');
%   fprintf('T1 = %.3f s (95%% CI: %.3f-%.3f)\n', ...
%           result.fits(1).T_value, result.fits(1).T_ci(1), result.fits(1).T_ci(2));
%
%   % CPMG T2 measurement (multiple regions: MxN matrix)
%   te = [0.05; 0.1; 0.2; 0.4; 0.8; 1.6];
%   ints = [200*exp(-te/0.3), 150*exp(-te/0.6)]';   % 2x6 matrix
%   result = nmr.relax.fitRelaxation(te, ints, 'T2_CPMG');
%   for k = 1:result.nRegions
%       fprintf('Region %d: T2 = %.3f s\n', k, result.fits(k).T_value);
%   end
%
%   % Bi-exponential T2 decay (ADR-028)
%   te = [0.01; 0.02; 0.05; 0.1; 0.2; 0.5; 1.0; 2.0; 5.0; 10.0];
%   y = 60*exp(-te/0.1) + 40*exp(-te/1.5);  % two T2 components
%   result = nmr.relax.fitRelaxation(te, y, 'T2_biexp');
%   fprintf('T2a=%.3f s (%.0f%%), T2b=%.3f s (%.0f%%)\n', ...
%           result.fits(1).T_value, result.fits(1).fractions(1)*100, ...
%           result.fits(1).T2b, result.fits(1).fractions(2)*100);
%
% Toolbox dependency: Curve Fitting Toolbox (fit, fittype, fitoptions, confint)
%
% See also: nmr.relax.plotRelaxation, nmr.relax.attachRelax

    % --- Argument parser ---
    p = inputParser;
    p.FunctionName = 'nmr.relax.fitRelaxation';
    p.addRequired('delays',      @(x) isnumeric(x) && isvector(x) && all(x >= 0));
    p.addRequired('intensities', @(x) isnumeric(x));
    p.addRequired('experiment',  @(x) ischar(x) || isstring(x));
    p.addParameter('MaxIter', 1000,  @(x) isnumeric(x) && isscalar(x) && x >= 1);
    p.addParameter('TolFun',  1e-9,  @(x) isnumeric(x) && isscalar(x) && x > 0);
    p.addParameter('TolX',    1e-9,  @(x) isnumeric(x) && isscalar(x) && x > 0);
    p.addParameter('Robust',  'off', @(x) ismember(lower(char(x)), {'off','lar','bisquare'}));
    p.parse(delays, intensities, experiment, varargin{:});

    delays     = p.Results.delays(:);           % force column vector
    experiment = char(p.Results.experiment);

    % --- Normalise intensities to MxN matrix ---
    ints = p.Results.intensities;
    if isvector(ints)
        ints = ints(:)';                        % normalise to 1xN
    end
    [nRegions, nPoints] = size(ints);
    if nPoints ~= numel(delays)
        % try transposing
        if nRegions == numel(delays)
            ints      = ints';
            [nRegions, nPoints] = size(ints);
        else
            error('nmr:relax:fitRelaxation:sizeMismatch', ...
                'Dimensions of intensities (%dx%d) and delays (%d points) do not match.', ...
                size(ints,1), size(ints,2), numel(delays));
        end
    end

    % --- Validate experiment type ---
    validExps = {'T1_IR', 'T1_SR', 'T2_CPMG', 'T2_biexp'};
    if ~ismember(experiment, validExps)
        error('nmr:relax:fitRelaxation:unknownExperiment', ...
            'experiment must be ''T1_IR'', ''T1_SR'', ''T2_CPMG'', or ''T2_biexp'' (received: ''%s'').', ...
            experiment);
    end

    % --- Build fittype and model string ---
    [ft, modelStr, paramNames] = i_buildFitType(experiment);

    opts           = fitoptions(ft);
    opts.MaxIter   = p.Results.MaxIter;
    opts.TolFun    = p.Results.TolFun;
    opts.TolX      = p.Results.TolX;
    opts.Robust    = p.Results.Robust;
    opts.Display   = 'off';

    % --- Fit each region ---
    fits(1, nRegions) = i_emptyFit();           % pre-allocate struct array
    for k = 1:nRegions
        y = ints(k, :)';                        % column vector Nx1
        [startPt, lb, ub] = i_estimateStart(delays, y, experiment);
        opts.StartPoint = startPt;
        opts.Lower      = lb;
        opts.Upper      = ub;

        try
            [fo, gof]  = fit(delays, y, ft, opts);
            fits(k)    = i_extractFit(fo, gof, delays, y, experiment, paramNames);
        catch ME
            nmr.util.log.warn('fitRelaxation: fit for region %d failed: %s', k, ME.message);
            fits(k)    = i_emptyFit();
            fits(k).converged = false;
        end
    end

    % --- Assemble result struct ---
    result.experiment = experiment;
    result.delays     = delays;
    result.nRegions   = nRegions;
    result.nPoints    = nPoints;
    result.model      = modelStr;
    result.fitOptions = struct( ...
        'MaxIter', p.Results.MaxIter, ...
        'TolFun',  p.Results.TolFun, ...
        'TolX',    p.Results.TolX, ...
        'Robust',  p.Results.Robust);
    result.fits       = fits;
    result.timestamp  = datestr(now, 'yyyy-mm-dd HH:MM:SS'); %#ok<DATST,TNOW1>

    nmr.util.log.info('fitRelaxation: %s - %d regions x %d points complete', experiment, nRegions, nPoints);
end

% =============================================================================
% Local functions
% =============================================================================

function [ft, modelStr, paramNames] = i_buildFitType(experiment)
% Return fittype object, model string, and parameter name list
    switch experiment
        case 'T1_IR'
            modelStr   = 'M0 * (1 - c * exp(-x/T1))';
            ft         = fittype(modelStr, 'independent', 'x', ...
                                 'coefficients', {'M0', 'c', 'T1'});
            paramNames = {'M0', 'c', 'T1'};
        case 'T1_SR'
            modelStr   = 'M0 * (1 - exp(-x/T1))';
            ft         = fittype(modelStr, 'independent', 'x', ...
                                 'coefficients', {'M0', 'T1'});
            paramNames = {'M0', 'T1'};
        case 'T2_CPMG'
            modelStr   = 'M0 * exp(-x/T2)';
            ft         = fittype(modelStr, 'independent', 'x', ...
                                 'coefficients', {'M0', 'T2'});
            paramNames = {'M0', 'T2'};
        case 'T2_biexp'
            modelStr   = 'A1 * exp(-x/T2a) + A2 * exp(-x/T2b)';
            ft         = fittype(modelStr, 'independent', 'x', ...
                                 'coefficients', {'A1', 'A2', 'T2a', 'T2b'});
            paramNames = {'A1', 'A2', 'T2a', 'T2b'};
    end
end

function [sp, lb, ub] = i_estimateStart(delays, y, experiment)
% Estimate initial values, lower and upper bounds based on experiment type
    absY  = abs(y);
    M0est = max(absY);
    if M0est == 0; M0est = 1; end

    switch experiment
        case 'T1_IR'
            % Estimate T1 from zero-crossing: c~2 means tau0 ~ T1*ln2
            posIdx = find(y > 0, 1, 'first');
            if ~isempty(posIdx) && posIdx > 1
                T1est = delays(posIdx) / log(2);
            else
                T1est = max(delays) / 5;
            end
            T1est = max(T1est, 1e-6);
            sp = [M0est, 2.0,  T1est];
            lb = [0,     0.5,  1e-6 ];
            ub = [inf,   2.5,  max(delays) * 10];

        case 'T1_SR'
            % Delay at which signal reaches ~63% of maximum ~ T1
            target = M0est * (1 - exp(-1));
            idx    = find(y >= target, 1, 'first');
            if ~isempty(idx)
                T1est = delays(idx);
            else
                T1est = max(delays) / 3;
            end
            T1est = max(T1est, 1e-6);
            sp = [M0est, T1est];
            lb = [0,     1e-6];
            ub = [inf,   max(delays) * 10];

        case 'T2_CPMG'
            % Log-linear regression (positive values only) for initial T2 estimate
            posIdx = y > 0;
            if sum(posIdx) >= 2
                p_lin = polyfit(delays(posIdx), log(y(posIdx)), 1);
                T2est = max(-1 / p_lin(1), 1e-6);
            else
                T2est = max(delays) / 5;
            end
            T2est = max(T2est, 1e-6);
            sp = [M0est, T2est];
            lb = [0,     1e-6];
            ub = [inf,   max(delays) * 100];

        case 'T2_biexp'
            % Bi-exponential: A1*exp(-t/T2a) + A2*exp(-t/T2b) with T2a < T2b
            % Step 1: mono-exponential estimate via log-linear regression
            posIdx = y > 0;
            if sum(posIdx) >= 2
                p_lin   = polyfit(delays(posIdx), log(y(posIdx)), 1);
                T2_mono = max(-1 / p_lin(1), 1e-6);
            else
                T2_mono = max(delays) / 5;
            end
            T2a_init = max(T2_mono / 3, 1e-6);
            T2b_init = max(T2_mono * 3, T2a_init * 2);
            A1_init  = M0est / 2;
            A2_init  = M0est / 2;
            sp = [A1_init, A2_init, T2a_init, T2b_init];
            lb = [0,       0,       1e-6,     1e-6];
            ub = [2*M0est, 2*M0est, max(delays)*100, max(delays)*100];
    end
end

function s = i_extractFit(fo, gof, delays, y, experiment, paramNames)
% Assemble result struct from fitobject and gof
    ci = confint(fo, 0.95);             % 2xnParam (row1=lower, row2=upper)
    s.converged = true;
    nK = numel(paramNames);             % number of model parameters
    nN = numel(y);                      % number of data points

    if strcmp(experiment, 'T2_biexp')
        % Bi-exponential: coefficients are A1, A2, T2a, T2b
        A1raw  = fo.A1;
        A2raw  = fo.A2;
        T2aRaw = fo.T2a;
        T2bRaw = fo.T2b;

        % Enforce T2a < T2b (swap if needed)
        if T2aRaw > T2bRaw
            tmpT = T2aRaw; T2aRaw = T2bRaw; T2bRaw = tmpT;
            tmpA = A1raw;  A1raw  = A2raw;   A2raw  = tmpA;
            % Swap CI columns accordingly
            idxA1  = strcmp(paramNames, 'A1');
            idxA2  = strcmp(paramNames, 'A2');
            idxT2a = strcmp(paramNames, 'T2a');
            idxT2b = strcmp(paramNames, 'T2b');
            ciA1  = ci(:, idxA2)';   % swapped
            ciA2  = ci(:, idxA1)';
            ciT2a = ci(:, idxT2b)';
            ciT2b = ci(:, idxT2a)';
        else
            idxA1  = strcmp(paramNames, 'A1');
            idxA2  = strcmp(paramNames, 'A2');
            idxT2a = strcmp(paramNames, 'T2a');
            idxT2b = strcmp(paramNames, 'T2b');
            ciA1  = ci(:, idxA1)';
            ciA2  = ci(:, idxA2)';
            ciT2a = ci(:, idxT2a)';
            ciT2b = ci(:, idxT2b)';
        end

        s.T_value = T2aRaw;            % short component
        s.T_ci    = ciT2a;
        s.M0      = A1raw;             % amplitude for short component
        s.M0_ci   = ciA1;
        s.c       = NaN;
        s.c_ci    = [NaN, NaN];
        s.T2b     = T2bRaw;
        s.T2b_ci  = ciT2b;
        s.A2      = A2raw;
        s.A2_ci   = ciA2;
        sumA      = A1raw + A2raw;
        if sumA > 0
            s.fractions = [A1raw / sumA, A2raw / sumA];
        else
            s.fractions = [NaN, NaN];
        end
    else
        % Mono-exponential models (T1_IR, T1_SR, T2_CPMG)
        % M0
        idxM0    = strcmp(paramNames, 'M0');
        s.M0     = fo.M0;
        s.M0_ci  = ci(:, idxM0)';

        % T1 or T2
        if strcmp(experiment, 'T2_CPMG')
            s.T_value = fo.T2;
            idxT      = strcmp(paramNames, 'T2');
        else
            s.T_value = fo.T1;
            idxT      = strcmp(paramNames, 'T1');
        end
        s.T_ci = ci(:, idxT)';

        % c parameter (T1_IR only)
        if strcmp(experiment, 'T1_IR')
            idxC   = strcmp(paramNames, 'c');
            s.c    = fo.c;
            s.c_ci = ci(:, idxC)';
        else
            s.c    = NaN;
            s.c_ci = [NaN, NaN];
        end

        % Biexponential fields – NaN for mono models
        s.T2b       = NaN;
        s.T2b_ci    = [NaN, NaN];
        s.A2        = NaN;
        s.A2_ci     = [NaN, NaN];
        s.fractions = [NaN, NaN];
    end

    % Residuals and goodness-of-fit metrics
    yhat              = fo(delays);
    s.intensities_obs = y(:)';
    s.intensities_fit = yhat(:)';
    s.residuals       = (y(:) - yhat(:))';
    s.r_squared       = gof.rsquare;
    s.rmse            = gof.rmse;

    % AIC / BIC (ADR-028)
    RSS      = sum(s.residuals.^2);
    s.nParams = nK;
    if nN > 0 && RSS > 0
        s.aic = nN * log(RSS / nN) + 2 * nK;
        s.bic = nN * log(RSS / nN) + nK * log(nN);
    else
        s.aic = NaN;
        s.bic = NaN;
    end
end

function s = i_emptyFit()
% Empty fit struct for pre-allocation or convergence failure
    s.T_value         = NaN;
    s.T_ci            = [NaN, NaN];
    s.M0              = NaN;
    s.M0_ci           = [NaN, NaN];
    s.c               = NaN;
    s.c_ci            = [NaN, NaN];
    s.T2b             = NaN;
    s.T2b_ci          = [NaN, NaN];
    s.A2              = NaN;
    s.A2_ci           = [NaN, NaN];
    s.fractions       = [NaN, NaN];
    s.aic             = NaN;
    s.bic             = NaN;
    s.nParams         = NaN;
    s.intensities_obs = [];
    s.intensities_fit = [];
    s.residuals       = [];
    s.r_squared       = NaN;
    s.rmse            = NaN;
    s.converged       = false;
end
