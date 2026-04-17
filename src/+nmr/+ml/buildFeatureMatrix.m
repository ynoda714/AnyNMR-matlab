function T = buildFeatureMatrix(nmrDataArray, varargin)
% nmr.ml.buildFeatureMatrix  Generate feature table using uniform ppm binning and PQN normalisation
%
%   T = nmr.ml.buildFeatureMatrix(nmrDataArray)
%   T = nmr.ml.buildFeatureMatrix(nmrDataArray, Name, Value)
%
% Difference from toTable:
%   toTable           : linear interpolation -> dense ppm grid (high resolution)
%   buildFeatureMatrix: uniform binning -> low-dimensional, noise-robust (multivariate analysis)
%
% Preconditions:
%   Each nmrData must have had nmr.processing.doFFT applied (proc.isFT == true).
%   spec.data and spec.ppm must be set.
%   Only 1D data is supported; 2D data raises an error.
%
% Arguments:
%   nmrDataArray : struct array or cell array of nmrData (N >= 1)
%
% Name-Value options (ADR-017):
%   'PpmRange'       [1x2 double]  - [ppm_lo, ppm_hi].
%                                    Omitted: auto-computed as intersection of all input spectra
%   'BinWidth'       double > 0    - bin width (ppm). Default: 0.005
%   'BinMethod'      char          - 'sum' (default) | 'mean' | 'max'
%   'Normalize'      char          - 'pqn' (default) | 'tsa' | 'max' | 'none'
%   'UseReal'        logical       - true (default): real part. false: absolute value
%   'ExcludeRegions' Nx2 double    - ppm regions to exclude (each row: [lo hi]).
%                                    Zero-filled before normalisation. E.g. [4.5 5.0; -0.1 0.1]
%   'IncludeMeta'    logical       - true (default): append Vendor/Nucleus/Source columns
%
% Normalisation methods:
%   'pqn'  : Probabilistic Quotient Normalization (Dieterle 2006)
%            Reference = column-wise median spectrum over all samples. Robust to outliers.
%   'tsa'  : Total Spectral Area. Normalises so that the sum of all bins = 1.
%   'max'  : Normalises so that the maximum value = 1.
%   'none' : No normalisation.
%
% Output T : table
%   - Feature columns b0001...bN (double, descending ppm order, ADR-017)
%   - T.Properties.VariableDescriptions: bin centre ppm for each column ('ppm=X.XXXX')
%   - T.Properties.UserData.bin_centers : descending bin centre vector (length = nBins)
%   - T.Properties.UserData.bin_edges   : descending bin edge vector (length = nBins+1)
%   - T.Properties.UserData.ppm_range   : [ppm_lo, ppm_hi]
%   - T.Properties.UserData.bin_width   : actual bin width (ppm)
%   - T.Properties.UserData.normalize   : normalisation method used
%   - T.Properties.UserData.use_real    : UseReal setting
%   - (IncludeMeta=true) Vendor  (categorical): info.vendor
%   - (IncludeMeta=true) Nucleus (categorical): params.nucleus
%   - (IncludeMeta=true) Source  (string)     : info.source_path
%
% Examples:
%   % Default settings (PQN + 0.005 ppm bins)
%   T = nmr.ml.buildFeatureMatrix([d1, d2, d3]);
%
%   % Specify bin width and range
%   T = nmr.ml.buildFeatureMatrix(dataArr, 'BinWidth', 0.01, 'PpmRange', [0 10]);
%
%   % Exclude water peak + TSA normalisation
%   T = nmr.ml.buildFeatureMatrix(dataArr, ...
%       'ExcludeRegions', [4.5 5.0], 'Normalize', 'tsa');
%
%   % Passing to PCA
%   M = table2array(T(:, 1:end-3));   % exclude 3 meta columns
%   [coeff, score] = pca(M);
%
% See also: nmr.ml.toTable, nmr.ml.runPCA, nmr.ml.runPLSDA

% ---------- Input validation ----------
p = inputParser;
p.FunctionName = 'nmr.ml.buildFeatureMatrix';
addRequired(p, 'nmrDataArray');
addParameter(p, 'PpmRange',       [],      @(x) isnumeric(x) && numel(x)==2);
addParameter(p, 'BinWidth',       0.005,   @(x) isnumeric(x) && isscalar(x) && x>0);
addParameter(p, 'BinMethod',      'sum',   @(x) ismember(lower(x), {'sum','mean','max'}));
addParameter(p, 'Normalize',      'pqn',   @(x) ismember(lower(x), {'none','pqn','tsa','max'}));
addParameter(p, 'UseReal',        true,    @(x) islogical(x) && isscalar(x));
addParameter(p, 'ExcludeRegions', [],      @(x) isnumeric(x) && (isempty(x) || size(x,2)==2));
addParameter(p, 'IncludeMeta',    true,    @(x) islogical(x) && isscalar(x));
parse(p, nmrDataArray, varargin{:});

binWidth    = p.Results.BinWidth;
binMethod   = lower(p.Results.BinMethod);
normalize   = lower(p.Results.Normalize);
useReal     = p.Results.UseReal;
excludeRegs = p.Results.ExcludeRegions;
includeMeta = p.Results.IncludeMeta;
ppmRangeIn  = p.Results.PpmRange;

% ---------- Normalise input array ----------
if iscell(nmrDataArray)
    if isempty(nmrDataArray)
        error('nmr:ml:buildFeatureMatrix:emptyInput', 'nmrDataArray is empty.');
    end
    getItem = @(k) nmrDataArray{k};
    N = numel(nmrDataArray);
elseif isstruct(nmrDataArray)
    if isempty(nmrDataArray)
        error('nmr:ml:buildFeatureMatrix:emptyInput', 'nmrDataArray is empty.');
    end
    getItem = @(k) nmrDataArray(k);
    N = numel(nmrDataArray);
else
    error('nmr:ml:buildFeatureMatrix:invalidInput', ...
          'nmrDataArray must be a struct array or cell array.');
end

% ---------- Validate each sample and collect ppm ranges ----------
ppm_mins = zeros(1, N);
ppm_maxs = zeros(1, N);
for k = 1:N
    d = getItem(k);
    if ~isfield(d,'proc') || ~isfield(d.proc,'isFT') || ~d.proc.isFT
        error('nmr:ml:buildFeatureMatrix:notFT', ...
              'nmrData(%d) has not been FFT-processed. Call doFFT first.', k);
    end
    if ~isfield(d,'spec') || ~isfield(d.spec,'ppm') || ...
       ~isfield(d.spec,'data') || isempty(d.spec.ppm) || isempty(d.spec.data)
        error('nmr:ml:buildFeatureMatrix:noSpec', ...
              'nmrData(%d) has no spec.ppm or spec.data.', k);
    end
    if isfield(d,'raw') && isfield(d.raw,'dim') && d.raw.dim == 2
        error('nmr:ml:buildFeatureMatrix:dim2NotSupported', ...
              'nmrData(%d) is 2D data. Pass a 1D slice after doFFT.', k);
    end
    ppm_mins(k) = min(d.spec.ppm);
    ppm_maxs(k) = max(d.spec.ppm);
end

% ---------- Determine ppm range ----------
if isempty(ppmRangeIn)
    ppm_lo = max(ppm_mins);
    ppm_hi = min(ppm_maxs);
else
    ppm_lo = min(ppmRangeIn);
    ppm_hi = max(ppmRangeIn);
end
if ppm_lo >= ppm_hi
    error('nmr:ml:buildFeatureMatrix:noPpmOverlap', ...
          'No common ppm range exists (ppm_lo=%.4f >= ppm_hi=%.4f).', ppm_lo, ppm_hi);
end

% ---------- Define bins ----------
nBins         = max(1, round((ppm_hi - ppm_lo) / binWidth));
actualBinWidth = (ppm_hi - ppm_lo) / nBins;
binEdgesAsc   = linspace(ppm_lo, ppm_hi, nBins + 1);   % ascending edges
binCentersAsc = 0.5 * (binEdgesAsc(1:end-1) + binEdgesAsc(2:end));

% ---------- Exclusion mask (ascending bin index based) ----------
excludeMask = false(1, nBins);
for r = 1:size(excludeRegs, 1)
    lo_e = min(excludeRegs(r,:));
    hi_e = max(excludeRegs(r,:));
    excludeMask = excludeMask | (binCentersAsc >= lo_e & binCentersAsc <= hi_e);
end

% ---------- Binning ----------
M_asc = zeros(N, nBins);
for k = 1:N
    d    = getItem(k);
    ppm  = d.spec.ppm(:);
    yraw = d.spec.data(:);
    if useReal
        y = real(yraw);
    else
        y = abs(yraw);
    end

    % extract only points within ppm range
    inRange = ppm >= ppm_lo & ppm <= ppm_hi;
    y_r   = y(inRange);
    ppm_r = ppm(inRange);
    if isempty(y_r)
        continue;
    end

    % bin assignment (discretize expects ascending edges)
    binIdx = discretize(ppm_r, binEdgesAsc);
    valid  = ~isnan(binIdx);
    if ~any(valid)
        continue;
    end
    subs = binIdx(valid);
    vals = y_r(valid);

    switch binMethod
        case 'sum'
            row = accumarray(subs, vals, [nBins 1], @sum,  0);
        case 'mean'
            row = accumarray(subs, vals, [nBins 1], @mean, 0);
        case 'max'
            row = accumarray(subs, vals, [nBins 1], @max,  0);
    end
    M_asc(k,:) = row';
end

% ---------- Zero-fill excluded regions ----------
M_asc(:, excludeMask) = 0;

% ---------- Normalisation ----------
switch normalize
    case 'pqn'
        M_asc = applyPQN(M_asc);
    case 'tsa'
        areas = sum(M_asc, 2);
        nz = areas ~= 0;
        M_asc(nz,:) = M_asc(nz,:) ./ areas(nz);
    case 'max'
        mx = max(M_asc, [], 2);
        nz = mx ~= 0;
        M_asc(nz,:) = M_asc(nz,:) ./ mx(nz);
    case 'none'
        % noop
end

% ---------- Convert to descending order (ADR-006 compliant) ----------
M_desc         = fliplr(M_asc);
binCentersDesc = fliplr(binCentersAsc);
binEdgesDesc   = fliplr(binEdgesAsc);

% ---------- Column names ----------
nDigits  = max(4, length(num2str(nBins)));
fmt      = sprintf('b%%0%dd', nDigits);
varNames = arrayfun(@(j) sprintf(fmt, j), 1:nBins, 'UniformOutput', false);

% ---------- Build table ----------
T = array2table(M_desc, 'VariableNames', varNames);

% VariableDescriptions: ppm=X.XXXX (bin centres)
T.Properties.VariableDescriptions = arrayfun(@(c) sprintf('ppm=%.4f', c), ...
    binCentersDesc, 'UniformOutput', false);

% UserData
T.Properties.UserData.bin_centers  = binCentersDesc;
T.Properties.UserData.bin_edges    = binEdgesDesc;
T.Properties.UserData.ppm_range    = [ppm_lo, ppm_hi];
T.Properties.UserData.bin_width    = actualBinWidth;
T.Properties.UserData.normalize    = normalize;
T.Properties.UserData.use_real     = useReal;

% ---------- Metadata columns ----------
if includeMeta
    vendors = cell(N,1);
    nuclei  = cell(N,1);
    sources = cell(N,1);
    for k = 1:N
        d = getItem(k);
        if isfield(d,'info') && isfield(d.info,'vendor')
            vendors{k} = d.info.vendor;
        else
            vendors{k} = 'Unknown';
        end
        if isfield(d,'params') && isfield(d.params,'nucleus')
            nuclei{k} = d.params.nucleus;
        else
            nuclei{k} = 'Unknown';
        end
        if isfield(d,'info') && isfield(d.info,'source_path')
            sources{k} = d.info.source_path;
        else
            sources{k} = '';
        end
    end
    T.Vendor  = categorical(vendors);
    T.Nucleus = categorical(nuclei);
    T.Source  = string(sources);
end

end  % buildFeatureMatrix

% ===== Local functions =====

function M_norm = applyPQN(M)
% applyPQN  Probabilistic Quotient Normalization
%
% Reference: Dieterle et al. (2006) Anal. Chem. 78:4281-4290
%
% Algorithm:
%   1. Reference spectrum = column-wise median over all samples
%   2. For each sample, compute median quotient f over bins where ref > threshold
%   3. Divide each sample by f
%
% For a single sample, returns identity transform.

if size(M, 1) <= 1
    M_norm = M;
    return;
end

ref    = median(M, 1);       % 1xB reference spectrum
thresh = 0.05 * max(ref(:)); % threshold for valid bins

M_norm = M;
for i = 1:size(M, 1)
    inRef = ref > thresh;
    if ~any(inRef)
        continue;
    end
    q = M(i, inRef) ./ ref(inRef);
    valid_q = q(~isinf(q) & ~isnan(q) & q > 0);
    if isempty(valid_q)
        continue;
    end
    f = median(valid_q);
    if ~isnan(f) && f > 0
        M_norm(i,:) = M(i,:) / f;
    end
end

end  % applyPQN
