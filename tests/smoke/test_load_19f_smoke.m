function test_load_19f_smoke()
% test_load_19f_smoke - Smoke test for 19F NMR data across multiple vendors
%
% Covers:
%   ZN_V002-006 : Varian DD2/Agilent ~400MHz, 19F s2pul (Zenodo 5818507)
%                 5 files: FLUORINE_01.fid -- FLUORINE_05.fid
%   CCS_0038    : JEOL ECZ 400MHz, 19F zg (Centre College chemserv)
%
% Fail-not-skip: all listed data is in the project inventory.
%
% Usage:
%   addpath(genpath('src')); addpath('tests/smoke');
%   test_load_19f_smoke();

    fprintf('=== 19F Smoke Test ===\n');

    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    extDir      = fullfile(projectRoot, 'data', 'external');

    nPass = 0;
    nFail = 0;

    %% --- Section 1: Varian 19F (ZN_V002-006) ---
    fprintf('\n-- Varian 19F (ZN_V002-006) --\n');

    fluorineBase = fullfile(extDir, ...
        'zenodo_zenodo_5818507_Digital_research_materials_of_spectral_data_for_th', ...
        'Fids_for_article', '4a-j', '4i-summ');

    varianCases = {
        'FLUORINE_01.fid', 'ZN_V002';
        'FLUORINE_02.fid', 'ZN_V003';
        'FLUORINE_03.fid', 'ZN_V004';
        'FLUORINE_04.fid', 'ZN_V005';
        'FLUORINE_05.fid', 'ZN_V006';
    };

    for i = 1:size(varianCases, 1)
        dataPath = fullfile(fluorineBase, varianCases{i,1});
        tag      = varianCases{i,2};
        fprintf('[%d/%d] %s (%s)\n', i, size(varianCases,1), tag, varianCases{i,1});

        if ~isfolder(dataPath)
            error('test:noData', ...  % fail-not-skip: data is in inventory
                '%s: Varian 19F data not found: %s', tag, dataPath);
        end

        try
            nmrData = nmr.io.loadVarian(dataPath);

            assert(strcmp(nmrData.info.vendor, 'Varian'), ...
                '%s: vendor should be Varian', tag);
            assert(strcmp(nmrData.params.nucleus, '19F'), ...
                '%s: nucleus should be 19F, got %s', tag, nmrData.params.nucleus);

            % bf: 19F at ~400 MHz magnet -> ~376.3 MHz
            % (ZN_V002: 376.3098 MHz; ZN_V003-006: 376.2966 MHz)
            assert(nmrData.params.bf > 370 && nmrData.params.bf < 385, ...
                '%s: bf should be ~376 MHz, got %.4f', tag, nmrData.params.bf);

            % sw_hz: files differ (ZN_V002: ~89286 Hz; ZN_V003-006: ~15060 Hz)
            assert(nmrData.params.sw_hz > 10000, ...
                '%s: sw_hz should be > 10000 Hz, got %.2f', tag, nmrData.params.sw_hz);

            % npts: files differ (ZN_V002: 178571; ZN_V003-006: 32768)
            assert(nmrData.params.npts > 0, ...
                '%s: npts should be positive, got %d', tag, nmrData.params.npts);

            % FID basics
            assert(size(nmrData.raw.fid, 1) == nmrData.params.npts, ...
                '%s: FID rows should match npts', tag);
            assert(~isreal(nmrData.raw.fid), '%s: FID should be complex', tag);
            assert(max(abs(nmrData.raw.fid)) > 0, '%s: FID should not be all zeros', tag);

            % ppm range sanity: ZN_V002 ~237 ppm, ZN_V003-006 ~40 ppm; both valid 19F
            ppmRange = nmrData.params.sw_hz / nmrData.params.bf;
            assert(ppmRange > 30 && ppmRange < 500, ...
                '%s: 19F ppm range should be 30-500 ppm, got %.1f', tag, ppmRange);

            % Processing state
            assert(~nmrData.proc.isFT,     '%s: should not be FT yet', tag);
            assert(~nmrData.proc.isPhased, '%s: should not be phased yet', tag);

            fprintf('  bf=%.4f MHz  sw_hz=%.1f Hz  npts=%d  ppmRange=%.1f  PASS\n', ...
                nmrData.params.bf, nmrData.params.sw_hz, nmrData.params.npts, ppmRange);
            nPass = nPass + 1;

        catch err
            fprintf('  FAIL: %s\n', err.message);
            nFail = nFail + 1;
        end
    end

    %% --- Section 2: JEOL 19F (CCS_0038) ---
    fprintf('\n-- JEOL 19F (CCS_0038) --\n');

    jeolPath = fullfile(extDir, 'chemserv_jeol_research', 'KFulfer', ...
        '0.065M Zn(OTf)2_diglyme_Fluorine-1-1.jdf');

    if ~isfile(jeolPath)
        error('test:noData', ...  % fail-not-skip: data is in inventory
            'CCS_0038: JEOL 19F data not found: %s', jeolPath);
    end

    try
        nmrData = nmr.io.loadJeol(jeolPath);

        assert(strcmp(nmrData.info.vendor, 'JEOL'), ...
            'CCS_0038: vendor should be JEOL');
        assert(strcmp(nmrData.params.nucleus, '19F'), ...
            'CCS_0038: nucleus should be 19F, got %s', nmrData.params.nucleus);

        % bf: 19F at JEOL ECZ 400MHz -> ~376.5 MHz
        assert(nmrData.params.bf > 370 && nmrData.params.bf < 390, ...
            'CCS_0038: bf should be ~376 MHz, got %.4f', nmrData.params.bf);

        assert(nmrData.params.sw_hz > 0, ...
            'CCS_0038: sw_hz should be positive, got %.2f', nmrData.params.sw_hz);

        % FID basics
        assert(~isreal(nmrData.raw.fid), 'CCS_0038: FID should be complex');
        assert(max(abs(nmrData.raw.fid)) > 0, 'CCS_0038: FID should not be all zeros');

        % ppm range sanity for 19F
        ppmRange = nmrData.params.sw_hz / nmrData.params.bf;
        assert(ppmRange > 10 && ppmRange < 1000, ...
            'CCS_0038: 19F ppm range should be 10-1000 ppm, got %.1f', ppmRange);

        % Processing state
        assert(~nmrData.proc.isFT,     'CCS_0038: should not be FT yet');
        assert(~nmrData.proc.isPhased, 'CCS_0038: should not be phased yet');

        fprintf('  bf=%.4f MHz  sw_hz=%.1f Hz  npts=%d  ppmRange=%.1f  PASS\n', ...
            nmrData.params.bf, nmrData.params.sw_hz, nmrData.params.npts, ppmRange);
        nPass = nPass + 1;

    catch err
        fprintf('  FAIL: %s\n', err.message);
        nFail = nFail + 1;
    end

    %% --- Summary ---
    fprintf('\n=== 19F Smoke Test: %d PASS / %d FAIL (Total: %d) ===\n', ...
        nPass, nFail, nPass + nFail);

    if nFail > 0
        error('test:failed', '19F Smoke Test: %d test(s) failed', nFail);
    end
end
