function result = runPCA(T, varargin)
% nmr.ml.runPCA  Apply Principal Component Analysis (PCA) to an NMR spectrum table
%
%   result = nmr.ml.runPCA(T)
%   result = nmr.ml.runPCA(T, Name, Value)
%
% Preconditions:
%   T is the output table from nmr.ml.buildFeatureMatrix or nmr.ml.toTable.
%   Feature columns are those starting with 'b' or 'f' followed by a digit (e.g. b0001, f0001).
%   Toolbox required: Statistics and Machine Learning Toolbox (pca function)
%
% Arguments:
%   T : table - output of buildFeatureMatrix / toTable
%
% Name-Value options (ADR-018):
%   'NumComponents'  integer >= 1
%                    Number of components to retain. Default: min(N-1, nFeatures)
%   'Scale'          'center' (default) | 'auto' | 'none'
%                    center : mean-centring only
%                    auto   : mean-centring + unit-variance scaling (autoscale)
%                    none   : no preprocessing
%   'Algorithm'      'svd' (default) | 'eig'
%
% Output result : struct (ADR-018)
%   .score        : N x nComp score matrix
%   .coeff        : nFeatures x nComp loading matrix
%   .latent       : nComp x 1 eigenvalues
%   .explained    : nComp x 1 variance explained per component (%)
%   .cum_explained: nComp x 1 cumulative variance explained (%)
%   .mu           : 1 x nFeatures mean vector (centring parameter)
%   .sigma        : 1 x nFeatures std-dev vector (Scale='auto' only; otherwise [])
%   .ppm          : 1 x nFeatures ppm grid (from UserData)
%   .nComp        : number of retained components
%   .N            : number of samples
%   .nFeatures    : number of features
%   .scale        : scaling method applied
%
% Examples:
%   T = nmr.ml.buildFeatureMatrix([d1, d2, d3, d4, d5]);
%   result = nmr.ml.runPCA(T);
%   scatter(result.score(:,1), result.score(:,2));
%   xlabel(sprintf('PC1 (%.1f%%)', result.explained(1)));
%   ylabel(sprintf('PC2 (%.1f%%)', result.explained(2)));
%
%   % autoscale + retain first 3 components only
%   result = nmr.ml.runPCA(T, 'NumComponents', 3, 'Scale', 'auto');
%
% See also: nmr.ml.runPLSDA, nmr.ml.toTable, nmr.ml.buildFeatureMatrix,
%           nmr.ml.attachMl

    % --- Argument parser ---
    p = inputParser;
    p.FunctionName = 'nmr.ml.runPCA';
    addRequired(p,  'T');
    addParameter(p, 'NumComponents', [], ...
        @(x) isnumeric(x) && isscalar(x) && x == floor(x) && x >= 1);
    addParameter(p, 'Scale',     'center', ...
        @(x) (ischar(x) || isstring(x)) && ismember(lower(char(x)), {'center','auto','none'}));
    addParameter(p, 'Algorithm', 'svd', ...
        @(x) (ischar(x) || isstring(x)) && ismember(lower(char(x)), {'svd','eig'}));
    parse(p, T, varargin{:});
    opt = p.Results;

    scale = lower(opt.Scale);
    alg   = lower(opt.Algorithm);

    % --- Extract feature matrix + ppm ---
    [M, ppm_vals] = i_extractFeatureMatrix(T);
    [N, nFeat] = size(M);

    if N < 2
        error('nmr:ml:runPCA:tooFewSamples', ...
              'PCA requires at least 2 samples (N=%d).', N);
    end

    % --- Determine max number of components ---
    nCompMax = min(N - 1, nFeat);
    if isempty(opt.NumComponents)
        nComp = nCompMax;
    else
        nComp = min(floor(opt.NumComponents), nCompMax);
    end

    % --- Scaling + pca call ---
    mu_out    = zeros(1, nFeat);
    sigma_out = [];

    switch scale
        case 'center'
            % delegate mean-centring to pca via 'Centered', true (default)
            [coeff, score, latent, ~, explained, mu_out] = pca(M, ...
                'NumComponents', nComp, 'Algorithm', alg);

        case 'auto'
            % manual autoscale, then pass to pca with 'Centered', false
            mu_out    = mean(M, 1);
            sigma_out = std(M, 0, 1);
            sigma_out(sigma_out == 0) = 1;   % protect zero-variance columns
            Xs = (M - mu_out) ./ sigma_out;
            [coeff, score, latent, ~, explained] = pca(Xs, ...
                'NumComponents', nComp, 'Algorithm', alg, 'Centered', false);

        case 'none'
            [coeff, score, latent, ~, explained] = pca(M, ...
                'NumComponents', nComp, 'Algorithm', alg, 'Centered', false);
    end

    % --- Assemble result ---
    nCompActual          = size(score, 2);   % may be < requested (Economy SVD)
    result.score         = score;
    result.coeff         = coeff;
    result.latent        = latent;
    result.explained     = explained(1:nCompActual);    % trim to retained components
    result.cum_explained = cumsum(explained(1:nCompActual));
    result.mu            = mu_out;
    result.sigma         = sigma_out;
    result.ppm           = ppm_vals;
    result.nComp         = nCompActual;
    result.N             = N;
    result.nFeatures     = nFeat;
    result.scale         = scale;
end

% =========================================================
%  Local functions
% =========================================================

function [M, ppm_vals] = i_extractFeatureMatrix(T)
% Detect feature columns (b%04d / f%04d) and return double matrix + ppm vector
    if ~istable(T)
        error('nmr:ml:runPCA:invalidInput', ...
              'T must be a table. Pass the output of buildFeatureMatrix/toTable.');
    end

    varNames = T.Properties.VariableNames;
    isFeat   = ~cellfun(@isempty, regexp(varNames, '^[bf]\d', 'once'));

    if sum(isFeat) == 0
        error('nmr:ml:runPCA:noFeatureCols', ...
              'No feature columns (b/f + digit prefix) found in T.');
    end

    M = table2array(T(:, isFeat));

    % ppm: UserData.bin_centers > UserData.ppm_grid > VariableDescriptions
    ppm_vals = [];
    ud       = T.Properties.UserData;
    if ~isempty(ud) && isstruct(ud)
        if isfield(ud, 'bin_centers')
            ppm_vals = ud.bin_centers(:)';
        elseif isfield(ud, 'ppm_grid')
            ppm_vals = ud.ppm_grid(:)';
        end
    end

    if isempty(ppm_vals)
        desc     = T.Properties.VariableDescriptions;
        featDesc = desc(isFeat);
        ppm_vals = nan(1, sum(isFeat));
        for k = 1:numel(featDesc)
            v = sscanf(featDesc{k}, 'ppm=%f');
            if ~isempty(v)
                ppm_vals(k) = v;
            end
        end
    end
end
