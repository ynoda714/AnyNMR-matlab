function test_load_bruker_multigen_smoke()
% test_load_bruker_multigen_smoke  GRPDLY multi-generation verification (v0.11 Task #1)
%
% Verifies that loadBruker correctly handles GRPDLY digital-filter correction
% across TopSpin generations using MRRC (Magnetic Resonance Research Center)
% multi-generation test suite and HV TopSpin 4 qNMR datasets.
%
% Coverage:
%   TS-2.1 : GRPDLY=68.0314 (float32)  13C    100.6 MHz  DECIM=80   DSPFVS=20
%   TS-3.0 : GRPDLY=67.9844 (float32)  27Al   208.5 MHz  DECIM=40   DSPFVS=20
%   TS-3.5 : GRPDLY=68.0032 (float32)  31P    323.9 MHz  DECIM=200  DSPFVS=20
%   TS-4.0 : GRPDLY=68      (integer)  91Zr    74.4 MHz  DECIM=80   DSPFVS=20
%   TS-4.1 : GRPDLY=68      (integer)  27Al   208.5 MHz  DECIM=80   DSPFVS=20
%   TS-1.3 : GRPDLY=-1      (old)      29Si    19.9 MHz  DECIM=64   DSPFVS=13  -> no correction
%   HV-TS4 : GRPDLY=76      (integer)  1H    1100.7 MHz  DECIM=1160 DSPFVS=21  DTYPA=2
%
% Reference: MRRC test suite (https://www.ncnr.nist.gov/staff/hammouda/bruker_nmr/)
%            HV PTELHW dataset (Zenodo / HV TopSpin 4 qNMR)
%
% Usage:
%   addpath(genpath('src')); addpath('tests/smoke');
%   test_load_bruker_multigen_smoke();

    nmr.util.log.info('=== Bruker Multi-Generation Smoke Test (GRPDLY) ===');

    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    mrrcBase    = fullfile(projectRoot, 'data', 'external', 'MRRC_Bruker');
    hvBase      = fullfile(projectRoot, 'data', 'external', 'HV_PTELHW_topspin4');

    if ~isfolder(mrrcBase)
        error('test:noData', 'MRRC_Bruker data not found: %s', mrrcBase);
    end

    passCount = 0;
    skipCount = 0;
    failCount = 0;

    %% --- Entry table ---
    % { label, relPath-under-mrrcBase, nucleus, grpdlyExpected, correctedExpected,
    %   grpdlyTol, bfExpectedMHz, bfTolMHz }
    entries = {
        'TS-2.1 13C float GRPDLY', ...
            fullfile('TOPSPIN-2.1', '2'), ...
            '13C',  68.0, true,  1.0, 100.6, 0.5;
        'TS-3.0 27Al float GRPDLY', ...
            fullfile('TOPSPIN-3.0', '1'), ...
            '27Al', 68.0, true,  1.0, 208.5, 1.0;
        'TS-3.2 31P  float GRPDLY', ...
            fullfile('TOPSPIN-3.2', '1'), ...
            '31P',  68.0, true,  1.0, 323.9, 1.0;
        'TS-3.5 1H   float GRPDLY 800MHz', ...
            fullfile('TOPSPIN-3.5', '1'), ...
            '1H',   68.0, true,  1.0, 800.1, 1.0;
        'TS-4.0 91Zr integer GRPDLY', ...
            fullfile('TOPSPIN-4.0', '1'), ...
            '91Zr', 68.0, true,  0.1,  74.4, 0.5;
        'TS-4.1 27Al integer GRPDLY', ...
            fullfile('TOPSPIN-4.1', '1'), ...
            '27Al', 68.0, true,  0.1, 208.5, 1.0;
        'TS-1.3 29Si GRPDLY=-1 (no correction)', ...
            fullfile('TOPSPIN-1.3', '1'), ...
            '29Si',  0.0, false, 0.1,  19.9, 0.5;
    };

    for k = 1:size(entries, 1)
        label        = entries{k,1};
        relPath      = entries{k,2};
        nucleusExp   = entries{k,3};
        grpdlyCenter = entries{k,4};
        corrExp      = entries{k,5};
        grpdlyTol    = entries{k,6};
        bfCenter     = entries{k,7};
        bfTol        = entries{k,8};

        dataPath = fullfile(mrrcBase, relPath);
        if ~isfolder(dataPath)
            nmr.util.log.warn('[SKIP] %s -- not found: %s', label, dataPath);
            skipCount = skipCount + 1;
            continue;
        end

        try
            nmrData = nmr.io.loadBruker(dataPath);

            % Nucleus check (nucleusTable may not know exotic nuclei; parser
            % should still extract the correct string)
            assert(strcmp(nmrData.params.nucleus, nucleusExp), ...
                '[%s] nucleus: expected %s, got %s', label, nucleusExp, nmrData.params.nucleus);

            % BF1 range
            assert(abs(nmrData.params.bf - bfCenter) <= bfTol, ...
                '[%s] BF1=%.4f MHz outside [%.1f±%.1f]', ...
                label, nmrData.params.bf, bfCenter, bfTol);

            % GRPDLY value
            assert(abs(nmrData.params.grpdly - grpdlyCenter) <= grpdlyTol, ...
                '[%s] grpdly=%.4f; expected %.1f ± %.1f', ...
                label, nmrData.params.grpdly, grpdlyCenter, grpdlyTol);

            % Correction flag
            if corrExp
                assert(nmrData.proc.grpdly_corrected, ...
                    '[%s] grpdly_corrected should be true (GRPDLY=%.4f)', ...
                    label, nmrData.params.grpdly);
            else
                assert(~nmrData.proc.grpdly_corrected, ...
                    '[%s] grpdly_corrected should be false (old instrument)', label);
            end

            % FID basic validity
            assert(~isempty(nmrData.raw.fid),    '[%s] raw.fid empty', label);
            assert(~isreal(nmrData.raw.fid),     '[%s] raw.fid not complex', label);
            assert(max(abs(nmrData.raw.fid)) > 0, '[%s] raw.fid all-zero', label);

            % Structure validation
            nmr.io.validateNmrData(nmrData);

            nmr.util.log.info('[PASS] %s  bf=%.3f MHz  grpdly=%.4f  corr=%d', ...
                label, nmrData.params.bf, nmrData.params.grpdly, ...
                nmrData.proc.grpdly_corrected);
            passCount = passCount + 1;

        catch ME
            nmr.util.log.warn('[FAIL] %s -- %s', label, ME.message);
            failCount = failCount + 1;
        end
    end

    %% --- HV TopSpin 4.x: DSPFVS=21, DTYPA=2 (float64), GRPDLY=76 ---
    label    = 'HV-TS4 1H GRPDLY=76 DSPFVS=21 DTYPA=2';
    hvEntry  = fullfile(hvBase, 'RAW_Cpd1_Cpd1_1H');

    if ~isfolder(hvBase)
        nmr.util.log.warn('[SKIP] %s -- HV_PTELHW_topspin4 not found', label);
        skipCount = skipCount + 1;
    else
        % Find first 1H fid folder (may vary by filename)
        if ~isfolder(hvEntry)
            % Fall back: pick first subfolder with fid
            subs = dir(fullfile(hvBase, '*'));
            subs = subs([subs.isdir] & ~ismember({subs.name}, {'.','..'}));
            hvEntry = '';
            for s = 1:numel(subs)
                cand = fullfile(subs(s).folder, subs(s).name);
                if isfile(fullfile(cand, 'fid')) && isfile(fullfile(cand, 'acqus'))
                    hvEntry = cand;
                    break;
                end
            end
        end

        if isempty(hvEntry)
            nmr.util.log.warn('[SKIP] %s -- no 1H fid found in %s', label, hvBase);
            skipCount = skipCount + 1;
        else
            try
                nmrData = nmr.io.loadBruker(hvEntry);

                assert(strcmp(nmrData.params.nucleus, '1H'), ...
                    '[%s] nucleus should be 1H, got %s', label, nmrData.params.nucleus);
                assert(nmrData.params.bf > 1090 && nmrData.params.bf < 1110, ...
                    '[%s] BF1 should be ~1100 MHz, got %.2f', label, nmrData.params.bf);
                assert(nmrData.params.grpdly == 76, ...
                    '[%s] GRPDLY should be 76, got %.4f', label, nmrData.params.grpdly);
                assert(nmrData.proc.grpdly_corrected, ...
                    '[%s] grpdly_corrected should be true', label);

                % DTYPA=2 (float64): FID should load correctly
                assert(~isempty(nmrData.raw.fid), '[%s] raw.fid empty', label);
                assert(~isreal(nmrData.raw.fid),  '[%s] raw.fid not complex', label);

                nmr.io.validateNmrData(nmrData);

                nmr.util.log.info('[PASS] %s  bf=%.2f MHz  npts=%d  grpdly=%d  corr=%d', ...
                    label, nmrData.params.bf, nmrData.params.npts, ...
                    nmrData.params.grpdly, nmrData.proc.grpdly_corrected);
                passCount = passCount + 1;

            catch ME
                nmr.util.log.warn('[FAIL] %s -- %s', label, ME.message);
                failCount = failCount + 1;
            end
        end
    end

    %% --- Summary ---
    total = passCount + skipCount;
    nmr.util.log.print('\n--- Multi-Gen Smoke Test Results ---');
    nmr.util.log.print('  PASS: %d / %d (skip: %d)', passCount, total, skipCount);

    if failCount > 0
        error('test:failed', 'Multi-Gen smoke test: %d entries failed', failCount);
    end
    if passCount == 0
        error('test:allSkipped', 'All MRRC entries skipped; no data found.');
    end
    if passCount < 4
        error('test:insufficientPass', ...
            'Only %d/%d entries passed; expected >= 4 (TS-2.1/3.5/4.0/4.1)', passCount, total);
    end

    nmr.util.log.info('=== PASS (%d/%d) ===', passCount, total - skipCount);
end
