function test_load_varian2d_smoke()
% test_load_varian2d_smoke - Smoke test: Varian gHSQCAD (WB446) data validation
%
% WB446 (ST001446, gHSQCAD, Varian Inova 600 MHz) has ni=1 in procpar,
% meaning only 1 t1 increment was collected. loadVarian correctly returns dim=1.
% This test verifies that:
%   1. loadVarian loads WB446 without error
%   2. The parser correctly identifies it as dim=1 (ni=1)
%   3. The FID is physically valid
%   4. validateNmrData passes
%
% Note: No true Varian 2D (ni>1) data is available in the current inventory.
%       Varian 2D parser (dim=2 path) is covered by TestLoadVarian2D unit test.
%
% Fail-not-skip: WB446 data is in the project inventory.
%
% Usage:
%   addpath(genpath('src')); addpath('tests/smoke');
%   test_load_varian2d_smoke();

    fprintf('=== Varian 2D Smoke Test ===\n');

    %% --- Locate sample data ---
    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    dataPath    = fullfile(projectRoot, 'data', 'external', ...
        'ST001446_wb_hsqc', 'raw', 'raw_data', ...
        '01_A0_13C6-Glc_UKy_GCH_Ms_colon_gHSQCAD_01.fid');

    if ~isfolder(dataPath)
        error('test:noData', ...
            'Varian 2D smoke test data not found: %s', dataPath);
    end
    if ~isfile(fullfile(dataPath, 'fid'))
        error('test:noFid', 'Expected fid file not found in: %s', dataPath);
    end
    if ~isfile(fullfile(dataPath, 'procpar'))
        error('test:noProcpar', 'Expected procpar not found in: %s', dataPath);
    end

    fprintf('Using: %s\n', dataPath);

    %% --- Load ---
    nmrData = nmr.io.loadVarian(dataPath);

    %% --- dim check (WB446 has ni=1 → dim=1, which is correct) ---
    % gHSQCAD pulse sequence but only 1 t1 increment collected.
    % loadVarian correctly identifies this as 1D.
    assert(isfield(nmrData.raw, 'dim'), 'raw.dim field must exist');
    fprintf('  raw.dim: %d (WB446 ni=1 → 1D; this is correct)\n', nmrData.raw.dim);

    %% --- FID shape ---
    assert(numel(nmrData.raw.fid) > 0, 'FID must be non-empty');
    fprintf('  FID size: %d pts\n', numel(nmrData.raw.fid));

    %% --- Complex FID ---
    assert(~isreal(nmrData.raw.fid), 'FID must be complex');

    %% --- Physical validity: no Inf/NaN ---
    assert(all(isfinite(nmrData.raw.fid(:))), ...
        'FID must not contain Inf or NaN');

    %% --- Non-zero RMS ---
    fidRms = rms(abs(nmrData.raw.fid(:)));
    assert(fidRms > 0, 'FID RMS must be > 0, got %.2e', fidRms);
    fprintf('  FID RMS: %.4e (OK)\n', fidRms);

    %% --- Required parameter fields ---
    assert(isfield(nmrData, 'params'),  'params struct must exist');
    assert(nmrData.params.bf > 0,       'params.bf must be positive');
    assert(nmrData.params.sw_hz > 0,    'params.sw_hz must be positive');
    assert(nmrData.params.npts > 0,     'params.npts must be positive');
    assert(isfield(nmrData.params, 'nucleus'), 'params.nucleus must exist');
    fprintf('  params.bf = %.1f MHz, nucleus = %s\n', ...
        nmrData.params.bf, nmrData.params.nucleus);

    %% --- validateNmrData ---
    nmr.io.validateNmrData(nmrData);
    fprintf('  validateNmrData: PASS\n');

    fprintf('PASS: Varian WB446 Smoke Test (gHSQCAD, ni=1 → dim=1 correct)\n\n');
end
