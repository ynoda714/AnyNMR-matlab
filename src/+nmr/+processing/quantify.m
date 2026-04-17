function nmrData = quantify(nmrData, reference, targets, varargin)
% nmr.processing.quantify  qNMR quantification by internal standard method
%
%   nmrData = nmr.processing.quantify(nmrData, reference, targets)
%   nmrData = nmr.processing.quantify(nmrData, reference, targets, Name, Value)
%
% Preconditions:
%   nmr.processing.integrate must have been called and nmrData.quant.regions must exist.
%
% Arguments:
%   reference : struct - internal standard information
%     .region_idx  (integer)  - index into quant.regions (1-based)
%     .nH          (integer)  - number of protons integrated for reference
%     .mw          (double)   - molecular weight (g/mol)
%     .purity      (double)   - reference standard purity (0-1, e.g. 0.999)
%     .mass_mg     (double)   - weighed mass (mg)
%     .name        (char)     - reference compound name (e.g. 'DMSO2')
%
%   targets : struct array - list of compounds to quantify
%     .region_idx  (integer)  - index into quant.regions (1-based)
%     .nH          (integer)  - number of protons integrated for target peak
%     .mw          (double)   - molecular weight (g/mol)
%     .mass_mg     (double)   - weighed mass (mg). Set to 1 if unknown (purity only).
%     .name        (char)     - compound name
%
% Name-Value options:
%   'scaleFactor' (double, default 1.0) - additional scale factor (e.g. for PULCON)
%
% Name-Value options (uncertainty propagation, GUM 2008 compliant):
%   'u_mass_mg'      (double, default 0.1)  - weighing standard uncertainty (mg), applied to all masses.
%                                             Typical combined uncertainty for an analytical balance (0.1 mg resolution).
%   'u_mass_ref_mg'  (double, default NaN)  - reference weighing uncertainty (mg) override.
%                                             Uses u_mass_mg when NaN.
%   'u_purity_ref'   (double, default auto) - reference purity standard uncertainty (0-1 scale).
%                                             Uses reference.purity * 0.001 (0.1% relative) when NaN.
%   'u_mw_ref_rel'   (double, default 0)    - relative standard uncertainty of reference MW (dimensionless)
%   'u_mw_x_rel'     (double, default 0)    - relative standard uncertainty of target MW (dimensionless)
%   'u_integral_rel' (double, default auto) - relative standard uncertainty of integrals (dimensionless).
%                                             When NaN: estimated as 1/SNR from proc.snr;
%                                             defaults to 0.02 (2%) if SNR is unavailable.
%   'k_coverage'     (double, default 2)    - coverage factor for expanded uncertainty
%                                             k=2 -> approximately 95% confidence level
%
% Quantification equation (ICH Q2 internal standard method):
%   P_x = (I_x / I_std) x (N_std / N_x) x (M_x / M_std) x (m_std / m_x) x P_std
%   where I = integral, N = num protons, M = molecular weight, m = mass, P = purity
%
% Uncertainty propagation (GUM 2008, eq. 13 - logarithmic differentiation):
%   u_c,rel = sqrt(u_rel(I_x)^2 + u_rel(I_std)^2 +
%                  u_rel(m_x)^2 + u_rel(m_std)^2 +
%                  u_rel(M_x)^2 + u_rel(M_std)^2 +
%                  u_rel(P_std)^2)
%   u_c(P_x) = P_x x u_c,rel   (combined standard uncertainty)
%   U        = k x u_c          (expanded uncertainty, k=2)
%
% Output: updates nmrData.quant.reference / results / method
%   nmrData.quant.results(k).name           - compound name
%   nmrData.quant.results(k).purity         - calculated purity (0-1)
%   nmrData.quant.results(k).purity_pct     - calculated purity (%)
%   nmrData.quant.results(k).integral_ratio - I_x / I_std
%   nmrData.quant.results(k).uncertainty.u_c       - combined standard uncertainty (absolute)
%   nmrData.quant.results(k).uncertainty.u_c_rel   - relative combined standard uncertainty (%)
%   nmrData.quant.results(k).uncertainty.U         - expanded uncertainty (k x u_c)
%   nmrData.quant.results(k).uncertainty.U_rel     - relative expanded uncertainty (%)
%   nmrData.quant.results(k).uncertainty.k         - coverage factor
%   nmrData.quant.results(k).uncertainty.contributions - relative contribution of each uncertainty source (%)
%     .u_I_x_rel, .u_I_ref_rel   - target/reference integral
%     .u_m_x_rel, .u_m_ref_rel   - target/reference mass
%     .u_mw_x_rel, .u_mw_ref_rel - target/reference molecular weight
%     .u_purity_ref_rel           - reference purity
%
% Example:
%   ref.name = 'DMSO2'; ref.region_idx = 1; ref.nH = 6;
%   ref.mw = 94.13; ref.purity = 0.999; ref.mass_mg = 5.23;
%   tgt.name = 'Rutin'; tgt.region_idx = 2; tgt.nH = 1;
%   tgt.mw = 610.52; tgt.mass_mg = 3.08;
%   nmrData = nmr.processing.quantify(nmrData, ref, tgt);
%
% See also: nmr.processing.integrate, nmr.processing.validateQuant

    % --- Precondition check ---
    if ~isfield(nmrData, 'quant') || ~isfield(nmrData.quant, 'regions') ...
            || isempty(nmrData.quant.regions)
        error('nmr:processing:quantify:noRegions', ...
              'nmrData.quant.regions is not set. Run integrate first.');
    end

    regions = nmrData.quant.regions;
    nRegions = numel(regions);

    % --- reference validation ---
    requiredRefFields = {'region_idx', 'nH', 'mw', 'purity', 'mass_mg', 'name'};
    for f = requiredRefFields
        if ~isfield(reference, f{1})
            error('nmr:processing:quantify:missingRefField', ...
                  'reference is missing required field "%s".', f{1});
        end
    end
    if reference.region_idx < 1 || reference.region_idx > nRegions
        error('nmr:processing:quantify:invalidRefIdx', ...
              'reference.region_idx = %d is out of range (1-%d).', ...
              reference.region_idx, nRegions);
    end
    if reference.purity <= 0 || reference.purity > 1
        error('nmr:processing:quantify:invalidPurity', ...
              'reference.purity = %.4f is invalid (must be 0 < purity <= 1).', reference.purity);
    end

    I_std = regions(reference.region_idx).integral;
    if I_std <= 0
        error('nmr:processing:quantify:zeroIntegral', ...
              'Reference integral is zero or negative (region_idx = %d). Check the integration region.', ...
              reference.region_idx);
    end

    % --- Options parsing ---
    p = inputParser();
    p.addParameter('scaleFactor',     1.0, @(x) isnumeric(x) && isscalar(x) && x > 0);
    p.addParameter('u_mass_mg',       0.1, @(x) isnumeric(x) && isscalar(x) && x >= 0);
    p.addParameter('u_mass_ref_mg',   NaN, @(x) isnumeric(x) && isscalar(x) && (isnan(x) || x >= 0));
    p.addParameter('u_purity_ref',    NaN, @(x) isnumeric(x) && isscalar(x) && (isnan(x) || x >= 0));
    p.addParameter('u_mw_ref_rel',    0.0, @(x) isnumeric(x) && isscalar(x) && x >= 0);
    p.addParameter('u_mw_x_rel',      0.0, @(x) isnumeric(x) && isscalar(x) && x >= 0);
    p.addParameter('u_integral_rel',  NaN, @(x) isnumeric(x) && isscalar(x) && (isnan(x) || x >= 0));
    p.addParameter('k_coverage',      2.0, @(x) isnumeric(x) && isscalar(x) && x > 0);
    p.parse(varargin{:});
    scaleFactor = p.Results.scaleFactor;

    % --- Expand uncertainty parameters ---
    unc_u_mass_mg     = p.Results.u_mass_mg;
    unc_u_mass_ref_mg = p.Results.u_mass_ref_mg;
    if isnan(unc_u_mass_ref_mg)
        unc_u_mass_ref_mg = unc_u_mass_mg;
    end
    unc_u_purity_ref_in = p.Results.u_purity_ref;  % NaN = auto
    unc_u_mw_ref_rel    = p.Results.u_mw_ref_rel;
    unc_u_mw_x_rel      = p.Results.u_mw_x_rel;
    unc_k               = p.Results.k_coverage;

    % Integral relative uncertainty: specified > proc.snr > default 2%
    unc_u_int_rel = p.Results.u_integral_rel;
    if isnan(unc_u_int_rel)
        if isfield(nmrData, 'proc') && isfield(nmrData.proc, 'snr') ...
                && isnumeric(nmrData.proc.snr) && ~isnan(nmrData.proc.snr) ...
                && nmrData.proc.snr > 0
            unc_u_int_rel = 1.0 / nmrData.proc.snr;
        else
            unc_u_int_rel = 0.02;   % default 2%
        end
    end

    % Reference purity uncertainty: specified > 0.1% relative
    unc_u_purity_ref = unc_u_purity_ref_in;
    if isnan(unc_u_purity_ref)
        unc_u_purity_ref = reference.purity * 0.001;
    end

    % --- Quantify each target compound ---
    if ~isstruct(targets)
        error('nmr:processing:quantify:invalidTargets', ...
              'targets must be a struct or struct array.');
    end

    requiredTgtFields = {'region_idx', 'nH', 'mw', 'mass_mg', 'name'};
    results = struct('name', {}, 'purity', {}, 'purity_pct', {}, 'integral_ratio', {});

    for k = 1:numel(targets)
        tgt = targets(k);
        for f = requiredTgtFields
            if ~isfield(tgt, f{1})
                error('nmr:processing:quantify:missingTgtField', ...
                      'targets(%d) is missing required field "%s".', k, f{1});
            end
        end
        if tgt.region_idx < 1 || tgt.region_idx > nRegions
            error('nmr:processing:quantify:invalidTgtIdx', ...
                  'targets(%d).region_idx = %d is out of range (1-%d).', ...
                  k, tgt.region_idx, nRegions);
        end

        I_x = regions(tgt.region_idx).integral;

        % purity equation
        ratio = I_x / I_std;
        purity = ratio ...
               * (reference.nH / tgt.nH) ...
               * (tgt.mw / reference.mw) ...
               * (reference.mass_mg / tgt.mass_mg) ...
               * reference.purity ...
               * scaleFactor;

        results(k).name           = tgt.name;
        results(k).purity         = purity;
        results(k).purity_pct     = purity * 100;
        results(k).integral_ratio = ratio;

        % --- GUM uncertainty propagation (D-1) ---
        u_rel_I_x   = unc_u_int_rel;
        u_rel_I_ref = unc_u_int_rel;
        u_rel_m_x   = unc_u_mass_mg / tgt.mass_mg;
        u_rel_m_ref = unc_u_mass_ref_mg / reference.mass_mg;
        u_rel_M_x   = unc_u_mw_x_rel;
        u_rel_M_ref = unc_u_mw_ref_rel;
        u_rel_P_ref = unc_u_purity_ref / reference.purity;
        u_c_rel = sqrt(u_rel_I_x^2   + u_rel_I_ref^2 + ...
                       u_rel_m_x^2   + u_rel_m_ref^2 + ...
                       u_rel_M_x^2   + u_rel_M_ref^2 + ...
                       u_rel_P_ref^2);
        u_c = abs(purity) * u_c_rel;
        U   = unc_k * u_c;
        unc_struct.u_c     = u_c;
        unc_struct.u_c_rel = u_c_rel * 100;
        unc_struct.U       = U;
        unc_struct.U_rel   = unc_k * u_c_rel * 100;
        unc_struct.k       = unc_k;
        unc_struct.contributions = struct( ...
            'u_I_x_rel',        u_rel_I_x   * 100, ...
            'u_I_ref_rel',      u_rel_I_ref * 100, ...
            'u_m_x_rel',        u_rel_m_x   * 100, ...
            'u_m_ref_rel',      u_rel_m_ref * 100, ...
            'u_mw_x_rel',       u_rel_M_x   * 100, ...
            'u_mw_ref_rel',     u_rel_M_ref * 100, ...
            'u_purity_ref_rel', u_rel_P_ref * 100);
        results(k).uncertainty = unc_struct;

        nmr.util.log.info('quantify: %s - purity = %.2f%%  U = +-%.2f%% (k=%g)  (I_x/I_std = %.4f)', ...
                          tgt.name, purity * 100, U * 100, unc_k, ratio);
    end

    % --- Update nmrData.quant ---
    nmrData.quant.reference = reference;
    nmrData.quant.results   = results;
    nmrData.quant.method    = 'internal_standard';

    % --- Processing history ---
    h = struct();
    h.operation = 'quantify';
    h.params    = struct('reference',  reference.name, ...
                         'nTargets',   numel(targets), ...
                         'scaleFactor', scaleFactor, ...
                         'k_coverage', unc_k);
    h.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS'); %#ok<DATST,TNOW1>
    if isfield(nmrData.proc, 'history') && ~isempty(nmrData.proc.history)
        nmrData.proc.history(end+1) = h;
    else
        nmrData.proc.history = h;
    end
end
