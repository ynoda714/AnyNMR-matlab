function test_load_15n_smoke()
% test_load_15n_smoke - Smoke test for 15N NMR data (NUC-3 verification)
%
% Covers:
%   BMRB_TD001 : Bruker AVANCE 600MHz, 2D 15N-HSQC uncleaved protein (bmr50568)
%                PULPROG=hsqcetf3gpsi; F2:BF1=600.13MHz,TD=4096; F1:BF1=60.81MHz,TD=512
%   BMRB_TD002 : Bruker AVANCE 600MHz, 2D 15N-HSQC cleaved protein (bmr50569)
%                PULPROG=hsqcetf3gpsi; F2:BF1=600.13MHz,TD=2048; F1:BF1=60.81MHz,TD=256
%   BMRB_TD004 : Bruker AVANCE 900MHz, 2D 15N-HSQC (bmr51351)
%                PULPROG=hsqcetfpf3gpsi2; F2:BF1=899.79MHz,TD=2048; F1:BF1=91.17MHz,TD=384
%   BMRB_TD005 : Varian VNMRS 800MHz, 2D gNhsqc 15N-HSQC (bmr51351)
%                seqfil=gNhsqc; sfrq=799.73MHz; sw1=2400Hz; ni=160(States); dn2=N15
%
% Skipped (3D, out of current scope):
%   BMRB_TD003 : Bruker HNCACB 3D (bmr51259)
%   BMRB_TD006 : Varian HNCO NUS 3D (bmr51351)
%
% Fail-not-skip: all listed data is in the project inventory (Phase VI NUC-3).
%
% Usage:
%   addpath(genpath('src')); addpath('tests/smoke');
%   test_load_15n_smoke();

    fprintf('=== 15N Smoke Test (NUC-3) ===\n');

    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    extDir      = fullfile(projectRoot, 'data', 'external');

    nPass = 0;
    nFail = 0;

    %% ====================================================================
    %% Section 1: Bruker 2D 15N-HSQC
    %% ====================================================================
    fprintf('\n--- Section 1: Bruker 2D 15N-HSQC ---\n');

    brukerCases = {
        % { tag, relPath, F2_bf, F1_bf_lo, F1_bf_hi, nF2, nF1, sw1_lo, sw1_hi, fnmode1 }
        % F1_bf from acqu2s BF1: TD001/002=60.810645 MHz, TD004=91.174929 MHz  (±0.05 MHz)
        % sw1 from acqu2s SW_h: TD001=1824.82 Hz, TD002=1581.28 Hz, TD004=3190.81 Hz  (±10%)
        'BMRB_TD001', ...
            fullfile('bmrb_td_bmr50568', '600CP-uncleaved_Nhsqc', '600CP-uncleaved_Nhsqc'), ...
            600.13, 60.76, 60.86, 2048, 512, 1642, 2007, 'Echo-AntiEcho';
        'BMRB_TD002', ...
            fullfile('bmrb_td_bmr50569', '600CP-cleaved_Nhsqc', '600CP-cleaved_Nhsqc'), ...
            600.13, 60.76, 60.86, 1024, 256, 1423, 1740, 'Echo-AntiEcho';
        'BMRB_TD004', ...
            fullfile('bmrb_td_bmr51351', 'tsr3nc2_nhsqc_900_3', 'TSR3NC2', '3'), ...
            899.789, 91.12, 91.23, 1024, 384, 2872, 3510, 'Echo-AntiEcho';
    };

    for i = 1:size(brukerCases, 1)
        tag       = brukerCases{i,1};
        relPath   = brukerCases{i,2};
        bf2_exp   = brukerCases{i,3};
        bf1_lo    = brukerCases{i,4};
        bf1_hi    = brukerCases{i,5};
        nF2_exp   = brukerCases{i,6};
        nF1_exp   = brukerCases{i,7};
        sw1_lo    = brukerCases{i,8};
        sw1_hi    = brukerCases{i,9};
        fnmode1   = brukerCases{i,10};

        dataPath = fullfile(extDir, relPath);
        fprintf('[%d/3] %s\n', i, tag);

        if ~isfolder(dataPath)
            fprintf('  FAIL: data not found: %s\n', dataPath);
            nFail = nFail + 1;
            continue;
        end

        try
            nmrData = nmr.io.loadBruker(dataPath);

            % --- Vendor ---
            assert(strcmp(nmrData.info.vendor, 'Bruker'), ...
                '%s: vendor should be Bruker, got %s', tag, nmrData.info.vendor);

            % --- 2D ---
            assert(nmrData.raw.dim == 2, ...
                '%s: dim should be 2, got %d', tag, nmrData.raw.dim);

            % --- F2: 1H ---
            assert(strcmp(nmrData.params.nucleus, '1H'), ...
                '%s: F2 nucleus should be 1H, got %s', tag, nmrData.params.nucleus);
            assert(abs(nmrData.params.bf - bf2_exp) < 1.0, ...
                '%s: F2 BF1 should be ~%.2f MHz, got %.4f', tag, bf2_exp, nmrData.params.bf);
            assert(nmrData.params.npts == nF2_exp, ...
                '%s: npts (F2) should be %d, got %d', tag, nF2_exp, nmrData.params.npts);

            % --- F1: 15N ---
            assert(strcmp(nmrData.params.nucleus_f1, '15N'), ...
                '%s: F1 nucleus should be 15N, got %s', tag, nmrData.params.nucleus_f1);
            assert(nmrData.params.bf_f1 > bf1_lo && nmrData.params.bf_f1 < bf1_hi, ...
                '%s: F1 BF should be %.1f-%.1f MHz, got %.4f', ...
                tag, bf1_lo, bf1_hi, nmrData.params.bf_f1);
            assert(nmrData.params.ni_f1 == nF1_exp, ...
                '%s: ni_f1 should be %d, got %d', tag, nF1_exp, nmrData.params.ni_f1);
            assert(nmrData.params.sw_hz_f1 > sw1_lo && nmrData.params.sw_hz_f1 < sw1_hi, ...
                '%s: sw_hz_f1 should be %.0f-%.0f Hz, got %.2f', ...
                tag, sw1_lo, sw1_hi, nmrData.params.sw_hz_f1);
            assert(strcmp(nmrData.params.fnmode_f1, fnmode1), ...
                '%s: fnmode_f1 should be %s, got %s', ...
                tag, fnmode1, nmrData.params.fnmode_f1);

            % --- FID shape ---
            fidSz = size(nmrData.raw.fid);
            assert(fidSz(1) == nF2_exp, ...
                '%s: FID rows should be %d, got %d', tag, nF2_exp, fidSz(1));
            assert(fidSz(2) == nF1_exp, ...
                '%s: FID cols should be %d, got %d', tag, nF1_exp, fidSz(2));
            assert(~isreal(nmrData.raw.fid), '%s: FID should be complex', tag);
            assert(all(isfinite(nmrData.raw.fid(:))), ...
                '%s: FID must not contain Inf/NaN', tag);
            assert(max(abs(nmrData.raw.fid(:))) > 0, '%s: FID should not be all-zero', tag);

            % --- Processing state ---
            assert(~nmrData.proc.isFT,     '%s: should not be FT yet', tag);
            assert(~nmrData.proc.isPhased, '%s: should not be phased yet', tag);

            % --- GRPDLY correction ---
            assert(nmrData.proc.grpdly_corrected, ...
                '%s: GRPDLY correction should have been applied', tag);

            % --- Full structure validation ---
            nmr.io.validateNmrData(nmrData);

            fprintf('  PASS: F2=%s/%.2fMHz(%dx), F1=15N/%.4fMHz(%dx) fnmode=%s GRPDLY=%.2f\n', ...
                nmrData.params.nucleus, nmrData.params.bf, nmrData.params.npts, ...
                nmrData.params.bf_f1, nmrData.params.ni_f1, ...
                nmrData.params.fnmode_f1, nmrData.params.grpdly);
            nPass = nPass + 1;

        catch ME
            fprintf('  FAIL: %s\n', ME.message);
            nFail = nFail + 1;
        end
    end

    %% ====================================================================
    %% Section 2: Varian 2D 15N-HSQC
    %% ====================================================================
    fprintf('\n--- Section 2: Varian 2D 15N-HSQC ---\n');

    % BMRB_TD005: gNhsqc 800MHz, dn2=N15, dfrq2=81.0453 MHz
    td005Path = fullfile(extDir, 'bmrb_td_bmr51351', ...
        'tsr3nc_nhsqc_800_174', 'tsr3nc_20160820_01', 'gNhsqc_01.fid');
    tag = 'BMRB_TD005';
    fprintf('[1/1] %s\n', tag);

    if ~isfolder(td005Path)
        error('test:noData', ...  % fail-not-skip: data is in inventory
            '%s: Varian 15N-HSQC data not found: %s', tag, td005Path);
    end

    try
        nmrData = nmr.io.loadVarian(td005Path);

        % --- Vendor ---
        assert(strcmp(nmrData.info.vendor, 'Varian'), ...
            '%s: vendor should be Varian, got %s', tag, nmrData.info.vendor);

        % --- 2D ---
        assert(nmrData.raw.dim == 2, ...
            '%s: dim should be 2, got %d', tag, nmrData.raw.dim);

        % --- F2: 1H, ~800 MHz ---
        assert(strcmp(nmrData.params.nucleus, '1H'), ...
            '%s: F2 nucleus should be 1H, got %s', tag, nmrData.params.nucleus);
        assert(nmrData.params.bf > 798 && nmrData.params.bf < 802, ...
            '%s: F2 sfrq should be ~799.7 MHz, got %.4f', tag, nmrData.params.bf);
        assert(nmrData.params.sw_hz > 9000 && nmrData.params.sw_hz < 9400, ...
            '%s: F2 SW should be ~9191 Hz, got %.2f', tag, nmrData.params.sw_hz);

        % --- F1: 15N, ~81 MHz ---
        assert(strcmp(nmrData.params.nucleus_f1, '15N'), ...
            '%s: F1 nucleus should be 15N, got %s', tag, nmrData.params.nucleus_f1);
        assert(nmrData.params.bf_f1 > 80.95 && nmrData.params.bf_f1 < 81.15, ...
            '%s: F1 BF (15N@800) should be ~81.05 MHz, got %.4f', tag, nmrData.params.bf_f1);
        assert(nmrData.params.sw_hz_f1 > 2160 && nmrData.params.sw_hz_f1 < 2640, ...
            '%s: F1 SW should be ~2400 Hz (±10%%), got %.2f', tag, nmrData.params.sw_hz_f1);
        assert(nmrData.params.ni_f1 == 160, ...
            '%s: ni_f1 should be 160, got %d', tag, nmrData.params.ni_f1);
        assert(strcmp(nmrData.params.fnmode_f1, 'States'), ...
            '%s: fnmode_f1 should be States, got %s', tag, nmrData.params.fnmode_f1);

        % --- FID shape: 512 complex x 320 blocks (2*ni for States) ---
        fidSz = size(nmrData.raw.fid);
        assert(fidSz(1) == 512, ...
            '%s: FID rows (np/2) should be 512, got %d', tag, fidSz(1));
        assert(fidSz(2) == 320, ...
            '%s: FID cols (2*ni States) should be 320, got %d', tag, fidSz(2));
        assert(~isreal(nmrData.raw.fid), '%s: FID should be complex', tag);
        assert(all(isfinite(nmrData.raw.fid(:))), ...
            '%s: FID must not contain Inf/NaN', tag);
        assert(max(abs(nmrData.raw.fid(:))) > 0, '%s: FID should not be all-zero', tag);

        % --- Processing state ---
        assert(~nmrData.proc.isFT,     '%s: should not be FT yet', tag);
        assert(~nmrData.proc.isPhased, '%s: should not be phased yet', tag);

        % --- Full structure validation ---
        nmr.io.validateNmrData(nmrData);

        fprintf('  PASS: F2=%s/%.4fMHz(np/2=%d), F1=15N/%.4fMHz(ni=%d,mode=%s)\n', ...
            nmrData.params.nucleus, nmrData.params.bf, fidSz(1), ...
            nmrData.params.bf_f1, nmrData.params.ni_f1, nmrData.params.fnmode_f1);
        nPass = nPass + 1;

    catch ME
        fprintf('  FAIL: %s\n', ME.message);
        nFail = nFail + 1;
    end

    %% ====================================================================
    %% Note: 3D datasets skipped (out of current scope)
    %% ====================================================================
    fprintf('\n--- Skipped (3D, out of scope) ---\n');
    fprintf('  BMRB_TD003: Bruker HNCACB 3D (bmr51259) -- 3D not supported\n');
    fprintf('  BMRB_TD006: Varian HNCO NUS 3D (bmr51351) -- 3D+NUS not supported\n');

    %% ====================================================================
    %% Summary
    %% ====================================================================
    fprintf('\n=== 15N Smoke Test Summary ===\n');
    fprintf('  PASS: %d / FAIL: %d (Total 2D tests: %d)\n', nPass, nFail, nPass+nFail);
    if nFail > 0
        error('test:fail', '15N Smoke Test: %d test(s) failed', nFail);
    end
    fprintf('=== PASS (NUC-3: 15N verification complete) ===\n');
end
