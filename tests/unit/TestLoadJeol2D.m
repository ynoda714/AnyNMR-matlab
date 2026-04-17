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

            % --- structure ---
            testCase.verifyEqual(d.raw.dim, 2, ...
                'JEOL COSY JDF should be dim=2');
            testCase.verifyGreaterThan(size(d.raw.fid, 1), 0);
            testCase.verifyGreaterThan(size(d.raw.fid, 2), 0);
            testCase.verifyTrue(isfield(d.params, 'nucleus_f1'));

            % --- parameter values (Rutin 400 MHz DMSO-d6 COSY, NUC-A8) ---
            % bf: JNM-ECZ400S, x_freq/1e6 = 399.782 MHz
            testCase.verifyEqual(d.params.bf,     400.0, 'AbsTol', 1.0, ...
                'COSY F2 BF should be ~400 MHz');
            % Homonuclear COSY: F1 BF == F2 BF (both 1H)
            testCase.verifyEqual(d.params.bf_f1,  400.0, 'AbsTol', 1.0, ...
                'COSY F1 BF should be ~400 MHz (homonuclear)');
            testCase.verifyEqual(d.params.nucleus,    '1H', ...
                'COSY F2 nucleus must be 1H');
            testCase.verifyEqual(d.params.nucleus_f1, '1H', ...
                'COSY F1 nucleus must be 1H (homonuclear)');
            % Rutin COSY: x_points=5120, y_points=512
            testCase.verifyEqual(d.params.npts,    5120, ...
                'COSY F2 npts must be 5120');
            testCase.verifyEqual(d.params.npts_f1,  512, ...
                'COSY F1 npts must be 512');
            testCase.verifyEqual(size(d.raw.fid, 1), 5120);
            testCase.verifyEqual(size(d.raw.fid, 2),  512);

            nmr.util.log.info('JEOL COSY smoke: %dx%d pts, %s / %s, bf=%.2f / %.2f MHz', ...
                size(d.raw.fid, 1), size(d.raw.fid, 2), ...
                d.params.nucleus, d.params.nucleus_f1, ...
                d.params.bf, d.params.bf_f1);
        end

        function smokeTestRealJeolHsqcParams(testCase)
            % NUC-A8 Phase 3: parameter value verification for real JEOL HSQC
            % Rutin 400 MHz DMSO-d6 (JNM-ECZ400S/L1)
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            hsqcPattern = fullfile(root, 'data', 'external', ...
                '*Rutin*', '*Rutin*', '*HSQC*.jdf');
            matches = dir(hsqcPattern);
            if isempty(matches)
                testCase.assumeFail('Smoke test data not found: JEOL HSQC (skip)');
            end
            hsqcPath = fullfile(matches(1).folder, matches(1).name);
            d = nmr.io.loadJeol(hsqcPath);

            % --- structure ---
            testCase.verifyEqual(d.raw.dim, 2, 'HSQC must be dim=2');
            testCase.verifyTrue(isfield(d.params, 'nucleus_f1'));

            % --- parameter values ---
            % F2 (1H direct): bf ~400 MHz
            testCase.verifyEqual(d.params.bf,     400.0, 'AbsTol', 1.0, ...
                'HSQC F2 BF should be ~400 MHz');
            % F1 (13C indirect): bf ~100.5 MHz  (x_freq / gamma ratio)
            testCase.verifyEqual(d.params.bf_f1, 100.5, 'AbsTol', 1.0, ...
                'HSQC F1 BF should be ~100.5 MHz (13C)');
            testCase.verifyEqual(d.params.nucleus,    '1H',  ...
                'HSQC F2 nucleus must be 1H');
            testCase.verifyEqual(d.params.nucleus_f1, '13C', ...
                'HSQC F1 nucleus must be 13C');
            % Rutin HSQC: x_points=4096, y_points=512
            testCase.verifyEqual(d.params.npts,    4096, ...
                'HSQC F2 npts must be 4096');
            testCase.verifyEqual(d.params.npts_f1,  512, ...
                'HSQC F1 npts must be 512');
            testCase.verifyEqual(size(d.raw.fid, 1), 4096);
            testCase.verifyEqual(size(d.raw.fid, 2),  512);

            nmr.util.log.info('JEOL HSQC smoke: %dx%d pts, %s / %s, bf=%.2f / %.2f MHz', ...
                size(d.raw.fid, 1), size(d.raw.fid, 2), ...
                d.params.nucleus, d.params.nucleus_f1, ...
                d.params.bf, d.params.bf_f1);
        end

        function smokeTestRealJeolHmbcParams(testCase)
            % 2D-8 Phase 3: parameter value verification for real JEOL HMBC
            % Rutin 400 MHz DMSO-d6 (JNM-ECZ400S/L1, J004)
            % F2=1H @ 399.78 MHz, F1=13C @ 100.53 MHz
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            hmbcPattern = fullfile(root, 'data', 'external', ...
                '*Rutin*', '*Rutin*', '*HMBC*.jdf');
            matches = dir(hmbcPattern);
            if isempty(matches)
                testCase.assumeFail('Smoke test data not found: JEOL HMBC (skip)');
            end
            hmbcPath = fullfile(matches(1).folder, matches(1).name);
            d = nmr.io.loadJeol(hmbcPath);

            % --- structure ---
            testCase.verifyEqual(d.raw.dim, 2, 'HMBC must be dim=2');
            testCase.verifyTrue(isfield(d.params, 'nucleus_f1'));

            % --- parameter values ---
            % F2 (1H direct): bf ~400 MHz
            testCase.verifyEqual(d.params.bf,     400.0, 'AbsTol', 1.0, ...
                'HMBC F2 BF should be ~400 MHz');
            % F1 (13C indirect): bf ~100.5 MHz
            testCase.verifyEqual(d.params.bf_f1, 100.5, 'AbsTol', 1.0, ...
                'HMBC F1 BF should be ~100.5 MHz (13C)');
            testCase.verifyEqual(d.params.nucleus,    '1H',  ...
                'HMBC F2 nucleus must be 1H');
            testCase.verifyEqual(d.params.nucleus_f1, '13C', ...
                'HMBC F1 nucleus must be 13C');
            % Rutin HMBC (J004): x_points=4096, y_points=512
            testCase.verifyEqual(d.params.npts,    4096, ...
                'HMBC F2 npts must be 4096');
            testCase.verifyEqual(d.params.npts_f1,  512, ...
                'HMBC F1 npts must be 512');
            testCase.verifyEqual(size(d.raw.fid, 1), 4096);
            testCase.verifyEqual(size(d.raw.fid, 2),  512);
            % Heteronuclear check: F1 BF must differ from F2 BF by > 10 MHz
            testCase.verifyGreaterThan(abs(d.params.bf_f1 - d.params.bf), 10.0, ...
                'HMBC: bf_f1 and bf must differ (heteronuclear)');

            nmr.util.log.info('JEOL HMBC smoke: %dx%d pts, %s / %s, bf=%.2f / %.2f MHz', ...
                size(d.raw.fid, 1), size(d.raw.fid, 2), ...
                d.params.nucleus, d.params.nucleus_f1, ...
                d.params.bf, d.params.bf_f1);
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

    %% --- JEOL-FID-01: conjugate correction effect in 2D (NUC-A8) ---
    methods (Test)
        function testJeolFid01ConjugateIn2D(testCase)
            % JEOL-FID-01: loadJeol applies conj(fidMatrix) to correct the
            % inverted imaginary sign convention used by JEOL Delta instruments
            % (real instrument stores imag = -sin instead of +sin).
            %
            % This test uses generateSyntheticJeol2D with nativeSign=true, which
            % writes conj(fidMatrix) to the file to simulate the actual JEOL
            % on-disk layout.  After loadJeol (which applies conj()) and doFFT2D
            % (QF mode), the dominant F1 peak must appear at a POSITIVE Hz value.
            %
            % Without the conj() in loadJeol, the peak would appear at -f1Sig Hz.
            synthDir = string(tempname); mkdir(synthDir);
            testCase.addTeardown(@() rmdir(synthDir, 's'));

            f1Sig = 100;   % Hz in F1 — positive frequency
            f2Sig = 200;   % Hz in F2
            swF1  = 500;
            swF2  = 2000;
            nF2   = 128;
            nF1   = 16;

            jdfPath = generateSyntheticJeol2D(synthDir, ...
                'bf', 400.0, 'sw_hz', swF2, 'nF2', nF2, ...
                'sw2_hz', swF1, 'nF1', nF1, ...
                'nucleus', '1H', 'nucleus2', '1H', ...
                'frequencies', [f2Sig, f1Sig], 'amplitudes', [1.0], ...
                'T2', [0.1], 'T1', [0.05], ...
                'nativeSign', true);   % <- simulate JEOL-FID-01 inverted imag

            d   = nmr.io.loadJeol(jdfPath);
            out = nmr.processing.doFFT2D(d, 'firstPointCorr', false);

            absSpec = abs(out.spec.data);

            % F1 peak position: with JEOL-FID-01 correction, peak must be at
            % +f1Sig Hz (positive).  Without conj() correction, the peak would
            % appear at -f1Sig Hz.
            [~, idxF1] = max(max(absSpec, [], 1));
            peakHz_F1 = out.spec.hz_f1(idxF1);
            binF1 = swF1 / nF1;

            testCase.verifyGreaterThan(peakHz_F1, 0, ...
                sprintf(['JEOL-FID-01: F1 peak must be at positive Hz (conjugate ' ...
                    'correction required). Got %.1f Hz'], peakHz_F1));
            testCase.verifyEqual(peakHz_F1, f1Sig, 'AbsTol', binF1 * 1.5, ...
                sprintf('JEOL-FID-01: F1 peak at %.1f Hz (expected %.1f Hz)', ...
                    peakHz_F1, f1Sig));
        end
    end

    %% --- Y_OFFSET fallback for homonuclear 2D (NUC-A8) ---
    methods (Test)
        function testYOffsetNanFallbackHomonuclear(testCase)
            % When Y_OFFSET is absent from the JDF header (NaN), and F1/F2
            % nuclei are identical (homonuclear), buildJeol2D falls back to
            % using the F2 BF as bf_f1.
            %
            % Scientific rationale: In a homonuclear COSY, both F1 and F2 are
            % acquired at the same Larmor frequency.  JEOL Delta sometimes omits
            % Y_OFFSET for homonuclear experiments.  The fallback bf_f1 = bf is
            % physically correct.  nmr.util.log.warn() is emitted (fprintf-based,
            % not a MATLAB warning() call, so verifyWarning does not apply).
            synthDir = string(tempname); mkdir(synthDir);
            testCase.addTeardown(@() rmdir(synthDir, 's'));

            bf = 400.0;
            jdfPath = generateSyntheticJeol2D(synthDir, ...
                'bf', bf, 'sw_hz', 4000.0, 'nF2', 32, ...
                'bf2_hz', NaN, ...    % <- omit Y_OFFSET block from file
                'sw2_hz', 4000.0, 'nF1', 8, ...
                'nucleus', '1H', 'nucleus2', '1H', ...
                'frequencies', [100, 80], 'amplitudes', [1.0], ...
                'T2', [0.1], 'T1', [0.05]);

            d = nmr.io.loadJeol(jdfPath);

            testCase.verifyEqual(d.params.bf_f1, bf, 'AbsTol', 0.001, ...
                sprintf(['Y_OFFSET absent: bf_f1 should fall back to bf=%.4f MHz ' ...
                    '(homonuclear). Got %.4f MHz'], bf, d.params.bf_f1));
            testCase.verifyEqual(d.params.nucleus_f1, '1H', ...
                'Homonuclear fallback: nucleus_f1 should be same as F2 nucleus');
        end
    end
end
