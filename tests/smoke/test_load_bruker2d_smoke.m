function test_load_bruker2d_smoke()
% test_load_bruker2d_smoke - Smoke test for Bruker 2D parser (ser + acqus + acqu2s)
%
% Primary target: Xu et al. 2D NMR raw data / expno 2
%   PARMODE=1 (2D), PULPROG=Jresqfpr, 1H 600 MHz, J-resolved
%   Source: data/external/Xu et al. 2D NMR raw data/2/
%
% Fail-not-skip: data must be present (it is in the project inventory).
%
% Usage:
%   addpath(genpath('src')); addpath('tests/smoke');
%   test_load_bruker2d_smoke();

    fprintf('=== Bruker 2D Smoke Test ===\n');

    % --- Locate sample data ---
    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    dataPath    = fullfile(projectRoot, 'data', 'external', ...
                      'Xu et al. 2D NMR raw data', '2');

    if ~isfolder(dataPath)
        error('test:noData', ...
            'Bruker 2D smoke test data not found: %s\n', dataPath);
    end

    % Confirm ser + acqu2s exist
    if ~isfile(fullfile(dataPath, 'ser'))
        error('test:noSer', 'Expected ser file not found in: %s', dataPath);
    end
    if ~isfile(fullfile(dataPath, 'acqu2s'))
        error('test:noAcqu2s', 'Expected acqu2s file not found in: %s', dataPath);
    end

    fprintf('Using: %s\n', dataPath);

    % --- Load ---
    nmrData = nmr.io.loadBruker(dataPath);

    % --- dim=2 check ---
    assert(nmrData.raw.dim == 2, ...
        'raw.dim should be 2 for 2D Bruker (ser), got %d', nmrData.raw.dim);

    % --- FID shape ---
    [nF2, nF1] = size(nmrData.raw.fid);
    assert(nF2 > 0 && nF1 > 0, ...
        'FID must be 2D matrix (%dx%d)', nF2, nF1);
    fprintf('  FID size: %d (F2) x %d (F1)\n', nF2, nF1);

    % --- Complex FID ---
    assert(~isreal(nmrData.raw.fid), 'FID must be complex');

    % --- Physical validity: no Inf/NaN, non-zero RMS ---
    assert(all(isfinite(nmrData.raw.fid(:))), 'FID must not contain Inf or NaN');
    fidRms = rms(abs(nmrData.raw.fid(:)));
    assert(fidRms > 1e-4 && fidRms < 1e8, ...
        'FID RMS=%.2e outside expected range [1e-4, 1e8]', fidRms);
    fprintf('  FID RMS: %.4e (OK)\n', fidRms);

    % --- F1 column independence: columns must not be exact duplicates ---
    % Note: for J-resolved experiments adjacent columns may be highly correlated
    % (normCor ~0.99) because J-coupling modulation is slow. We use 0.9999 as
    % threshold to detect only near-exact column copies (parser error).
    col1 = nmrData.raw.fid(:, 1);
    col2 = nmrData.raw.fid(:, min(2, nF1));
    normCor = abs(col1' * col2) / (norm(col1) * norm(col2) + eps);
    assert(normCor < 0.9999, ...
        'F1 columns appear exact duplicates (normCor=%.6f >= 0.9999) — possible parse error', normCor);
    fprintf('  F1 column correlation: %.4f (OK)\n', normCor);

    % --- Required parameter fields ---
    assert(isfield(nmrData, 'params'),       'params struct must exist');
    assert(nmrData.params.bf > 0,            'params.bf must be positive');
    assert(nmrData.params.sw_hz > 0,         'params.sw_hz must be positive');
    assert(nmrData.params.npts > 0,          'params.npts must be positive');
    assert(isfield(nmrData.params, 'bf_f1'),     'params.bf_f1 must exist for 2D');
    assert(nmrData.params.bf_f1 > 0,             'params.bf_f1 must be positive');
    assert(nmrData.params.sw_hz_f1 > 0,          'params.sw_hz_f1 must be positive');
    assert(isfield(nmrData.params, 'ni_f1'),     'params.ni_f1 must exist');
    assert(nmrData.params.ni_f1 == nF1,  ...
        'params.ni_f1 (%d) should match FID F1 dim (%d)', nmrData.params.ni_f1, nF1);

    % --- F2 parameter check (600 MHz 1H) ---
    assert(nmrData.params.bf > 599 && nmrData.params.bf < 601, ...
        'BF1 should be ~600 MHz for this dataset, got %.4f', nmrData.params.bf);
    assert(strcmp(nmrData.params.nucleus, '1H'), ...
        'Nucleus should be 1H, got %s', nmrData.params.nucleus);

    % --- Processing flags ---
    assert(~nmrData.proc.isFT,     'proc.isFT should be false');
    assert(~nmrData.proc.isPhased, 'proc.isPhased should be false');

    % --- Vendor ---
    assert(strcmp(nmrData.info.vendor, 'Bruker'), ...
        'info.vendor should be "Bruker", got "%s"', nmrData.info.vendor);

    % --- Report ---
    fprintf('\n--- Bruker 2D Smoke Test Results ---\n');
    fprintf('  Vendor:     %s\n',     nmrData.info.vendor);
    fprintf('  Nucleus F2: %s @ %.4f MHz\n', nmrData.params.nucleus, nmrData.params.bf);
    if isfield(nmrData.params, 'nucleus_f1')
        fprintf('  Nucleus F1: %s @ %.4f MHz\n', nmrData.params.nucleus_f1, nmrData.params.bf_f1);
        fprintf('  FnMODE F1:  %s\n', nmrData.params.fnmode_f1);
    end
    fprintf('  SW F2:      %.2f Hz\n', nmrData.params.sw_hz);
    fprintf('  SW F1:      %.2f Hz\n', nmrData.params.sw_hz_f1);
    fprintf('  FID size:   %d (F2) x %d (F1)\n', nF2, nF1);
    fprintf('  FID RMS:    %.4e\n', fidRms);
    fprintf('=== PASS ===\n');
end
