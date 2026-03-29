function test_load_bruker_smoke()
% test_load_bruker_smoke - Smoke test for Bruker parser with real data
%
% Requires: data/external/Sh22_AQ_12C_01/11/
% Source: MetaboLights MTBLS1 (https://www.ebi.ac.uk/metabolights/MTBLS1)
% Experiment 11: 1H 600 MHz noesypr1d, D2O
%
% Usage:
%   addpath(genpath('src')); addpath('tests/smoke');
%   test_load_bruker_smoke();

    fprintf('=== Bruker Smoke Test ===\n');

    % --- Locate sample data ---
    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    dataPath = fullfile(projectRoot, 'data', 'external', 'Sh22_AQ_12C_01', '11');

    if ~isfolder(dataPath)
        error('test:noData', ...  % fail-not-skip: data is in inventory, must be present
            'Bruker smoke test data not found: %s\nRun fetch_metabolights_bruker.py to download.', dataPath);
    end

    % --- Load ---
    nmrData = nmr.io.loadBruker(dataPath);

    % --- Verify key parameters ---
    assert(strcmp(nmrData.info.vendor, 'Bruker'), 'Vendor should be Bruker');
    assert(nmrData.params.bf > 599 && nmrData.params.bf < 601, ...
        'BF1 should be ~600.2 MHz, got %.4f', nmrData.params.bf);
    assert(nmrData.params.sw_hz > 12000 && nmrData.params.sw_hz < 12100, ...
        'SW_h should be ~12019 Hz, got %.2f', nmrData.params.sw_hz);
    assert(nmrData.params.npts == 32768, ...
        'Complex points (TD/2) should be 32768, got %d', nmrData.params.npts);
    assert(strcmp(nmrData.params.nucleus, '1H'), ...
        'Nucleus should be 1H, got %s', nmrData.params.nucleus);
    assert(nmrData.params.grpdly == 76, ...
        'GRPDLY should be 76, got %.1f', nmrData.params.grpdly);

    % --- Verify FID ---
    assert(size(nmrData.raw.fid, 1) == 32768, 'FID rows should be 32768');
    assert(size(nmrData.raw.fid, 2) == 1,     'FID should be single column');
    assert(~isreal(nmrData.raw.fid),           'FID should be complex');
    assert(max(abs(nmrData.raw.fid)) > 0,      'FID should not be all zeros');

    % --- Physical validity: FID RMS and decay ---
    fidRms = rms(abs(nmrData.raw.fid));
    assert(isfinite(fidRms) && fidRms > 0, 'FID RMS must be finite and positive');
    % FID should decay: first quarter should have larger RMS than last quarter
    npts = numel(nmrData.raw.fid);
    rmsFirst = rms(abs(nmrData.raw.fid(1:round(npts/4))));
    rmsLast  = rms(abs(nmrData.raw.fid(end-round(npts/4)+1:end)));
    assert(rmsFirst > rmsLast, ...  
        'FID should decay (rmsFirst=%.2e, rmsLast=%.2e)', rmsFirst, rmsLast);
    % ppm range check for 1H at 600 MHz: SW ~20 ppm expected
    ppmRange = nmrData.params.sw_hz / nmrData.params.bf;
    assert(ppmRange > 5 && ppmRange < 60, ...
        '1H ppm range should be 5–60 ppm, got %.1f ppm', ppmRange);

    % --- Verify GRPDLY correction applied ---
    assert(nmrData.proc.grpdly_corrected, 'GRPDLY correction should have been applied');

    % --- Verify processing state ---
    assert(~nmrData.proc.isFT,     'Should not be FT yet');
    assert(~nmrData.proc.isPhased, 'Should not be phased yet');

    % --- Verify orig_header ---
    assert(isfield(nmrData.info, 'orig_header'),      'orig_header should exist');
    assert(isfield(nmrData.info.orig_header, 'BF1'),  'orig_header should have BF1');

    % --- Summary ---
    fprintf('\n--- Smoke Test Results ---\n');
    fprintf('  Vendor:     %s\n', nmrData.info.vendor);
    fprintf('  Nucleus:    %s\n', nmrData.params.nucleus);
    fprintf('  BF1:        %.4f MHz\n', nmrData.params.bf);
    fprintf('  SW_h:       %.4f Hz\n', nmrData.params.sw_hz);
    fprintf('  npts:       %d complex\n', nmrData.params.npts);
    fprintf('  GRPDLY:     %.1f (corrected: %d)\n', nmrData.params.grpdly, nmrData.proc.grpdly_corrected);
    fprintf('  Experiment: %s\n', nmrData.info.experiment);
    fprintf('  Solvent:    %s\n', nmrData.params.solvent);
    fprintf('  FID range:  [%.2e, %.2e]\n', min(abs(nmrData.raw.fid)), max(abs(nmrData.raw.fid)));
    fprintf('=== PASS ===\n');
end
