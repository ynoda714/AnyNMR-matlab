function nmrData = attachMl(nmrData, mlData)
% nmr.ml.attachMl  Attach ML analysis results to nmrData.ml (ADR-020)
%
%   nmrData = nmr.ml.attachMl(nmrData, mlData)
%
% Helper function to store results from pure functions
% (toTable / buildFeatureMatrix / runPCA / runPLSDA) into nmrData.ml.
% Existing fields are overwritten (merged). nmrData.ml.timestamp is always updated.
%
% Arguments:
%   nmrData  : nmrData struct
%   mlData   : struct - ML-related data to store. Supported fields (all optional):
%                .label       char / string / categorical - group label
%                .features    struct - feature information
%                  .row       double vector - feature vector (nFeats x 1 or 1 x nFeats)
%                  .ppm       double vector - ppm axis (descending)
%                  .method    char - 'interpolation' or 'binning'
%                  .options   struct - preprocessing options
%                  .timestamp char - feature extraction datetime
%                .pca_score   numeric vector - PCA scores (1 x nComp)
%                .plsda_score numeric vector - PLS-DA scores (1 x nComp)
%                .pred_class  char / string / categorical - predicted class
%
% Output:
%   nmrData.ml is updated with the specified fields.
%   nmrData.ml.timestamp is always set to the current time.
%
% Examples:
%   % Set a group label
%   nmrData = nmr.ml.attachMl(nmrData, struct('label', 'GroupA'));
%
%   % Set PCA scores (copy the relevant row from runPCA result)
%   pcaResult = nmr.ml.runPCA(T);
%   nmrData = nmr.ml.attachMl(nmrData, struct('pca_score', pcaResult.score(k,:)));
%
%   % Set multiple fields at once
%   mlData.label = 'Control';
%   mlData.pca_score = pcaResult.score(k,:);
%   nmrData = nmr.ml.attachMl(nmrData, mlData);
%
% See also: nmr.relax.attachRelax, ADR-020

    % --- Input validation ---
    if ~isstruct(nmrData)
        error('nmr:ml:attachMl:invalidInput', ...
              'nmrData must be a struct.');
    end
    if ~isstruct(mlData)
        error('nmr:ml:attachMl:invalidMlData', ...
              'mlData must be a struct.');
    end

    % --- .label ---
    if isfield(mlData, 'label')
        lab = mlData.label;
        if ischar(lab) || isstring(lab)
            nmrData.ml.label = categorical({char(lab)});
        elseif iscategorical(lab)
            nmrData.ml.label = lab;
        else
            error('nmr:ml:attachMl:invalidLabel', ...
                  'label must be char, string, or categorical.');
        end
    end

    % --- .features ---
    if isfield(mlData, 'features')
        if ~isstruct(mlData.features)
            error('nmr:ml:attachMl:invalidFeatures', ...
                  'features must be a struct.');
        end
        nmrData.ml.features = mlData.features;
    end

    % --- .pca_score ---
    if isfield(mlData, 'pca_score')
        if ~isnumeric(mlData.pca_score)
            error('nmr:ml:attachMl:invalidPcaScore', ...
                  'pca_score must be a numeric vector.');
        end
        nmrData.ml.pca_score = mlData.pca_score(:)';  % row vector (1 x nComp)
    end

    % --- .plsda_score ---
    if isfield(mlData, 'plsda_score')
        if ~isnumeric(mlData.plsda_score)
            error('nmr:ml:attachMl:invalidPlsdaScore', ...
                  'plsda_score must be a numeric vector.');
        end
        nmrData.ml.plsda_score = mlData.plsda_score(:)';  % normalize to row vector
    end

    % --- .pred_class ---
    if isfield(mlData, 'pred_class')
        pc = mlData.pred_class;
        if ischar(pc) || isstring(pc)
            nmrData.ml.pred_class = categorical({char(pc)});
        elseif iscategorical(pc)
            nmrData.ml.pred_class = pc;
        else
            error('nmr:ml:attachMl:invalidPredClass', ...
                  'pred_class must be char, string, or categorical.');
        end
    end

    % --- always update timestamp ---
    nmrData.ml.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS');  %#ok<TNOW1,DATST>

end
