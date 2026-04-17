%% S-11: PCA Multivariate Analysis (Bruker x10 samples)
%
% Scenario : Load 10 Bruker 1H metabolomics samples, build a spectral
%             feature matrix (binned ppm), run PCA, and visualize scores,
%             loadings, and overlay spectra.
%
% Typical dataset : Multiple Bruker TopSpin directories (numbered 1, 2, ..., N)
%                   all with the same experiment type (e.g. noesygppr1dQ).
%
% Expected PCA output (Xu et al. 10 metabolomics samples):
%   PC1 explains ~67%, PC2 ~31% (PC1+PC2+PC3 ≈ 99%)
%   Outlier samples (if present) appear away from the main cluster
%
% -- Set your data path here --------------------------------------------------
basePath  = "data/external/Xu et al. 1D NMR raw data";  % <-- EDIT: root folder
sampleIds = [1 2 3 4 5 6 7 8 9 10];                      % <-- EDIT: sub-dir names
% e.g.  basePath  = "C:/NMR/metabolomics_batch";
% e.g.  sampleIds = 1:20;  % process more samples
% -----------------------------------------------------------------------------

addpath(genpath("src"));

%% 1. Load and process all samples
nmrDataArray = [];
for i = 1:numel(sampleIds)
    dataPath = fullfile(basePath, string(sampleIds(i)));
    nd = nmr.io.loadBruker(dataPath);
    % NOTE: applyPreset('water_suppressed_1H') applies the recommended settings
    %   for noesygppr1dQ / presat / zgpr experiment types in one call:
    %   lb=0.3, autoPhase(abs, nStart=4, penalty=0.5), pickPeaks(excludeRegions=[4.2 5.2])
    nd = nmr.processing.applyPreset(nd, 'water_suppressed_1H');
    nmrDataArray = [nmrDataArray, nd]; %#ok<AGROW>
    nmr.util.log.progress(i, numel(sampleIds), 'Loading samples');
end

%% 2. Build feature matrix
% NOTE: buildFeatureMatrix returns a table (ADR-017).
%   BinWidth=0.04: 0.04 ppm bins (standard for 1H metabolomics fingerprinting).
%   ExcludeRegions=[4.2 5.2]: exclude residual water region from binning.
%   Normalize='pqn': Probabilistic Quotient Normalisation — removes dilution
%     differences while preserving metabolite profile shape.
%     Alternative: Normalize='none' (skip normalisation) or 'sum'.
T = nmr.ml.buildFeatureMatrix(nmrDataArray, ...
    'BinWidth', 0.04, ...
    'ExcludeRegions', [4.2 5.2], ...
    'Normalize', 'pqn');
ppmAxis = T.Properties.UserData.bin_centers;
fprintf('Feature matrix: %d samples x %d bins\n', height(T), numel(ppmAxis));

%% 3. Run PCA
pcaResult = nmr.ml.runPCA(T, 'NumComponents', 3);
fprintf('PC1: %.1f%%   PC2: %.1f%%   PC1+PC2+PC3: %.1f%%\n', ...
    pcaResult.explained(1), pcaResult.explained(2), sum(pcaResult.explained));

%% 4. Attach PCA result to each nmrData (optional — for downstream use)
% NOTE: attachMl requires a scalar variable intermediary due to MATLAB
%   struct-array direct-assignment limitations (S-11 known pattern).
for k = 1:numel(nmrDataArray)
    nd = nmrDataArray(k);
    nd = nmr.ml.attachMl(nd, struct('pca_score', pcaResult.score(k,:)));
    nmrDataArray(k).ml = nd.ml;
end

%% 5. Visualize
% Scree plot (variance explained per component)
nmr.visualization.plotPCA(pcaResult, 'Mode', 'scree');

% Score plot (PC1 vs PC2)
sampleLabels = arrayfun(@(x) sprintf('S%d', x), sampleIds, 'UniformOutput', false);
nmr.visualization.plotPCA(pcaResult, 'Mode', 'scores', 'Labels', sampleLabels);

% Loadings plot (PC1 chemical shift contribution)
nmr.visualization.plotPCA(pcaResult, 'Mode', 'loadings', 'Component', 1);

% Overlay spectra (all samples)
% NOTE: NormExclude=[4.2 5.2] excludes water from the 99-percentile normalization.
%   YLimFraction=0.5 clips the y-axis to 50% of the 99th percentile — reveals
%   metabolite peaks that would otherwise be hidden by noise/water scaling.
nmr.visualization.overlaySpectra(nmrDataArray, ...
    'Normalize', true, 'NormExclude', [4.2 5.2], 'YLimFraction', 0.5);

%% 6. Export
runDir = nmr.pipeline.makeRunDir('Prefix', 'S11_pca_10samples');
save(fullfile(runDir, 'pcaResult.mat'), 'pcaResult');
save(fullfile(runDir, 'featureMatrix.mat'), 'T', 'ppmAxis');
nmr.visualization.exportFigure(gcf, fullfile(runDir, 'spectra_overlay.png'), 'Dpi', 300);
fprintf('[S-11] Results saved to: %s\n', runDir);

%% Verification checklist (manual)
%  [ ] All samples loaded without ERROR
%  [ ] Feature matrix: N rows x ~500 bins (for 20 ppm range, BinWidth=0.04)
%  [ ] PCA scree plot: PC1 > 50%, PC1+PC2 > 90% for well-behaved metabolomics
%  [ ] Score plot: no obvious clustering artifacts at (0,0)
%  [ ] Loadings PC1: dominant features at chemically meaningful ppm
%  [ ] Overlay: all spectra visible with consistent y-scale (water region excluded)
%  [ ] pcaResult.mat and featureMatrix.mat saved in runDir
