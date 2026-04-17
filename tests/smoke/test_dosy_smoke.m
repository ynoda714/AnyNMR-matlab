function test_dosy_smoke()
% test_dosy_smoke - Smoke test for DOSY end-to-end pipeline with real data
%
% Tests the full DOSY pipeline for both Bruker and Varian datasets:
%   load -> doFFT -> computeDosyB -> fitDOSY -> attachDosy -> plotDOSY
%
% Requires real data (registered in data_inventory.md):
%   data/dosy/DOSY_B001/  - Bruker DOSY (D-Fructose/propan-1-ol in D2O, 500 MHz)
%   data/dosy/DOSY_V001/  - Varian DOSY (500 MHz)
%
% Usage:
%   addpath(genpath('src')); addpath('tests/smoke');
%   test_dosy_smoke();

    fprintf('=== DOSY Smoke Test ===\n');
    test_bruker_dosy();
    test_varian_dosy();
    fprintf('=== PASS ===\n');
end

% ======================================================================
%  Bruker DOSY (DOSY_B001)
% ======================================================================
function test_bruker_dosy()
    fprintf('\n--- Bruker DOSY (DOSY_B001) ---\n');

    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    dataPath = fullfile(projectRoot, 'data', 'dosy', 'DOSY_B001');

    if ~isfolder(dataPath)
        error('test:noData', ...   % fail-not-skip: data is in inventory, must be present
            'Bruker DOSY smoke test data not found: %s\nCopy or register DOSY_B001 dataset.', ...
            dataPath);
    end

    % --- Load ---
    nmrData = nmr.io.loadBruker(dataPath);

    % Basic structure
    assert(strcmp(nmrData.info.vendor, 'Bruker'), 'Vendor should be Bruker');
    assert(nmrData.params.bf > 499 && nmrData.params.bf < 501, ...
        'BF1 should be ~500 MHz, got %.4f', nmrData.params.bf);
    assert(strcmp(nmrData.params.nucleus, '1H'), ...
        'Nucleus should be 1H, got %s', nmrData.params.nucleus);

    % DOSY-specific: grad must be set (difflist detected)
    assert(isfield(nmrData.raw, 'grad'), 'raw.grad field must exist');
    assert(~isempty(nmrData.raw.grad), 'raw.grad must not be empty');
    nGrad = numel(nmrData.raw.grad);
    assert(nGrad == 10, ...
        'DOSY_B001 should have 10 gradient steps (difflist has 10 lines), got %d', nGrad);
    assert(all(nmrData.raw.grad > 0), 'All gradient values must be positive');
    assert(nmrData.raw.grad(end) > nmrData.raw.grad(1), ...
        'Gradient values must be ascending (increasing gradient strength)');

    % DOSY params
    assert(isfield(nmrData.params, 'dosy_delta') && nmrData.params.dosy_delta > 0, ...
        'dosy_delta should be positive, got %g', nmrData.params.dosy_delta);
    assert(isfield(nmrData.params, 'dosy_Delta') && nmrData.params.dosy_Delta > 0, ...
        'dosy_Delta should be positive, got %g', nmrData.params.dosy_Delta);
    % P[30]=1600 us -> 0.0016 s; D[20]=0.17 s
    assert(abs(nmrData.params.dosy_delta - 0.0016) < 1e-6, ...
        'dosy_delta should be ~0.0016 s (P[30]=1600 us), got %.6f', nmrData.params.dosy_delta);
    assert(abs(nmrData.params.dosy_Delta - 0.17) < 1e-6, ...
        'dosy_Delta should be ~0.17 s (D[20]), got %.6f', nmrData.params.dosy_Delta);

    % FID shape: 2D DOSY (nF2 x nGrad)
    assert(size(nmrData.raw.fid, 2) == nGrad, ...
        'raw.fid should have %d columns (nGrad), got %d', nGrad, size(nmrData.raw.fid, 2));
    assert(~isreal(nmrData.raw.fid), 'raw.fid should be complex');

    % --- FFT (each gradient column independently) ---
    nmrData = nmr.processing.doFFT(nmrData);
    assert(nmrData.proc.isFT, 'proc.isFT should be true after FFT');
    assert(size(nmrData.spec.data, 2) == nGrad, ...
        'spec.data should have %d columns after FFT, got %d', nGrad, size(nmrData.spec.data, 2));
    assert(~isreal(nmrData.spec.data), 'spec.data should be complex');

    % --- Compute b-values ---
    bValues = nmr.relax.computeDosyB(nmrData);
    assert(isvector(bValues) && numel(bValues) == nGrad, ...
        'bValues should be a vector of length %d, got %d', nGrad, numel(bValues));
    assert(all(bValues >= 0), 'All bValues must be non-negative');
    assert(bValues(end) > bValues(1), ...
        'b-values should be increasing with gradient strength');

    % --- Fit DOSY ---
    specReal = real(nmrData.spec.data);   % (nPts x nGrad) real
    result = nmr.relax.fitDOSY(bValues, specReal, 'MinSNR', 3);

    assert(isstruct(result), 'fitDOSY should return a struct');
    assert(isfield(result, 'D'), 'result should have field D');
    assert(isfield(result, 'signalMask'), 'result should have signalMask');
    assert(isfield(result, 'converged'),  'result should have converged');
    assert(numel(result.D) == size(specReal, 1), ...
        'result.D length should match nPts=%d, got %d', size(specReal,1), numel(result.D));

    nFitted    = sum(result.signalMask);
    nConverged = sum(result.converged);
    assert(nFitted > 0, ...
        'At least one spectral point should pass the SNR threshold for fitting');
    assert(nConverged > 0, ...
        'At least one point should converge in Bruker DOSY (real molecule data)');

    % Physical sanity: converged D values must be finite, non-negative, and within
    % the algorithm search range (~1e-7 m^2/s upper limit, 1e-3 * bScale = 1e-13 effective min).
    % Note: fitDOSY sets Upper=[0,1e3] for [I0,Ds] with bScale=1e-10, so D_max ≈ 1e-7 m^2/s.
    % Due to IEEE-754 multiplication (1e3 * 1e-10 may slightly exceed 1e-7), use 2e-7 ceiling.
    DConverged = result.D(result.converged);
    assert(all(isfinite(DConverged)), 'All converged D values must be finite');
    assert(all(DConverged >= 0), 'All converged D values must be non-negative');
    assert(all(DConverged < 2e-7), ...
        'Converged D values must be < 2e-7 m^2/s (10x algorithm upper bound); max=%.3e', ...
        max(DConverged));
    DMedian = median(DConverged);
    assert(DMedian > 1e-11, ...
        'Median D should be > 1e-11 m^2/s (real molecules, not all-zero noise); got %.3e', DMedian);

    % --- Attach DOSY result ---
    nmrData = nmr.relax.attachDosy(nmrData, result);
    assert(isfield(nmrData, 'dosy'), 'nmrData.dosy should be set after attachDosy');
    assert(isfield(nmrData.dosy, 'D'), 'nmrData.dosy.D must exist');
    assert(isfield(nmrData.dosy, 'bValues'), 'nmrData.dosy.bValues must exist');

    % --- Plot DOSY (off-screen) ---
    [fig, ax] = nmr.visualization.plotDOSY(nmrData, 'Visible', 'off');
    assert(ishandle(fig), 'plotDOSY should return a valid figure handle');
    assert(ishandle(ax),  'plotDOSY should return a valid axes handle');
    close(fig);

    fprintf('  BF1=%.2f MHz, nGrad=%d\n',   nmrData.params.bf, nGrad);
    fprintf('  delta=%.4f s, Delta=%.4f s\n', nmrData.params.dosy_delta, nmrData.params.dosy_Delta);
    fprintf('  bRange=[%.3e, %.3e] s/m^2\n', bValues(1), bValues(end));
    fprintf('  nFitted=%d, nConverged=%d, D_median=%.3e m^2/s\n', ...
        nFitted, nConverged, median(DConverged));
    fprintf('  [PASS] Bruker DOSY\n');
end

% ======================================================================
%  Varian DOSY (DOSY_V001)
% ======================================================================
function test_varian_dosy()
    fprintf('\n--- Varian DOSY (DOSY_V001) ---\n');

    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    dataPath = fullfile(projectRoot, 'data', 'dosy', 'DOSY_V001');

    if ~isfolder(dataPath)
        error('test:noData', ...   % fail-not-skip: data is in inventory, must be present
            'Varian DOSY smoke test data not found: %s\nCopy or register DOSY_V001 dataset.', ...
            dataPath);
    end

    % --- Load ---
    nmrData = nmr.io.loadVarian(dataPath);

    % Basic structure
    assert(strcmp(nmrData.info.vendor, 'Varian'), 'Vendor should be Varian');
    assert(nmrData.params.bf > 498 && nmrData.params.bf < 502, ...
        'BF should be ~500 MHz, got %.4f', nmrData.params.bf);
    assert(strcmp(nmrData.params.nucleus, '1H'), ...
        'Nucleus should be 1H, got %s', nmrData.params.nucleus);

    % DOSY-specific: raw.grad must be set (gzlvl1 in procpar)
    assert(isfield(nmrData.raw, 'grad'), 'raw.grad field must exist');
    assert(~isempty(nmrData.raw.grad), 'raw.grad must not be empty');
    nGrad = numel(nmrData.raw.grad);
    assert(nGrad == 125, ...
        'DOSY_V001 should have 125 gradient steps (gzlvl1 array count=125), got %d', nGrad);
    assert(all(nmrData.raw.grad > 0), 'All gradient values must be positive');
    assert(nmrData.raw.grad(end) > nmrData.raw.grad(1), ...
        'Gradient values should be ascending');

    % DOSY params
    assert(isfield(nmrData.params, 'dosy_delta') && nmrData.params.dosy_delta > 0, ...
        'dosy_delta should be positive (gt1=0.005 s), got %g', nmrData.params.dosy_delta);
    assert(isfield(nmrData.params, 'dosy_Delta') && nmrData.params.dosy_Delta > 0, ...
        'dosy_Delta should be positive (del=0.1 s), got %g', nmrData.params.dosy_Delta);
    % gt1=0.005 s, del=0.1 s
    assert(abs(nmrData.params.dosy_delta - 0.005) < 1e-6, ...
        'dosy_delta should be ~0.005 s (gt1), got %.6f', nmrData.params.dosy_delta);
    assert(abs(nmrData.params.dosy_Delta - 0.1) < 1e-6, ...
        'dosy_Delta should be ~0.1 s (del), got %.6f', nmrData.params.dosy_Delta);

    % FID shape: DOSY arrayed (nComplexPts x nGrad)
    assert(size(nmrData.raw.fid, 2) == nGrad, ...
        'raw.fid should have %d columns (nGrad), got %d', nGrad, size(nmrData.raw.fid, 2));
    assert(~isreal(nmrData.raw.fid), 'raw.fid should be complex');

    % --- FFT ---
    nmrData = nmr.processing.doFFT(nmrData);
    assert(nmrData.proc.isFT, 'proc.isFT should be true after FFT');
    assert(size(nmrData.spec.data, 2) == nGrad, ...
        'spec.data should have %d columns after FFT, got %d', nGrad, size(nmrData.spec.data, 2));

    % --- Compute b-values ---
    bValues = nmr.relax.computeDosyB(nmrData);
    assert(numel(bValues) == nGrad, ...
        'bValues should have %d elements, got %d', nGrad, numel(bValues));
    assert(all(bValues >= 0), 'All bValues must be non-negative');
    assert(bValues(end) > bValues(1), 'b-values should be monotonically increasing');

    % --- Fit DOSY ---
    specReal = real(nmrData.spec.data);   % (nPts x nGrad) real
    result = nmr.relax.fitDOSY(bValues, specReal, 'MinSNR', 3);

    nConverged = sum(result.converged);
    assert(nConverged > 0, ...
        'At least one point should converge in Varian DOSY (real molecule data)');

    % Physical sanity: finite, non-negative, within algorithm ceiling (2e-7 with IEEE-754 margin)
    DConverged = result.D(result.converged);
    assert(all(isfinite(DConverged)), 'All converged D values must be finite');
    assert(all(DConverged >= 0), 'All converged D values must be non-negative');
    assert(all(DConverged < 2e-7), ...
        'Converged D values must be < 2e-7 m^2/s; max=%.3e', max(DConverged));
    DMedian = median(DConverged);
    assert(DMedian > 1e-11, ...
        'Median D should be > 1e-11 m^2/s (real molecules); got %.3e', DMedian);

    % --- Attach DOSY result ---
    nmrData = nmr.relax.attachDosy(nmrData, result);
    assert(isfield(nmrData, 'dosy'), 'nmrData.dosy should be set after attachDosy');

    % --- Plot DOSY (off-screen) ---
    [fig, ax] = nmr.visualization.plotDOSY(nmrData, 'Visible', 'off');
    assert(ishandle(fig), 'plotDOSY should return a valid figure handle');
    assert(ishandle(ax),  'plotDOSY should return a valid axes handle');
    close(fig);

    fprintf('  BF=%.2f MHz, nGrad=%d\n',    nmrData.params.bf, nGrad);
    fprintf('  delta=%.4f s, Delta=%.4f s\n', nmrData.params.dosy_delta, nmrData.params.dosy_Delta);
    fprintf('  bRange=[%.3e, %.3e] s/m^2\n', bValues(1), bValues(end));
    fprintf('  nFitted=%d, nConverged=%d, D_median=%.3e m^2/s\n', ...
        sum(result.signalMask), nConverged, median(DConverged));
    fprintf('  [PASS] Varian DOSY\n');
end
