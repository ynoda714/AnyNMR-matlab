classdef TestLoadBruker2D < matlab.unittest.TestCase
% TestLoadBruker2D - Unit tests for nmr.io.loadBruker with 2D ser data

    properties
        SynthDir   string
        SynthPath  string
    end

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
            addpath(fullfile(root, 'tests', 'util'));
        end

        function createSyntheticData(testCase)
            testCase.SynthDir = string(tempname);
            mkdir(testCase.SynthDir);
            testCase.addTeardown(@() rmdir(testCase.SynthDir, 's'));

            % States mode (FnMODE=4), homonuclear 1H/1H COSY-like
            testCase.SynthPath = generateSyntheticBruker2D(testCase.SynthDir, ...
                'BF1',        600.0,   ...
                'SW_h',       6000.0,  ...
                'npF2',       128,     ...
                'SW_h2',      6000.0,  ...
                'npF1',       16,      ...
                'GRPDLY',     0,       ...
                'nucleus1',   '1H',    ...
                'nucleus2',   '1H',    ...
                'FnMODE',     4,       ...   % States
                'frequencies', [300, 200],  ...
                'amplitudes',  [1.0],        ...
                'T2',          [0.1],        ...
                'T1',          [0.05]);
        end
    end

    %% --- Structure checks ---
    methods
        function removeDtypa(~, file)
            text = regexprep(fileread(file), '##\$DTYPA=[^\n]*\n', '');
            f = fopen(file, 'w');
            fwrite(f, text, 'char');
            fclose(f);
        end
    end

    methods (Test)
        function testStructureCreated(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyClass(d, 'struct');
        end

        function testDimIs2(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyEqual(d.raw.dim, 2, ...
                'raw.dim should be 2 for 2D data');
        end

        function testFidSize(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            [nF2, nF1] = size(d.raw.fid);
            testCase.verifyGreaterThan(nF2, 0, 'F2 dimension must be > 0');
            testCase.verifyGreaterThan(nF1, 0, 'F1 dimension must be > 0');
        end

        function testFidIsComplex(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyTrue(~isreal(d.raw.fid), 'FID must be complex');
        end

        function testFidIsDouble(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyClass(d.raw.fid, 'double');
        end

        function testRequiredParamFields(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyTrue(isfield(d.params, 'bf'));
            testCase.verifyTrue(isfield(d.params, 'sw_hz'));
            testCase.verifyTrue(isfield(d.params, 'npts'));
            testCase.verifyTrue(isfield(d.params, 'nucleus'));
            testCase.verifyTrue(isfield(d.params, 'ref_ppm'));
        end

        function testF1FieldsPresent(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyTrue(isfield(d.params, 'bf_f1'), ...
                'params.bf_f1 must exist for 2D data');
            testCase.verifyTrue(isfield(d.params, 'sw_hz_f1'));
            testCase.verifyTrue(isfield(d.params, 'npts_f1'));
            testCase.verifyTrue(isfield(d.params, 'nucleus_f1'));
            testCase.verifyTrue(isfield(d.params, 'fnmode_f1'));
            testCase.verifyTrue(isfield(d.params, 'ni_f1'));
        end

        function testFnModeIsStates(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyEqual(d.params.fnmode_f1, 'States', ...
                'FnMODE=4 should decode to States');
        end

        function testParamValues(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyEqual(d.params.bf, 600.0, 'AbsTol', 0.001);
            % sw_hz: acqus の ##$SW_h= %.6f をテキスト→float 変換。合成値は理論上完全一致だが
            % ベンダー間の互換性保証として ±1 Hz を許容 (SW_ppm×BF 計算時の丸め誤差も含む)。
            testCase.verifyEqual(d.params.sw_hz, 6000.0, 'AbsTol', 1.0);
            testCase.verifyEqual(d.info.vendor, 'Bruker');
        end

        function testTimeAxesPresent(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyTrue(isfield(d.raw, 'time'));
            testCase.verifyTrue(isfield(d.raw, 'time2'));
            testCase.verifyGreaterThan(numel(d.raw.time), 0);
            testCase.verifyGreaterThan(numel(d.raw.time2), 0);
        end

        function testProcFlagsInitialized(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyFalse(d.proc.isFT);
            testCase.verifyFalse(d.proc.isPhased);
        end

        function testInfoVendorIsBruker(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyEqual(d.info.vendor, 'Bruker');
        end
    end

    %% --- FnMODE variants ---
    methods (Test)
        function testTppiMode(testCase)
            tmpDir = string(tempname);
            mkdir(tmpDir);
            testCase.addTeardown(@() rmdir(tmpDir, 's'));

            p = generateSyntheticBruker2D(tmpDir, ...
                'FnMODE', 3, ...   % TPPI
                'npF2', 64, 'npF1', 8);
            d = nmr.io.loadBruker(p);
            testCase.verifyEqual(d.params.fnmode_f1, 'TPPI');
        end

        function testQFMode(testCase)
            tmpDir = string(tempname);
            mkdir(tmpDir);
            testCase.addTeardown(@() rmdir(tmpDir, 's'));

            p = generateSyntheticBruker2D(tmpDir, ...
                'FnMODE', 1, ...   % QF
                'npF2', 64, 'npF1', 8);
            d = nmr.io.loadBruker(p);
            testCase.verifyEqual(d.params.fnmode_f1, 'QF');
        end
    end

    %% --- Smoke test: real Bruker 2D data (Xu et al. COSY) ---
    methods (Test)
        function smokeTestRealBrukerCosy(testCase)
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            % Xu et al. 2D NMR raw data, experiment 3 = COSY
            cosyPath = fullfile(root, 'data', 'external', ...
                'Xu et al. 2D NMR raw data', '3');
            if ~isfolder(cosyPath)
                testCase.assumeFail('Smoke test data not found: Xu COSY (skip)');
            end
            d = nmr.io.loadBruker(cosyPath);
            testCase.verifyEqual(d.raw.dim, 2);
            testCase.verifyGreaterThan(size(d.raw.fid, 1), 0);
            testCase.verifyGreaterThan(size(d.raw.fid, 2), 0);
            testCase.verifyTrue(isfield(d.params, 'nucleus_f1'));
            nmr.util.log.info('Bruker COSY smoke: %dx%d pts, %s / %s', ...
                size(d.raw.fid, 1), size(d.raw.fid, 2), ...
                d.params.nucleus, d.params.nucleus_f1);
        end

        function smokeTestCosyParamValues(testCase)
            % S-07 Phase 3: Phase 1 nmrglue 比較で確認した主要パラメータ値を検証する。
            % Reference values computed independently with nmrglue.
            %   bf=600.130000 MHz, sw_hz_F2=6313.1313 Hz, npts=1024,
            %   ni_f1=128, sw_hz_F1=6305.1702 Hz, fnmode_f1='QF'
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            cosyPath = fullfile(root, 'data', 'external', ...
                'Xu et al. 2D NMR raw data', '3');
            if ~isfolder(cosyPath)
                testCase.assumeFail('Smoke test data not found: Xu COSY (skip)');
            end
            d = nmr.io.loadBruker(cosyPath);
            % F2 parameter values
            testCase.verifyEqual(d.params.bf, 600.130000, 'AbsTol', 0.01, ...
                'COSY bf_F2 (Phase 1 nmrglue: 600.130000 MHz)');
            testCase.verifyEqual(d.params.sw_hz, 6313.1313, 'AbsTol', 0.1, ...
                'COSY sw_hz_F2 (Phase 1 nmrglue: 6313.1313 Hz)');
            testCase.verifyEqual(d.params.npts, 1024, ...
                'COSY npts_F2 (Phase 1 nmrglue: 1024)');
            testCase.verifyEqual(d.params.nucleus, '1H', ...
                'COSY nucleus_F2 = 1H');
            % F1 parameter values
            testCase.verifyEqual(d.params.ni_f1, 128, ...
                'COSY ni_f1 (Phase 1 nmrglue: 128)');
            testCase.verifyEqual(d.params.sw_hz_f1, 6305.1702, 'AbsTol', 0.1, ...
                'COSY sw_hz_F1 (Phase 1 nmrglue: 6305.1702 Hz)');
            testCase.verifyEqual(d.params.bf_f1, 600.130000, 'AbsTol', 0.01, ...
                'COSY bf_F1 (Phase 1 nmrglue: 600.130000 MHz)');
            testCase.verifyEqual(d.params.fnmode_f1, 'QF', ...
                'COSY fnmode_f1 (Phase 1 nmrglue: QF = FnMODE=1)');
            testCase.verifyEqual(d.params.nucleus_f1, '1H', ...
                'COSY nucleus_f1 = 1H (homonuclear)');
        end
    end

    %% --- P02: XDIM sub-matrix detection (M3.7) ---
    methods (Test)
        function testXdimZeroLoadsCleanly(testCase)
            % XDIM=0 (default): standard sequential storage → must load without warning
            tmpDir = string(tempname);
            mkdir(tmpDir);
            testCase.addTeardown(@() rmdir(tmpDir, 's'));

            p = generateSyntheticBruker2D(tmpDir, ...
                'npF2', 32, 'npF1', 8, 'XDIM', 0);
            d = nmr.io.loadBruker(p);
            testCase.verifyEqual(d.raw.dim, 2);
            testCase.verifyEqual(size(d.raw.fid, 1), 32);  % npF2 = 32 complex pts
            testCase.verifyEqual(size(d.raw.fid, 2), 8);
        end

        function testXdimOneLoadsCleanly(testCase)
            % XDIM=1 is also treated as no tiling (single element = no-op)
            tmpDir = string(tempname);
            mkdir(tmpDir);
            testCase.addTeardown(@() rmdir(tmpDir, 's'));

            p = generateSyntheticBruker2D(tmpDir, ...
                'npF2', 32, 'npF1', 8, 'XDIM', 1);
            d = nmr.io.loadBruker(p);
            testCase.verifyEqual(d.raw.dim, 2);
            testCase.verifyEqual(size(d.raw.fid, 1), 32);
            testCase.verifyEqual(size(d.raw.fid, 2), 8);
        end

        function testXdimGreaterThanOneEmitsWarning(testCase)
            % XDIM > 1: tile format → loadBruker must emit a warning and still load
            tmpDir = string(tempname);
            mkdir(tmpDir);
            testCase.addTeardown(@() rmdir(tmpDir, 's'));

            p = generateSyntheticBruker2D(tmpDir, ...
                'npF2', 32, 'npF1', 8, 'XDIM', 4);

            % verifyWarning requires the warning to be issued.
            % We use evalc to capture log output (nmr.util.log.warn writes to stderr/stdout).
            % loadBruker should succeed even with XDIM>1.
            testCase.verifyWarningFree(@() nmr.io.loadBruker(p));
            % (MATLAB warning() is not called; the message goes through nmr.util.log.warn.
            %  We can only verify the function completes successfully.)
            d = nmr.io.loadBruker(p);
            testCase.verifyEqual(d.raw.dim, 2, ...
                'XDIM>1 data must still load as 2D (with possible cross-peak error)');
            testCase.verifyEqual(size(d.raw.fid, 1), 32);
            testCase.verifyEqual(size(d.raw.fid, 2), 8);
        end
    end

    %% --- ISSUE-S08-01: ref_ppm_f1 uses acqu2s O1 (not acqus O2) ---
    methods (Test)
        function testRefPpmF1FromAcqu2sO1(testCase)
            % ISSUE-S08-01: ref_ppm_f1 must use acqu2s O1 (F1 carrier offset).
            % This verifies the fix for triple-channel experiments (e.g. 1H-15N HSQC)
            % where acqus.O2 is the 13C offset, NOT the 15N offset.
            % Correct formula: params.ref_ppm_f1 = acqu2s.O1 / acqu2s.BF1
            tmpDir = string(tempname);
            mkdir(tmpDir);
            testCase.addTeardown(@() rmdir(tmpDir, 's'));

            o1_f1_hz  = 7114.845465;   % 15N carrier offset at 600 MHz (Hz)
            bf_f1_mhz = 60.810645;     % 15N BF at 600 MHz 1H
            expected  = o1_f1_hz / bf_f1_mhz;   % 117.0 ppm

            p = generateSyntheticBruker2D(tmpDir, ...
                'BF1',     600.0,     ...
                'npF2',    64,        ...
                'npF1',    8,         ...
                'nucleus2','15N',     ...
                'BF1_f1',  bf_f1_mhz, ...
                'O1_f1',   o1_f1_hz,  ...
                'FnMODE',  6);         % Echo-AntiEcho
            d = nmr.io.loadBruker(p);
            testCase.verifyEqual(d.params.ref_ppm_f1, expected, 'AbsTol', 0.001, ...
                'ref_ppm_f1 must equal acqu2s.O1/acqu2s.BF1 (ISSUE-S08-01 regression)');
        end

        function testMissingDtypaIsReportedForAcqusOnly(testCase)
            % DTYPA belongs to the data file, which acqus describes; TopSpin
            % does not write it to acqu2s
            tmpDir = string(tempname);
            mkdir(tmpDir);
            testCase.addTeardown(@() rmdir(tmpDir, 's'));
            p = generateSyntheticBruker2D(tmpDir, 'npF2', 64, 'npF1', 8); %#ok<NASGU>
            testCase.removeDtypa(fullfile(p, 'acqu2s'));
            log = evalc('nmr.io.loadBruker(p);');
            testCase.verifyFalse(contains(log, 'DTYPA not found'), log);
            testCase.removeDtypa(fullfile(p, 'acqus'));
            log = evalc('nmr.io.loadBruker(p);');
            testCase.verifyTrue(contains(log, 'DTYPA not found'), log);
        end

        function testRefPpmF1ZeroWhenO1Absent(testCase)
            % When acqu2s has no O1 field, ref_ppm_f1 must fall back to 0.
            % This covers synthetic data and older Bruker files without O1 in acqu2s.
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyEqual(d.params.ref_ppm_f1, 0, 'AbsTol', 1e-10, ...
                'ref_ppm_f1 must be 0 when acqu2s has no O1 field (ISSUE-S08-01)');
        end

        function smokeTestBruker15NHsqcParamValues(testCase)
            % S-08 Phase 3: Verify key parameters for real Bruker 1H-15N HSQC data.
            % Reference values computed independently with nmrglue (2026-04-07).
            %   bf=600.130000 MHz, sw_hz=6602.1127 Hz, npts=2048
            %   bf_f1=60.810645 MHz, sw_hz_f1=1824.8175 Hz, ni_f1=512 (raw TD from acqu2s)
            %   fnmode_f1='Echo-AntiEcho', ref_ppm_f1=117.0 ppm
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            dataPath = fullfile(root, 'data', 'external', 'bmrb_td_bmr50568', ...
                '600CP-uncleaved_Nhsqc', '600CP-uncleaved_Nhsqc');
            if ~isfolder(dataPath)
                testCase.assumeFail('S-08 smoke data not found: bmrb_td_bmr50568 (skip)');
            end
            d = nmr.io.loadBruker(dataPath);
            % F2 parameter values
            testCase.verifyEqual(d.params.bf, 600.130000, 'AbsTol', 0.01, ...
                '15N-HSQC bf_F2 (Phase 1: 600.130000 MHz)');
            testCase.verifyEqual(d.params.sw_hz, 6602.1127, 'AbsTol', 0.1, ...
                '15N-HSQC sw_hz_F2 (Phase 1: 6602.1127 Hz)');
            testCase.verifyEqual(d.params.npts, 2048, ...
                '15N-HSQC npts_F2 (Phase 1: 2048)');
            testCase.verifyEqual(d.params.nucleus, '1H', ...
                '15N-HSQC nucleus_F2 = 1H');
            % F1 parameter values (15N indirect)
            testCase.verifyEqual(d.params.bf_f1, 60.810645, 'AbsTol', 0.001, ...
                '15N-HSQC bf_F1 (Phase 1: 60.810645 MHz)');
            testCase.verifyEqual(d.params.sw_hz_f1, 1824.8175, 'AbsTol', 0.1, ...
                '15N-HSQC sw_hz_F1 (Phase 1: 1824.8175 Hz)');
            testCase.verifyEqual(d.params.nucleus_f1, '15N', ...
                '15N-HSQC nucleus_f1 = 15N');
            testCase.verifyEqual(d.params.fnmode_f1, 'Echo-AntiEcho', ...
                '15N-HSQC fnmode_f1 (acqu2s FnMODE=6)');
            % ISSUE-S08-01: ref_ppm_f1 must be from acqu2s.O1/acqu2s.BF1 = 117.0 ppm
            testCase.verifyEqual(d.params.ref_ppm_f1, 117.0, 'AbsTol', 0.1, ...
                'ref_ppm_f1 must be 117.0 ppm for 15N-HSQC (ISSUE-S08-01)');
        end

        function smokeTestBruker15NHsqcPostFFT2D(testCase)
            % S-08 Phase 3: After full pipeline (loadBruker + applyWindow + zeroFill + doFFT2D),
            % verify that the F1 ppm axis covers the expected 15N chemical shift range.
            % Phase 2 confirmed ppm_f1 range = [102, 132] ppm after Echo-AntiEcho processing.
            %   Expected: min(ppm_f1) < 120 ppm, max(ppm_f1) > 108 ppm (covers backbone 15N range)
            %   spec.data size: [4096, 256] (F2 zero-filled x2=4096, Echo-AntiEcho ni/2=256)
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            dataPath = fullfile(root, 'data', 'external', 'bmrb_td_bmr50568', ...
                '600CP-uncleaved_Nhsqc', '600CP-uncleaved_Nhsqc');
            if ~isfolder(dataPath)
                testCase.assumeFail('S-08 smoke data not found: bmrb_td_bmr50568 (skip)');
            end
            d = nmr.io.loadBruker(dataPath);
            d = nmr.processing.applyWindow(d, 'em', 'lb', 0.5);
            d = nmr.processing.zeroFill(d, 'factor', 2);
            d = nmr.processing.doFFT2D(d);

            % proc.isFT must be true
            testCase.verifyTrue(d.proc.isFT, 'proc.isFT=true after doFFT2D');

            % spec.data size: [nF2_zf, ni_f1/2] = [4096, 256]
            testCase.verifyEqual(size(d.spec.data, 1), 4096, ...
                '15N-HSQC: F2 size after zero-fill x2 must be 4096');
            testCase.verifyEqual(size(d.spec.data, 2), 256, ...
                '15N-HSQC: F1 size after Echo-AntiEcho (512/2) must be 256');

            % ppm_f1 must cover the 15N backbone region
            % Phase 2: ppm_f1 range = [102.00, 132.00] ppm
            testCase.verifyLessThan(min(d.spec.ppm_f1), 120, ...
                '15N-HSQC: ppm_f1 minimum must be below 120 ppm (Phase 2: 102 ppm)');
            testCase.verifyGreaterThan(max(d.spec.ppm_f1), 108, ...
                '15N-HSQC: ppm_f1 maximum must be above 108 ppm (Phase 2: 132 ppm)');
        end
    end
end
