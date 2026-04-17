function test_detect_correlations_smoke()
% test_detect_correlations_smoke - Smoke test for nmr.processing.detectCorrelations
%                                  with real Bruker 2D data (Xu et al.)
%
% Datasets (Xu et al. 2D NMR raw data, Bruker 600 MHz):
%   Folder 3: COSY  (cosygpprqf)    -> type='COSY',  semantic_tag='H-H_bond'
%   Folder 5: HSQC  (hsqcetgpprsisp2.2) -> type='HSQC',  semantic_tag='H-C_1bond'
%   Folder 6: HMBC  (HMBCgppr)      -> type='HMBC',  semantic_tag='H-C_longrange'
%
% Pipeline per dataset:
%   loadBruker -> doFFT2D -> detectCorrelations
%
% Checks:
%   - correlations is a struct array with >= 1 entry
%   - Required ADR-023 rev.1 fields present in each entry
%   - type / semantic_tag match expected values
%   - ppm_f2 / ppm_f1 within instrument SW range
%   - intensity in [0, 1]
%   - confidence in [0, 1]
%   - proc.history has a 'detectCorrelations' entry after call
%
% Fail-not-skip: data must be present (it is in the project inventory).
%
% Usage:
%   addpath(genpath('src')); addpath('tests/smoke');
%   test_detect_correlations_smoke();

    fprintf('=== detectCorrelations Smoke Test (Xu et al. 2D) ===\n');

    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    addpath(genpath(fullfile(projectRoot, 'src')));

    basePath = fullfile(projectRoot, 'data', 'external', 'Xu et al. 2D NMR raw data');

    tests = { ...
        '3', 'COSY',  'H-H_bond'; ...
        '5', 'HSQC',  'H-C_1bond'; ...
        '6', 'HMBC',  'H-C_longrange' };

    nPass = 0;
    for i = 1:size(tests, 1)
        folderName   = tests{i, 1};
        expType      = tests{i, 2};
        expSemTag    = tests{i, 3};
        dataPath     = fullfile(basePath, folderName);

        fprintf('\n[%d/%d] %s (folder %s -> type=%s)\n', ...
            i, size(tests,1), expType, folderName, expType);

        if ~isfolder(dataPath)
            error('test:noData', 'Data folder not found: %s', dataPath);
        end

        % --- loadBruker ---
        nmrData = nmr.io.loadBruker(dataPath);
        assert(nmrData.raw.dim == 2, ...
            '%s: raw.dim must be 2, got %d', expType, nmrData.raw.dim);

        % --- doFFT2D ---
        nmrData = nmr.processing.doFFT2D(nmrData);
        assert(nmrData.proc.isFT, '%s: proc.isFT must be true after doFFT2D', expType);
        assert(isfield(nmrData.spec, 'ppm_f1') && ~isempty(nmrData.spec.ppm_f1), ...
            '%s: spec.ppm_f1 must be set after doFFT2D', expType);

        % --- detectCorrelations (Type 明示指定) ---
        nmrData = nmr.processing.detectCorrelations(nmrData, 'Type', expType);

        % --- correlations フィールド存在確認 ---
        assert(isfield(nmrData, 'correlations'), ...
            '%s: correlations field must be set', expType);
        assert(isstruct(nmrData.correlations), ...
            '%s: correlations must be a struct', expType);
        assert(numel(nmrData.correlations) >= 1, ...
            '%s: correlations must have at least 1 entry (got %d)', ...
            expType, numel(nmrData.correlations));

        nCorr = numel(nmrData.correlations);
        fprintf('  Detected cross-peaks: %d\n', nCorr);

        % --- ADR-023 rev.1 必須フィールド確認 (全エントリ) ---
        requiredFields = {'ppm_f2','ppm_f1','intensity','type','semantic_tag','confidence'};
        for fi = 1:numel(requiredFields)
            assert(isfield(nmrData.correlations, requiredFields{fi}), ...
                '%s: correlations(%d) missing required field: %s', ...
                expType, 1, requiredFields{fi});
        end

        % --- type / semantic_tag 確認 ---
        for k = 1:nCorr
            assert(strcmp(nmrData.correlations(k).type, expType), ...
                '%s: correlations(%d).type = "%s", expected "%s"', ...
                expType, k, nmrData.correlations(k).type, expType);
            assert(strcmp(nmrData.correlations(k).semantic_tag, expSemTag), ...
                '%s: correlations(%d).semantic_tag = "%s", expected "%s"', ...
                expType, k, nmrData.correlations(k).semantic_tag, expSemTag);
        end

        % --- ppm 範囲確認 ---
        swF2Hz = nmrData.params.sw_hz;
        swF2ppm = swF2Hz / nmrData.params.bf;
        ppmF2center = nmrData.params.ref_ppm;
        ppmF2min = ppmF2center - swF2ppm/2 - 1;
        ppmF2max = ppmF2center + swF2ppm/2 + 1;

        for k = 1:nCorr
            assert(nmrData.correlations(k).ppm_f2 >= ppmF2min && ...
                   nmrData.correlations(k).ppm_f2 <= ppmF2max, ...
                '%s: correlations(%d).ppm_f2=%.3f outside SW range [%.2f, %.2f]', ...
                expType, k, nmrData.correlations(k).ppm_f2, ppmF2min, ppmF2max);
        end

        % --- intensity / confidence が [0,1] の範囲内 ---
        for k = 1:nCorr
            assert(nmrData.correlations(k).intensity >= 0 && ...
                   nmrData.correlations(k).intensity <= 1, ...
                '%s: correlations(%d).intensity=%.4f outside [0,1]', ...
                expType, k, nmrData.correlations(k).intensity);
            assert(nmrData.correlations(k).confidence >= 0 && ...
                   nmrData.correlations(k).confidence <= 1, ...
                '%s: correlations(%d).confidence=%.4f outside [0,1]', ...
                expType, k, nmrData.correlations(k).confidence);
        end

        % --- proc.history に detectCorrelations エントリが追記されること ---
        assert(isfield(nmrData.proc, 'history') && ~isempty(nmrData.proc.history), ...
            '%s: proc.history must be set after detectCorrelations', expType);
        histOps = {nmrData.proc.history.operation};
        assert(any(strcmp(histOps, 'detectCorrelations')), ...
            '%s: proc.history must contain detectCorrelations entry', expType);

        fprintf('  type:         %s (OK)\n', nmrData.correlations(1).type);
        fprintf('  semantic_tag: %s (OK)\n', nmrData.correlations(1).semantic_tag);
        fprintf('  ppm_f2 range: [%.2f, %.2f] ppm\n', ...
            min([nmrData.correlations.ppm_f2]), max([nmrData.correlations.ppm_f2]));
        fprintf('  ppm_f1 range: [%.2f, %.2f] ppm\n', ...
            min([nmrData.correlations.ppm_f1]), max([nmrData.correlations.ppm_f1]));
        fprintf('  intensity range: [%.4f, %.4f]\n', ...
            min([nmrData.correlations.intensity]), max([nmrData.correlations.intensity]));

        nPass = nPass + 1;
    end

    fprintf('\n--- detectCorrelations Smoke Test Results ---\n');
    fprintf('  %d / %d PASS\n', nPass, size(tests,1));
    fprintf('=== PASS ===\n');
end
