classdef TestLoadJeol2D < matlab.unittest.TestCase
% TestLoadJeol2D - Unit tests for nmr.io.loadJeol with 2D JDF data

    properties
        SynthDir  string
        SynthPath string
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

            % Synthetic 2D JDF: homonuclear 1H/1H COSY-like
            testCase.SynthPath = generateSyntheticJeol2D( ...
                testCase.SynthDir, ...
                'bf',      400.0,  ...
                'sw_hz',   4000.0, ...
                'nF2',     64,     ...
                'sw2_hz',  4000.0, ...
                'nF1',     16,     ...
                'nucleus',  '1H',  ...
                'nucleus2', '1H',  ...
                'frequencies', [200, 150], ...
                'amplitudes',  [1.0],      ...
                'T2', [0.1], 'T1', [0.05]);
        end
    end

    %% --- Structure checks ---
    methods (Test)
        function testStructureCreated(testCase)
            d = nmr.io.loadJeol(testCase.SynthPath);
            testCase.verifyClass(d, 'struct');
        end

        function testDimIs2(testCase)
            d = nmr.io.loadJeol(testCase.SynthPath);
            testCase.verifyEqual(d.raw.dim, 2, ...
                'raw.dim must be 2 for 2D JDF');
        end

        function testFidIs2DMatrix(testCase)
            d = nmr.io.loadJeol(testCase.SynthPath);
            testCase.verifyEqual(ndims(d.raw.fid), 2);
            [nF2, nF1] = size(d.raw.fid);
            testCase.verifyEqual(nF2, 64, 'nF2 (MOD_RETURN) should be 64');
            testCase.verifyEqual(nF1, 16, 'nF1 (Y_LOOP) should be 16');
        end

        function testFidIsComplex(testCase)
            d = nmr.io.loadJeol(testCase.SynthPath);
            testCase.verifyTrue(~isreal(d.raw.fid));
        end

        function testFidPhysicalValidity(testCase)
            % FID values must be finite and have non-zero energy.
            % This guard catches float-type mismatch bugs (e.g., float64 read
            % as float32 produces near-zero garbage values ~1e-20).
            d = nmr.io.loadJeol(testCase.SynthPath);
            fid = d.raw.fid;
            testCase.verifyTrue(all(isfinite(fid(:))), ...
                'raw.fid must not contain Inf or NaN');
            fidRms = rms(abs(fid(:)));
            testCase.verifyGreaterThan(fidRms, 1e-6, ...
                sprintf('raw.fid RMS=%.2e is suspiciously small (possible float type mismatch)', fidRms));
            testCase.verifyLessThan(fidRms, 1e6, ...
                sprintf('raw.fid RMS=%.2e is suspiciously large', fidRms));
        end

        function testRequiredParamFields(testCase)
            d = nmr.io.loadJeol(testCase.SynthPath);
            testCase.verifyTrue(isfield(d.params, 'bf'));
            testCase.verifyTrue(isfield(d.params, 'sw_hz'));
            testCase.verifyTrue(isfield(d.params, 'npts'));
            testCase.verifyTrue(isfield(d.params, 'nucleus'));
            testCase.verifyTrue(isfield(d.params, 'ref_ppm'));
        end

        function testF1FieldsPresent(testCase)
            d = nmr.io.loadJeol(testCase.SynthPath);
            testCase.verifyTrue(isfield(d.params, 'bf_f1'), ...
                'params.bf_f1 must exist for 2D data');
            testCase.verifyTrue(isfield(d.params, 'sw_hz_f1'));
            testCase.verifyTrue(isfield(d.params, 'npts_f1'));
            testCase.verifyTrue(isfield(d.params, 'ni_f1'));
            testCase.verifyTrue(isfield(d.params, 'nucleus_f1'));
            testCase.verifyTrue(isfield(d.params, 'fnmode_f1'));
        end

        function testF2ParamValues(testCase)
            d = nmr.io.loadJeol(testCase.SynthPath);
            testCase.verifyEqual(d.params.bf,    400.0, 'AbsTol', 0.001);
            % sw_hz: JDF バイナリの X_SWEEP (float64 LE) をそのまま読む。
            % 合成値は round-trip 完全一致のはずだが、実機 JDF のテキスト注釈由来の差異を考慮して ±1 Hz を許容。
            testCase.verifyEqual(d.params.sw_hz, 4000.0, 'AbsTol', 1.0);
            testCase.verifyEqual(d.params.nucleus, '1H');
        end

        function testF1ParamValues(testCase)
            d = nmr.io.loadJeol(testCase.SynthPath);
            % sw_hz_f1: F1 方向の Y_FREQ/Y_SWEEP を float64 バイナリから取得。
            % F1 軸はパラメータブロックが複数あるため ±1 Hz の保証幅を確保。
            testCase.verifyEqual(d.params.sw_hz_f1, 4000.0, 'AbsTol', 1.0);
            testCase.verifyEqual(d.params.nucleus_f1, '1H');
            testCase.verifyEqual(d.params.npts_f1, 16);
        end

        function testTimeAxesPresent(testCase)
            d = nmr.io.loadJeol(testCase.SynthPath);
            testCase.verifyTrue(isfield(d.raw, 'time'));
            testCase.verifyTrue(isfield(d.raw, 'time2'));
            testCase.verifyGreaterThan(numel(d.raw.time), 0);
            testCase.verifyGreaterThan(numel(d.raw.time2), 0);
        end

        function testInfoVendorIsJeol(testCase)
            d = nmr.io.loadJeol(testCase.SynthPath);
            testCase.verifyEqual(d.info.vendor, 'JEOL');
        end

        function testProcFlagsInitialized(testCase)
            d = nmr.io.loadJeol(testCase.SynthPath);
            testCase.verifyFalse(d.proc.isFT);
            testCase.verifyFalse(d.proc.isPhased);
        end

        function testFnModeHomonuclear(testCase)
            % JEOL Delta 2D uses QF (direct complex FFT) for all experiments
            % because each t1 increment is already stored as complex FID
            d = nmr.io.loadJeol(testCase.SynthPath);
            testCase.verifyEqual(d.params.fnmode_f1, 'QF');
        end
    end

    %% --- Smoke test: real JEOL 2D data ---
    methods (Test)
        function smokeTestRealJeolCosy(testCase)
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            % Look for JEOL COSY Rutin data
            % Note: data is double-nested: *Rutin*/*Rutin*/*COSY*.jdf
            cosyPattern = fullfile(root, 'data', 'external', ...
                '*Rutin*', '*Rutin*', '*COSY*.jdf');
            matches = dir(cosyPattern);
            if isempty(matches)
                testCase.assumeFail('Smoke test data not found: JEOL COSY (skip)');
            end
            cosyPath = fullfile(matches(1).folder, matches(1).name);
            d = nmr.io.loadJeol(cosyPath);
            testCase.verifyEqual(d.raw.dim, 2, ...
                'JEOL COSY JDF should be dim=2');
            testCase.verifyGreaterThan(size(d.raw.fid, 1), 0);
            testCase.verifyGreaterThan(size(d.raw.fid, 2), 0);
            testCase.verifyTrue(isfield(d.params, 'nucleus_f1'));
            nmr.util.log.info('JEOL COSY smoke: %dx%d pts, %s / %s', ...
                size(d.raw.fid, 1), size(d.raw.fid, 2), ...
                d.params.nucleus, d.params.nucleus_f1);
        end
    end

    %% --- BUG-02c: float64 2D synthetic round-trip (M4.6) ---
    methods (Test)
        function testFloat64FidLoadedWithNoNan(testCase)
            % Regression test for BUG-02: float64 2D JDF must be detected
            % and read correctly (not interpreted as float32 → NaN).
            fl64Dir = string(tempname); mkdir(fl64Dir);
            testCase.addTeardown(@() rmdir(fl64Dir, 's'));
            jdfPath64 = generateSyntheticJeol2D(fl64Dir, ...
                'bf', 400.0, 'sw_hz', 4000.0, 'nF2', 64, ...
                'sw2_hz', 4000.0, 'nF1', 8, ...
                'nucleus', '1H', 'nucleus2', '1H', ...
                'frequencies', [150, 100], 'amplitudes', [1.0], ...
                'T2', [0.1], 'T1', [0.05], ...
                'dtype', 'float64');
            d = nmr.io.loadJeol(jdfPath64);
            testCase.verifyEqual(sum(~isfinite(d.raw.fid(:))), 0, ...
                'float64 2D JDF must not produce NaN/Inf in raw.fid');
        end

        function testFloat64FidDtypeRecorded(testCase)
            fl64Dir = string(tempname); mkdir(fl64Dir);
            testCase.addTeardown(@() rmdir(fl64Dir, 's'));
            jdfPath64 = generateSyntheticJeol2D(fl64Dir, ...
                'bf', 400.0, 'sw_hz', 4000.0, 'nF2', 32, ...
                'sw2_hz', 4000.0, 'nF1', 8, ...
                'nucleus', '1H', 'nucleus2', '1H', ...
                'frequencies', [100, 80], 'amplitudes', [1.0], ...
                'T2', [0.1], 'T1', [0.05], ...
                'dtype', 'float64');
            d = nmr.io.loadJeol(jdfPath64);
            testCase.verifyTrue(isfield(d.params, 'dtype_2d'), ...
                'params.dtype_2d must be set by loadJeol for 2D data');
            testCase.verifyEqual(d.params.dtype_2d, 'float64', ...
                'dtype_2d should be ''float64'' for this synthetic file');
        end

        function testFloat32FidDtypeRecorded(testCase)
            % Default float32 2D should also record dtype_2d = 'float32'
            d = nmr.io.loadJeol(testCase.SynthPath);
            testCase.verifyTrue(isfield(d.params, 'dtype_2d'), ...
                'params.dtype_2d must be set for float32 2D data too');
            testCase.verifyEqual(d.params.dtype_2d, 'float32');
        end
    end
end
