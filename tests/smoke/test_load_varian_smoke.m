function test_load_varian_smoke()
% test_load_varian_smoke - Smoke test for Varian parser with real data
%
% Requires: data/external/1H_S0_1_10_MMAq_23ago18.fid/
% Source: MetaboLights MTBLS832 (https://www.ebi.ac.uk/metabolights/MTBLS832)
%
% Usage:
%   addpath(genpath('src')); addpath('tests/smoke');
%   test_load_varian_smoke();

    fprintf('=== Varian Smoke Test ===\n');

    % --- Locate sample data ---
    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    dataPath = fullfile(projectRoot, 'data', 'external', '1H_S0_1_10_MMAq_23ago18.fid');

    if ~isfolder(dataPath)
        error('test:noData', ...  % fail-not-skip: data is in inventory, must be present
            'Varian smoke test data not found: %s\nRun fetch_metabolights_varian.py to download.', dataPath);
    end

    % --- Load ---
    nmrData = nmr.io.loadVarian(dataPath);

    % --- Verify key parameters ---
    assert(strcmp(nmrData.info.vendor, 'Varian'), 'Vendor should be Varian');
    assert(nmrData.params.bf > 590 && nmrData.params.bf < 610, ...
        'sfrq should be ~600 MHz, got %.2f', nmrData.params.bf);
    assert(nmrData.params.sw_hz > 6900 && nmrData.params.sw_hz < 7000, ...
        'sw should be ~6983 Hz, got %.2f', nmrData.params.sw_hz);
    assert(nmrData.params.npts == 32000, ...
        'Complex points should be 32000, got %d', nmrData.params.npts);
    assert(strcmp(nmrData.params.nucleus, '1H'), ...
        'Nucleus should be 1H, got %s', nmrData.params.nucleus);

    % --- Verify FID data ---
    assert(size(nmrData.raw.fid, 1) == 32000, 'FID rows should be 32000');
    assert(size(nmrData.raw.fid, 2) == 1, 'FID should be single column (1D)');
    assert(~isreal(nmrData.raw.fid), 'FID should be complex');
    assert(max(abs(nmrData.raw.fid)) > 0, 'FID should not be all zeros');

    % --- Physical validity: FID RMS and decay ---
    fidRms = rms(abs(nmrData.raw.fid));
    assert(isfinite(fidRms) && fidRms > 0, 'FID RMS must be finite and positive');
    npts = numel(nmrData.raw.fid);
    rmsFirst = rms(abs(nmrData.raw.fid(1:round(npts/4))));
    rmsLast  = rms(abs(nmrData.raw.fid(end-round(npts/4)+1:end)));
    assert(rmsFirst > rmsLast, ...
        'FID should decay (rmsFirst=%.2e, rmsLast=%.2e)', rmsFirst, rmsLast);
    % ppm range check for 1H at 600 MHz
    ppmRange = nmrData.params.sw_hz / nmrData.params.bf;
    assert(ppmRange > 5 && ppmRange < 60, ...
        '1H ppm range should be 5–60 ppm, got %.1f ppm', ppmRange);

    % --- Verify processing state ---
    assert(~nmrData.proc.isFT, 'Should not be FT yet');
    assert(~nmrData.proc.isPhased, 'Should not be phased yet');

    % --- Verify orig_header preserved ---
    assert(isfield(nmrData.info, 'orig_header'), 'orig_header should exist');
    assert(isfield(nmrData.info.orig_header, 'sfrq'), 'orig_header should have sfrq');

    % --- Summary ---
    fprintf('\n--- Smoke Test Results ---\n');
    fprintf('  Vendor:    %s\n', nmrData.info.vendor);
    fprintf('  Nucleus:   %s\n', nmrData.params.nucleus);
    fprintf('  sfrq:      %.6f MHz\n', nmrData.params.bf);
    fprintf('  sw:        %.2f Hz\n', nmrData.params.sw_hz);
    fprintf('  npts:      %d complex\n', nmrData.params.npts);
    fprintf('  nblocks:   %d\n', nmrData.raw.nblocks);
    fprintf('  FID range: [%.2e, %.2e]\n', min(abs(nmrData.raw.fid)), max(abs(nmrData.raw.fid)));
    fprintf('  Experiment: %s\n', nmrData.info.experiment);
    fprintf('  Solvent:   %s\n', nmrData.params.solvent);
    fprintf('=== PASS ===\n');
end
