function T = toTable(nmrDataArray, varargin)
% nmr.ml.toTable  Convert nmrData array to ML-ready MATLAB table
%
%   T = nmr.ml.toTable(nmrDataArray)
%   T = nmr.ml.toTable(nmrDataArray, Name, Value)
%
% Linearly interpolates each spectrum onto a common ppm grid.
% Returns a table with one row per sample, ready for MATLAB Classification Learner / fitcsvm etc. (ADR-016).
%
% Preconditions:
%   Each nmrData must have had nmr.processing.doFFT applied (proc.isFT == true).
%   spec.data and spec.ppm must be set.
%   Only 1D data is supported; 2D data raises an error.
%
% Arguments:
%   nmrDataArray : struct array or cell array of nmrData (N >= 1)
%
% Name-Value options (ADR-016):
%   'PpmRange'    [1x2 double]  - [ppm_lo, ppm_hi].
%                                 Omitted: auto-computed as intersection of all input spectra
%   'NPts'        integer >= 2  - number of output grid points. Default: 1024
%   'UseReal'     logical       - true (default): use real part. false: use absolute value
%   'Normalize'   char          - 'none' (default) | 'max' | 'area'
%   'IncludeMeta' logical       - true (default): append Vendor/Nucleus/Source columns
%
% Output T : table
%   - Feature columns f0001 ... fN (double): interpolated spectral intensities (descending ppm order)
%   - T.Properties.VariableDescriptions: ppm value for each feature column ('ppm=X.XXXX')
%   - T.Properties.UserData.ppm_grid   : descending ppm grid vector (length = NPts)
%   - T.Properties.UserData.ppm_range  : [ppm_lo, ppm_hi]
%   - T.Properties.UserData.normalize  : normalisation method used
%   - T.Properties.UserData.use_real   : UseReal setting
%   - (IncludeMeta=true) Vendor  (categorical): info.vendor
%   - (IncludeMeta=true) Nucleus (categorical): params.nucleus
%   - (IncludeMeta=true) Source  (string)     : info.source_path
%
% Examples:
%   % Convert 3 synthetic datasets
%   T = nmr.ml.toTable([d1, d2, d3]);
%
%   % Specify ppm range and number of points
%   T = nmr.ml.toTable(dataArray, 'PpmRange', [0 10], 'NPts', 512);
%
%   % Normalisation + no metadata
%   T = nmr.ml.toTable(dataArray, 'Normalize', 'max', 'IncludeMeta', false);
%
%   % Passing to Classification Learner
%   T.Label = categorical({'A','B','A'});
%   classificationLearner(T, 'Label');
%
% See also: nmr.ml.buildFeatureMatrix, nmr.ml.runPCA, nmr.ml.runPLSDA

    % --- Argument parser ---
    p = inputParser;
    p.addRequired('nmrDataArray');
    p.addParameter('PpmRange',    [],      @(x) isnumeric(x) && numel(x) == 2);
    p.addParameter('NPts',        1024,    @(x) isnumeric(x) && isscalar(x) && x >= 2);
    p.addParameter('UseReal',     true,    @(x) islogical(x) && isscalar(x));
    p.addParameter('Normalize',   'none',  @(x) (ischar(x) || isstring(x)) && ismember(char(x), {'none','max','area'}));
    p.addParameter('IncludeMeta', true,    @(x) islogical(x) && isscalar(x));
    p.parse(nmrDataArray, varargin{:});
    opt = p.Results;

    % --- Unify input to cell array ---
    if isstruct(nmrDataArray)
        N = numel(nmrDataArray);
        getItem = @(k) nmrDataArray(k);
    elseif iscell(nmrDataArray)
        N = numel(nmrDataArray);
        getItem = @(k) nmrDataArray{k};
    else
        error('nmr:ml:toTable:invalidInput', ...
              'nmrDataArray must be a struct array or cell array.');
    end

    if N == 0
        error('nmr:ml:toTable:emptyInput', 'nmrDataArray is empty.');
    end

    % --- Validate each nmrData + collect ppm ranges ---
    ppm_mins = zeros(1, N);
    ppm_maxs = zeros(1, N);
    for k = 1:N
        d = getItem(k);
        if ~isfield(d, 'proc') || ~isfield(d.proc, 'isFT') || ~d.proc.isFT
            error('nmr:ml:toTable:notFT', ...
                  'nmrData(%d) has not been FFT-processed. Run nmr.processing.doFFT first.', k);
        end
        if ~isfield(d, 'spec') || isempty(d.spec.ppm) || isempty(d.spec.data)
            error('nmr:ml:toTable:noSpec', ...
                  'nmrData(%d) has empty spec.ppm or spec.data.', k);
        end
        if isfield(d, 'raw') && isfield(d.raw, 'dim') && d.raw.dim == 2
            error('nmr:ml:toTable:dim2NotSupported', ...
                  'nmrData(%d) is 2D data. toTable supports 1D spectra only.\nFor 2D data, extract the target F2 slice first.', k);
        end
        ppm_mins(k) = min(d.spec.ppm);
        ppm_maxs(k) = max(d.spec.ppm);
    end

    % --- Determine ppm range ---
    if isempty(opt.PpmRange)
        % intersection of all input spectra (ADR-016)
        ppm_lo = max(ppm_mins);   % maximum of per-spectrum min ppm
        ppm_hi = min(ppm_maxs);   % minimum of per-spectrum max ppm
        if ppm_lo >= ppm_hi
            error('nmr:ml:toTable:noPpmOverlap', ...
                  ['No common ppm range exists among input spectra (lo=%.3f, hi=%.3f).' ...
                   newline 'For mixed nuclei (1H/13C etc.), specify ''PpmRange'' explicitly.'], ...
                  ppm_lo, ppm_hi);
        end
    else
        ppm_lo = min(opt.PpmRange);
        ppm_hi = max(opt.PpmRange);
        if ppm_lo >= ppm_hi
            error('nmr:ml:toTable:invalidPpmRange', ...
                  'PpmRange [lo, hi] is invalid (lo=%.3f, hi=%.3f).', ppm_lo, ppm_hi);
        end
    end

    % --- Common ppm grid: descending (NMR convention, ADR-006) ---
    nPts     = round(opt.NPts);
    ppm_grid = linspace(ppm_hi, ppm_lo, nPts);   % descending: ppm_grid(1) = ppm_hi

    % --- Build feature matrix ---
    X = zeros(N, nPts);
    for k = 1:N
        d    = getItem(k);
        spec = d.spec.data;

        % normalise to column vector just in case (1D standard is npts x 1)
        if ~isvector(spec)
            % 2D was already caught above, but defensive guard
            spec = spec(:, 1);
        end
        spec = spec(:);
        ppm  = d.spec.ppm(:);

        % real part or absolute value
        if opt.UseReal
            yvals = real(spec);
        else
            yvals = abs(spec);
        end

        % linear interpolation (out-of-range extrapolated as 0)
        yi = interp1(ppm, yvals, ppm_grid, 'linear', 0);

        % normalisation
        switch opt.Normalize
            case 'max'
                mx = max(abs(yi));
                if mx > 0
                    yi = yi / mx;
                end
            case 'area'
                % ppm_grid is descending -> trapz returns negative -> abs for positive area
                ar = abs(trapz(ppm_grid, yi));
                if ar > 0
                    yi = yi / ar;
                end
        end

        X(k, :) = yi;
    end

    % --- Column names: f0001 ... fN (at least 4 digits, ADR-016) ---
    nDigits  = max(4, length(num2str(nPts)));
    fmt      = sprintf('f%%0%dd', nDigits);
    varNames = arrayfun(@(j) sprintf(fmt, j), 1:nPts, 'UniformOutput', false);

    % --- Create feature table ---
    T = array2table(X, 'VariableNames', varNames);

    % Record ppm values in VariableDescriptions
    descs = arrayfun(@(pp) sprintf('ppm=%.4f', pp), ppm_grid, 'UniformOutput', false);
    T.Properties.VariableDescriptions = descs;

    % --- Add metadata columns (IncludeMeta=true) ---
    if opt.IncludeMeta
        vendors = cell(N, 1);
        nuclei  = cell(N, 1);
        sources = strings(N, 1);
        for k = 1:N
            d = getItem(k);
            if isfield(d, 'info') && isfield(d.info, 'vendor')
                vendors{k} = d.info.vendor;
            else
                vendors{k} = 'Unknown';
            end
            if isfield(d, 'params') && isfield(d.params, 'nucleus')
                nuclei{k} = d.params.nucleus;
            else
                nuclei{k} = 'Unknown';
            end
            if isfield(d, 'info') && isfield(d.info, 'source_path')
                sources(k) = string(d.info.source_path);
            else
                sources(k) = "";
            end
        end
        T.Vendor  = categorical(vendors);
        T.Nucleus = categorical(nuclei);
        T.Source  = sources;
    end

    % --- Store ppm grid information in UserData ---
    T.Properties.UserData.ppm_grid  = ppm_grid;
    T.Properties.UserData.ppm_range = [ppm_lo, ppm_hi];
    T.Properties.UserData.normalize = opt.Normalize;
    T.Properties.UserData.use_real  = opt.UseReal;
end
