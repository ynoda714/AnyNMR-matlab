function result = runPLSDA(T, labels, varargin)
% nmr.ml.runPLSDA  Apply PLS-DA (PLS Discriminant Analysis) to an NMR spectrum table
%
%   result = nmr.ml.runPLSDA(T, labels)
%   result = nmr.ml.runPLSDA(T, labels, Name, Value)
%
% PLS-DA implementation using MATLAB plsregress with dummy-variable expansion (ADR-018).
% Each class is expanded into a 0/1 dummy column; multivariate regression via plsregress.
%
% Prerequisites:
%   T must be the output table from nmr.ml.buildFeatureMatrix or nmr.ml.toTable.
%   Toolbox: Statistics and Machine Learning Toolbox (plsregress, cvpartition)
%
% Arguments:
%   T      : table  - output of buildFeatureMatrix / toTable
%   labels : N x 1 - class labels. Accepts categorical / string / cell of char / numeric.
%
% Name-Value options (ADR-018):
%   'NumComponents'  integer >= 1
%                    number of latent variables. Default: min(N-1, nFeat, 10)
%   'Scale'          'center' (default) | 'auto' | 'none'
%                    center : mean-centering only
%                    auto   : mean-centering + unit-variance scaling (autoscale)
%                    none   : no preprocessing
%   'CVFolds'        0 (default) or a number >= 2 (rounded to an integer)
%                    0   : no CV
%                    k>=2: run stratified k-fold CV and store result in result.cv
%
% Output result : struct (ADR-018)
%   .XScores   : N x nComp X scores matrix
%   .XLoadings : nFeat x nComp X loadings matrix
%   .XWeights  : nFeat x nComp X weights matrix (NIPALS W)
%   .YScores   : N x nComp Y scores matrix
%   .YLoadings : nClasses x nComp Y loadings matrix
%   .Bpls      : (nFeat+1) x nClasses regression coefficients (with intercept)
%   .VIP       : nFeat x 1 Variable Importance in Projection scores
%   .explained : struct
%                  .X : 1 x nComp X variance explained (%)
%                  .Y : 1 x nComp Y variance explained (%)
%   .classes   : sorted unique class labels (categorical)
%   .nComp     : number of latent variables
%   .N         : number of samples
%   .nFeatures : number of features
%   .nClasses  : number of classes
%   .scale     : scaling method applied
%   .mu        : 1 x nFeat mean vector
%   .sigma     : 1 x nFeat std vector (when Scale='auto'; else [])
%   .ppm       : 1 x nFeat ppm grid
%   (added when CVFolds >= 2)
%   .cv.confusion : nClasses x nClasses confusion matrix (rows=true, cols=predicted)
%   .cv.accuracy  : double 0-1 - overall classification accuracy
%   .cv.folds     : number of folds used
%
% Examples:
%   T = nmr.ml.buildFeatureMatrix([d1,d2,d3,d4,d5,d6]);
%   labels = categorical({'A','A','A','B','B','B'});
%   result = nmr.ml.runPLSDA(T, labels);
%
%   % Variables with VIP > 1.0 are important for discrimination
%   importantPpm = result.ppm(result.VIP > 1.0);
%
%   % Check accuracy with 5-fold CV
%   result = nmr.ml.runPLSDA(T, labels, 'CVFolds', 5);
%   fprintf('CV accuracy: %.1f%%\n', result.cv.accuracy * 100);
%
% See also: nmr.ml.runPCA, nmr.ml.toTable, nmr.ml.buildFeatureMatrix,
%           nmr.ml.attachMl

    % --- Argument parser ---
    p = inputParser;
    p.FunctionName = 'nmr.ml.runPLSDA';
    addRequired(p,  'T');
    addRequired(p,  'labels');
    addParameter(p, 'NumComponents', [], ...
        @(x) isnumeric(x) && isscalar(x) && x == floor(x) && x >= 1);
    addParameter(p, 'Scale',    'center', ...
        @(x) (ischar(x) || isstring(x)) && ismember(lower(char(x)), {'center','auto','none'}));
    addParameter(p, 'CVFolds',  0, ...
        @(x) isnumeric(x) && isscalar(x) && (x == 0 || x >= 2));
    parse(p, T, labels, varargin{:});
    opt = p.Results;

    scale   = lower(opt.Scale);
    cvFolds = round(opt.CVFolds);

    % --- Feature matrix + ppm extraction ---
    [M, ppm_vals] = i_extractFeatureMatrix(T);
    [N, nFeat] = size(M);

    % --- Label normalization ---
    labCat  = i_toCategorial(labels);
    classes = categories(labCat);   % sorted unique
    nClasses = numel(classes);

    if numel(labCat) ~= N
        error('nmr:ml:runPLSDA:labelMismatch', ...
              'Length of labels (%d) does not match the number of rows in T (%d).', numel(labCat), N);
    end
    if nClasses < 2
        error('nmr:ml:runPLSDA:tooFewClasses', ...
              'PLS-DA requires at least 2 classes (got %d).', nClasses);
    end
    if N < nClasses + 1
        error('nmr:ml:runPLSDA:tooFewSamples', ...
              'Number of samples (%d) is less than nClasses+1 (%d).', N, nClasses + 1);
    end

    % --- Max components ---
    nCompMax = min([N - 1, nFeat, 10]);
    if isempty(opt.NumComponents)
        nComp = nCompMax;
    else
        nComp = min(floor(opt.NumComponents), nCompMax);
    end

    % --- Scaling ---
    [Xs, mu_out, sigma_out] = i_scale(M, scale);

    % --- Dummy Y ---
    Y = i_dummyEncode(labCat, classes);   % N x nClasses

    % --- plsregress ---
    [XL, YL, XS, YS, BETA, PCTVAR, ~, stats] = plsregress(Xs, Y, nComp);

    % --- VIP ---
    vip = i_calcVIP(stats.W, YS);

    % --- Assemble result struct ---
    result.XScores   = XS;
    result.XLoadings = XL;
    result.XWeights  = stats.W;
    result.YScores   = YS;
    result.YLoadings = YL;
    result.Bpls      = BETA;
    result.VIP       = vip;
    result.explained.X = PCTVAR(1, :) * 100;   % 1 x nComp (%)
    result.explained.Y = PCTVAR(2, :) * 100;
    result.classes   = categorical(classes);
    result.nComp     = nComp;
    result.N         = N;
    result.nFeatures = nFeat;
    result.nClasses  = nClasses;
    result.scale     = scale;
    result.mu        = mu_out;
    result.sigma     = sigma_out;
    result.ppm       = ppm_vals;

    % --- k-fold CV ---
    if cvFolds >= 2
        result.cv = i_crossValidate(M, labCat, classes, nComp, scale, cvFolds);
    end
end

% =========================================================
%  Local functions
% =========================================================

function [M, ppm_vals] = i_extractFeatureMatrix(T)
% Detect feature columns (b%04d / f%04d) and return double matrix and ppm vector
    if ~istable(T)
        error('nmr:ml:runPLSDA:invalidInput', ...
              'T must be a table. Pass the output of buildFeatureMatrix/toTable.');
    end

    varNames = T.Properties.VariableNames;
    isFeat   = ~cellfun(@isempty, regexp(varNames, '^[bf]\d', 'once'));

    if sum(isFeat) == 0
        error('nmr:ml:runPLSDA:noFeatureCols', ...
              'No feature columns (starting with b/f + digits) found in T.');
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

function labCat = i_toCategorial(labels)
% Convert labels to categorical (accepts categorical / string / cell / numeric)
    if iscategorical(labels)
        labCat = labels(:);
    elseif isstring(labels)
        labCat = categorical(labels(:));
    elseif iscell(labels)
        labCat = categorical(labels(:));
    elseif isnumeric(labels)
        labCat = categorical(labels(:));
    else
        error('nmr:ml:runPLSDA:invalidLabels', ...
              'labels must be categorical, string, cell, or numeric.');
    end
end

function [Xs, mu_out, sigma_out] = i_scale(M, scale)
% Scaling. Also returns scaling parameters.
    [~, nFeat] = size(M);
    switch scale
        case 'center'
            mu_out    = mean(M, 1);
            sigma_out = [];
            Xs        = M - mu_out;
        case 'auto'
            mu_out    = mean(M, 1);
            sigma_out = std(M, 0, 1);
            sigma_out(sigma_out == 0) = 1;   % protect zero-variance columns
            Xs        = (M - mu_out) ./ sigma_out;
        case 'none'
            mu_out    = zeros(1, nFeat);
            sigma_out = [];
            Xs        = M;
    end
end

function [Xs] = i_applyScale(M, mu_out, sigma_out, scale)
% Apply pre-computed scaling parameters (for test sets within CV folds)
    switch scale
        case 'center'
            Xs = M - mu_out;
        case 'auto'
            Xs = (M - mu_out) ./ sigma_out;
        case 'none'
            Xs = M;
    end
end

function Y = i_dummyEncode(labCat, classes)
% Convert categorical labels to a 0/1 dummy matrix (N x nClasses)
    N = numel(labCat);
    nClasses = numel(classes);
    Y = zeros(N, nClasses);
    for k = 1:nClasses
        Y(:, k) = double(labCat == classes{k});
    end
end

function vip = i_calcVIP(W, YS)
% Variable Importance in Projection (Galindo-Prieto 2014)
%   W  : nFeat x nComp  X weights (from plsregress stats.W)
%   YS : N x nComp      Y scores
%   vip: nFeat x 1      VIP scores
    [nFeat, nComp] = size(W);
    SSy     = sum(YS .^ 2, 1);              % 1 x nComp  SS of Y scores
    W_norm  = W ./ vecnorm(W, 2, 1);        % column-norm normalised: nFeat x nComp
    vip     = sqrt(nFeat * (W_norm .^ 2 * SSy') / sum(SSy));   % nFeat x 1
end

function cv_result = i_crossValidate(M, labCat, classes, nComp, scale, cvFolds)
% Stratified k-fold CV. Scaling statistics are computed from the training set per fold (prevents data leakage).
    nClasses   = numel(classes);
    confusion  = zeros(nClasses, nClasses);

    c = cvpartition(labCat, 'KFold', cvFolds);   % stratified sampling

    for fold = 1:cvFolds
        trIdx = training(c, fold);
        teIdx = test(c, fold);

        M_tr  = M(trIdx, :);
        M_te  = M(teIdx, :);
        lab_tr = labCat(trIdx);
        lab_te = labCat(teIdx);

        % in-fold scaling
        [Xs_tr, mu_tr, sig_tr] = i_scale(M_tr, scale);
        Xs_te  = i_applyScale(M_te, mu_tr, sig_tr, scale);

        % dummy Y
        Y_tr = i_dummyEncode(lab_tr, classes);

        % PLS (clamp nComp safely to the number of in-fold samples)
        nCompFold = min(nComp, size(Xs_tr, 1) - 1);
        [~, ~, ~, ~, beta] = plsregress(Xs_tr, Y_tr, nCompFold);

        % prediction
        Y_hat    = [ones(sum(teIdx), 1), Xs_te] * beta;   % N_te x nClasses
        [~, predIdx] = max(Y_hat, [], 2);

        % accumulate into confusion matrix
        for i = 1:sum(teIdx)
            trueIdx = find(lab_te(i) == categorical(classes));
            if ~isempty(trueIdx)
                confusion(trueIdx, predIdx(i)) = confusion(trueIdx, predIdx(i)) + 1;
            end
        end
    end

    cv_result.confusion = confusion;
    cv_result.accuracy  = trace(confusion) / sum(confusion(:));
    cv_result.folds     = cvFolds;
end
