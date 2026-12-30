function test_load_31p_smoke()
% test_load_31p_smoke - Smoke test for 31P NMR data (Bruker + JEOL)
%
% Covers:
%   MRRC-B-TS32   : Bruker TopSpin 3.2, 31P zg.jt
%                   BF1=323.898561 MHz, SW_h=100000 Hz, TD=5988, D2O
%   CCS_31P_001   : JEOL ECZ 400, 31P; JWorkman/MIS37_PPh4Recryst
%                   BF=161.835 MHz, SW=82237 Hz, npts=32768  (NUC-A10 P001)
%   CCS_31P_002   : JEOL ECZ 400, 31P; KYoung/Batson_Young_dppeO
%                   BF=161.835 MHz, SW=81967 Hz, npts=121384 (NUC-A10 P002)
%
% Fail-not-skip: data is in the project inventory.
%
% Usage:
%   addpath(genpath('src')); addpath('tests/smoke');
%   test_load_31p_smoke();

    fprintf('=== 31P Smoke Test ===\n');

    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));

    %% --- MRRC-B-TS32: Bruker TopSpin 3.2, 31P ---
    dataPath = fullfile(projectRoot, 'data', 'external', 'MRRC_Bruker', 'TOPSPIN-3.2', '1');

    if ~isfolder(dataPath)
        error('test:noData', ...  % fail-not-skip: data is in inventory
            'MRRC-B-TS32: Bruker 31P data not found: %s', dataPath);
    end

    nmrData = nmr.io.loadBruker(dataPath);

    % Vendor check
    assert(strcmp(nmrData.info.vendor, 'Bruker'), ...
        'Vendor should be Bruker, got %s', nmrData.info.vendor);

    % Nucleus check
    assert(strcmp(nmrData.params.nucleus, '31P'), ...
        'Nucleus should be 31P, got %s', nmrData.params.nucleus);

    % BF1: 323.898561 MHz
    assert(nmrData.params.bf > 323 && nmrData.params.bf < 325, ...
        'BF1 should be ~323.9 MHz, got %.6f', nmrData.params.bf);

    % SW_h: 100000 Hz
    assert(nmrData.params.sw_hz > 99000 && nmrData.params.sw_hz < 101000, ...
        'SW_h should be ~100000 Hz, got %.2f', nmrData.params.sw_hz);

    % npts: TD/2 = 5988/2 = 2994
    assert(nmrData.params.npts == 2994, ...
        'npts should be 2994 (TD/2), got %d', nmrData.params.npts);

    % GRPDLY: 68.003173...
    assert(nmrData.params.grpdly > 67 && nmrData.params.grpdly < 69, ...
        'GRPDLY should be ~68, got %.4f', nmrData.params.grpdly);

    % FID basics
    assert(size(nmrData.raw.fid, 1) == 2994, 'FID rows should be 2994');
    assert(~isreal(nmrData.raw.fid), 'FID should be complex');
    assert(max(abs(nmrData.raw.fid)) > 0, 'FID should not be all zeros');

    % ppm range sanity: sw/bf = 100000/323.9 ~308.7 ppm (31P: -100 to 100 ppm typical,
    % wide SW covers broader experimental range; within 200 * 3 = 600 ppm limit)
    ppmRange = nmrData.params.sw_hz / nmrData.params.bf;
    assert(ppmRange > 50 && ppmRange < 1000, ...
        '31P ppm range should be 50-1000 ppm, got %.1f', ppmRange);

    % GRPDLY correction applied
    assert(nmrData.proc.grpdly_corrected, 'GRPDLY correction should have been applied');

    % Processing state
    assert(~nmrData.proc.isFT,     'Should not be FT yet');
    assert(~nmrData.proc.isPhased, 'Should not be phased yet');

    % Summary
    fprintf('\n--- Smoke Test Results ---\n');
    fprintf('  Vendor:   %s\n', nmrData.info.vendor);
    fprintf('  Nucleus:  %s\n', nmrData.params.nucleus);
    fprintf('  BF1:      %.6f MHz\n', nmrData.params.bf);
    fprintf('  SW_h:     %.2f Hz\n', nmrData.params.sw_hz);
    fprintf('  npts:     %d complex (TD/2)\n', nmrData.params.npts);
    fprintf('  GRPDLY:   %.4f (corrected: %d)\n', nmrData.params.grpdly, nmrData.proc.grpdly_corrected);
    fprintf('  ppmRange: %.1f ppm\n', ppmRange);
    fprintf('  Solvent:  %s\n', nmrData.params.solvent);
    fprintf('  FID range:[%.2e, %.2e]\n', min(abs(nmrData.raw.fid)), max(abs(nmrData.raw.fid)));
    fprintf('=== PASS ===\n');

    %% --- CCS_31P_001: JEOL ECZ 400, 31P, JWorkman (npts=32768) ---
    dataPath31p_001 = fullfile(projectRoot, 'data', 'external', ...
        'chemserv_jeol_research', 'JWorkman', 'MIS37_PPh4Recryst_PHOSPHORUS-1-1.jdf');

    if ~isfile(dataPath31p_001)
        error('test:noData', ...  % fail-not-skip: data is in inventory
            'CCS_31P_001: JEOL 31P data not found: %s', dataPath31p_001);
    end

    fprintf('\n--- CCS_31P_001: JEOL 31P (JWorkman, npts=32768) ---\n');
    nd001 = nmr.io.loadJeol(dataPath31p_001);

    % Vendor check
    assert(strcmp(nd001.info.vendor, 'JEOL'), ...
        'Vendor should be JEOL, got %s', nd001.info.vendor);

    % Nucleus check
    assert(strcmp(nd001.params.nucleus, '31P'), ...
        'Nucleus should be 31P, got %s', nd001.params.nucleus);

    % BF: 161.835 MHz (31P at 400 MHz 1H instrument)
    assert(nd001.params.bf > 161.5 && nd001.params.bf < 162.2, ...
        'BF should be ~161.835 MHz, got %.6f', nd001.params.bf);

    % SW: sampled width X_SWEEP ~82237 Hz (display width is 1/1.25 of it)
    assert(nd001.params.sw_hz > 82000 && nd001.params.sw_hz < 82500, ...
        'SW should be ~82237 Hz, got %.2f', nd001.params.sw_hz);

    % npts: 32768 (binary header, NUC-A10 Phase-1 confirmed)
    assert(nd001.params.npts == 32768, ...
        'npts should be 32768, got %d', nd001.params.npts);

    % FID basics
    assert(size(nd001.raw.fid, 1) == 32768, 'FID rows should be 32768');
    assert(~isreal(nd001.raw.fid), 'FID should be complex');
    assert(max(abs(nd001.raw.fid)) > 0, 'FID should not be all zeros');

    % GRPDLY correction applied (DECIMATION_REG=15.58, non-zero)
    assert(nd001.proc.grpdly_corrected, 'GRPDLY correction should have been applied');

    % Processing state
    assert(~nd001.proc.isFT,     'Should not be FT yet');
    assert(~nd001.proc.isPhased, 'Should not be phased yet');

    fprintf('  Vendor:  %s\n', nd001.info.vendor);
    fprintf('  Nucleus: %s\n', nd001.params.nucleus);
    fprintf('  BF:      %.6f MHz\n', nd001.params.bf);
    fprintf('  SW:      %.2f Hz\n', nd001.params.sw_hz);
    fprintf('  npts:    %d\n', nd001.params.npts);
    fprintf('  GRPDLY:  %.3f (corrected: %d)\n', nd001.params.grpdly, nd001.proc.grpdly_corrected);
    fprintf('  => PASS\n');

    %% --- CCS_31P_002: JEOL ECZ 400, 31P, KYoung/Batson_Young_dppeO (npts=121384) ---
    dataPath31p_002 = fullfile(projectRoot, 'data', 'external', ...
        'chemserv_jeol_research', 'KYoung', 'Batson_Young_dppeO_PHOSPHORUS-1-1.jdf');

    if ~isfile(dataPath31p_002)
        error('test:noData', ...  % fail-not-skip: data is in inventory
            'CCS_31P_002: JEOL 31P data not found: %s', dataPath31p_002);
    end

    fprintf('\n--- CCS_31P_002: JEOL 31P (KYoung dppeO, npts=121384) ---\n');
    nd002 = nmr.io.loadJeol(dataPath31p_002);

    % Vendor check
    assert(strcmp(nd002.info.vendor, 'JEOL'), ...
        'Vendor should be JEOL, got %s', nd002.info.vendor);

    % Nucleus check
    assert(strcmp(nd002.params.nucleus, '31P'), ...
        'Nucleus should be 31P, got %s', nd002.params.nucleus);

    % BF: 161.835 MHz
    assert(nd002.params.bf > 161.5 && nd002.params.bf < 162.2, ...
        'BF should be ~161.835 MHz, got %.6f', nd002.params.bf);

    % SW: sampled width X_SWEEP ~81967 Hz
    assert(nd002.params.sw_hz > 81700 && nd002.params.sw_hz < 82200, ...
        'SW should be ~81967 Hz, got %.2f', nd002.params.sw_hz);

    % npts: 121384 (binary header, NUC-A10 Phase-1 confirmed)
    assert(nd002.params.npts == 121384, ...
        'npts should be 121384, got %d', nd002.params.npts);

    % FID basics
    assert(size(nd002.raw.fid, 1) == 121384, 'FID rows should be 121384');
    assert(~isreal(nd002.raw.fid), 'FID should be complex');
    assert(max(abs(nd002.raw.fid)) > 0, 'FID should not be all zeros');

    % GRPDLY correction applied (DECIMATION_REG=213.0, non-zero)
    assert(nd002.proc.grpdly_corrected, 'GRPDLY correction should have been applied');

    % Processing state
    assert(~nd002.proc.isFT,     'Should not be FT yet');
    assert(~nd002.proc.isPhased, 'Should not be phased yet');

    fprintf('  Vendor:  %s\n', nd002.info.vendor);
    fprintf('  Nucleus: %s\n', nd002.params.nucleus);
    fprintf('  BF:      %.6f MHz\n', nd002.params.bf);
    fprintf('  SW:      %.2f Hz\n', nd002.params.sw_hz);
    fprintf('  npts:    %d\n', nd002.params.npts);
    fprintf('  GRPDLY:  %.3f (corrected: %d)\n', nd002.params.grpdly, nd002.proc.grpdly_corrected);
    fprintf('  => PASS\n');

    fprintf('\n=== ALL 31P SMOKE TESTS PASS ===\n');
end
