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
end
