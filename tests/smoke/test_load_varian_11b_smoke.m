function test_load_varian_11b_smoke()
% test_load_varian_11b_smoke - Smoke test for Varian 11B NMR data
%
% Data: Zenodo 7053728 (DOI: 10.5281/zenodo.7053728)
%   Li(BH3NH2BH2NH2BH3) post-reaction mixture solution NMR
%   Varian format: tn=B11, sfrq=192.4455323 MHz, sw=10000 Hz, np=4000
%
% Usage:
%   addpath(genpath('src')); addpath('tests/smoke');
%   test_load_varian_11b_smoke();

    fprintf('=== Varian 11B Smoke Test (NUC-A11) ===\n');

    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    dataPath = fullfile(projectRoot, 'data', 'external', ...
        'zenodo_7053728_11B_varian', '11B_with_decoupling.fid');

    if ~isfolder(dataPath)
        error('test:noData', ...
            '11B smoke test data not found: %s\nRun tools/_nuc_a11_download_zenodo7053728.py to download.', ...
            dataPath);
    end

    % --- Load ---
    nmrData = nmr.io.loadVarian(dataPath);

    % --- Vendor / nucleus ---
    assert(strcmp(nmrData.info.vendor, 'Varian'), ...
        'Vendor should be Varian, got %s', nmrData.info.vendor);
    assert(strcmp(nmrData.params.nucleus, '11B'), ...
        'Nucleus should be 11B (normalized from B11), got %s', nmrData.params.nucleus);

    % --- sfrq: 11B@600MHz -> ~192.44 MHz ---
    assert(abs(nmrData.params.bf - 192.4455323) < 0.002, ...
        'sfrq should be ~192.4455 MHz, got %.6f', nmrData.params.bf);

    % --- sw ---
    assert(abs(nmrData.params.sw_hz - 10000.0) < 1.0, ...
        'sw should be ~10000 Hz, got %.1f', nmrData.params.sw_hz);

    % --- npts ---
    assert(nmrData.params.npts == 2000, ...
        'Complex points should be 2000, got %d', nmrData.params.npts);

    % --- FID ---
    assert(size(nmrData.raw.fid, 1) == 2000, 'FID rows should be 2000');
    assert(~isreal(nmrData.raw.fid), 'FID should be complex');
    assert(max(abs(nmrData.raw.fid)) > 0, 'FID should not be all zeros');
    assert(all(isfinite(nmrData.raw.fid(:))), 'FID must not contain NaN/Inf');

    % --- ppm range: sw/bf ~ 51.97 ppm ---
    ppmRange = nmrData.params.sw_hz / nmrData.params.bf;
    assert(ppmRange > 40 && ppmRange < 70, ...
        '11B ppm range should be 40-70 ppm, got %.1f ppm', ppmRange);

    % --- Processing state ---
    assert(~nmrData.proc.isFT, 'Should not be FT yet');

    % --- FFT pipeline ---
    nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 5.0);
    nmrData = nmr.processing.doFFT(nmrData);
    assert(nmrData.proc.isFT, 'After doFFT, isFT should be true');
    assert(isfield(nmrData.spec, 'ppm'), 'spec.ppm must exist after FFT');

    % --- ppm axis ---
    ppm = nmrData.spec.ppm;
    sw_ppm_actual = max(ppm) - min(ppm);
    sw_ppm_exp = nmrData.params.sw_hz / nmrData.params.bf;
    assert(abs(sw_ppm_actual - sw_ppm_exp) / sw_ppm_exp < 1e-3, ...
        '11B ppm axis span mismatch: got %.2f, expected %.2f', sw_ppm_actual, sw_ppm_exp);

    % --- Summary ---
    fprintf('\n--- Smoke Test Results ---\n');
    fprintf('  Vendor:    %s\n', nmrData.info.vendor);
    fprintf('  Nucleus:   %s\n', nmrData.params.nucleus);
    fprintf('  sfrq:      %.7f MHz\n', nmrData.params.bf);
    fprintf('  sw:        %.1f Hz\n', nmrData.params.sw_hz);
    fprintf('  npts:      %d complex\n', nmrData.params.npts);
    fprintf('  ppm range: [%.1f, %.1f]\n', min(ppm), max(ppm));
    fprintf('=== PASS ===\n');
end
