classdef TestLoadVarian < matlab.unittest.TestCase
% TestLoadVarian - Unit tests for nmr.io.loadVarian using synthetic data
%
% Usage:
%   results = runtests('TestLoadVarian');

    properties
        SynthDir   string
        SynthPath  string
        SynthOpts  struct
    end

    methods (TestClassSetup)
        function setupPaths(testCase)
            addpath(genpath(fullfile(fileparts(fileparts(fileparts( ...
                mfilename('fullpath')))), 'src')));
            addpath(fullfile(fileparts(fileparts(mfilename('fullpath'))), 'util'));
        end

        function createSyntheticData(testCase)
            testCase.SynthDir = string(tempname);
            mkdir(testCase.SynthDir);
            testCase.addTeardown(@() rmdir(testCase.SynthDir, 's'));

            testCase.SynthOpts = struct();
            testCase.SynthOpts.sfrq       = 400.0;
            testCase.SynthOpts.sw         = 4000.0;
            testCase.SynthOpts.npComplex  = 1024;
            testCase.SynthOpts.frequencies = [100, 250];
            testCase.SynthOpts.amplitudes  = [1.0, 0.5];
            testCase.SynthOpts.T2          = [0.5, 0.3];

            testCase.SynthPath = generateSyntheticVarian(testCase.SynthDir, ...
                'sfrq', 400.0, 'sw', 4000.0, 'npComplex', 1024, ...
                'frequencies', [100, 250], 'amplitudes', [1.0, 0.5], ...
                'T2', [0.5, 0.3]);
        end
    end

    %% --- Required Fields ---
    methods (Test)
        function testStructureCreated(testCase)
            nmrData = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyClass(nmrData, 'struct');
        end

        function testRequiredRawFields(testCase)
            nmrData = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyTrue(isfield(nmrData.raw, 'fid'));
            testCase.verifyTrue(isfield(nmrData.raw, 'dim'));
            testCase.verifyTrue(isfield(nmrData.raw, 'time'));
        end

        function testRequiredParamFields(testCase)
            nmrData = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyTrue(isfield(nmrData.params, 'bf'));
            testCase.verifyTrue(isfield(nmrData.params, 'sw_hz'));
            testCase.verifyTrue(isfield(nmrData.params, 'npts'));
            testCase.verifyTrue(isfield(nmrData.params, 'nucleus'));
            testCase.verifyTrue(isfield(nmrData.params, 'ref_ppm'));
        end

        function testRequiredProcFields(testCase)
            nmrData = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyFalse(nmrData.proc.isFT);
            testCase.verifyFalse(nmrData.proc.isPhased);
        end

        function testRequiredInfoFields(testCase)
            nmrData = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyEqual(nmrData.info.vendor, 'Varian');
            testCase.verifyTrue(isfield(nmrData.info, 'source_path'));
        end
    end

    %% --- Parameter Values ---
    methods (Test)
        function testObservationFrequency(testCase)
            nmrData = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyEqual(nmrData.params.bf, 400.0, 'AbsTol', 1e-6);
        end

        function testSweepWidth(testCase)
            nmrData = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyEqual(nmrData.params.sw_hz, 4000.0, 'AbsTol', 1e-6);
        end

        function testComplexPoints(testCase)
            nmrData = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyEqual(nmrData.params.npts, 1024);
        end

        function testNucleusNormalized(testCase)
            nmrData = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyEqual(nmrData.params.nucleus, '1H');
        end

        function testRefPpmZero(testCase)
            nmrData = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyEqual(nmrData.params.ref_ppm, 0);
        end
    end

    %% --- FID Data Integrity ---
    methods (Test)
        function testFidDimensions(testCase)
            nmrData = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifySize(nmrData.raw.fid, [1024, 1]);
        end

        function testFidIsComplex(testCase)
            nmrData = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyTrue(~isreal(nmrData.raw.fid));
        end

        function testFidType(testCase)
            nmrData = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyClass(nmrData.raw.fid, 'double');
        end

        function testFidNotAllZero(testCase)
            nmrData = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyGreaterThan(max(abs(nmrData.raw.fid)), 0);
        end

        function testTimeAxis(testCase)
            nmrData = nmr.io.loadVarian(testCase.SynthPath);
            expectedAt = 1024 / 4000;
            testCase.verifyEqual(nmrData.raw.time(1), 0, 'AbsTol', 1e-10);
            testCase.verifyEqual(nmrData.raw.time(end), expectedAt, 'RelTol', 1e-6);
            testCase.verifyLength(nmrData.raw.time, 1024);
        end
    end

    %% --- Error Handling ---
    methods (Test)
        function testErrorOnMissingFolder(testCase)
            testCase.verifyError( ...
                @() nmr.io.loadVarian('/nonexistent/path'), ...
                'nmr:io:loadVarian:notFound');
        end

        function testErrorOnMissingFid(testCase)
            emptyDir = fullfile(testCase.SynthDir, 'empty.fid');
            mkdir(emptyDir);
            fclose(fopen(fullfile(emptyDir, 'procpar'), 'w'));
            testCase.verifyError( ...
                @() nmr.io.loadVarian(emptyDir), ...
                'nmr:io:loadVarian:noFid');
        end
    end

    %% --- Synthetic Signal Verification ---
    methods (Test)
        function testKnownSignalRecovery(testCase)
            % Verify that the loaded FID matches the known synthetic signal
            nmrData = nmr.io.loadVarian(testCase.SynthPath);

            npts = testCase.SynthOpts.npComplex;
            sw   = testCase.SynthOpts.sw;
            t    = linspace(0, npts/sw, npts)';

            expected = zeros(npts, 1);
            for k = 1:numel(testCase.SynthOpts.frequencies)
                expected = expected + testCase.SynthOpts.amplitudes(k) * ...
                    exp(1i * 2 * pi * testCase.SynthOpts.frequencies(k) * t) .* ...
                    exp(-t / testCase.SynthOpts.T2(k));
            end

            % float32 round-trip introduces ~1e-7 relative error
            testCase.verifyEqual(nmrData.raw.fid, expected, 'RelTol', 1e-5);
        end
    end

    %% --- P07 / P08 fixes (M3.7 Step 3) ---
    methods (Test)
        function testTempKelvinConversion(testCase)
            % P07: synthetic procpar has temp=25 (deg C); must be converted to K
            nmrData = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyTrue(isfield(nmrData.params, 'temp'), ...
                'params.temp should be present when procpar contains temp');
            testCase.verifyEqual(nmrData.params.temp, 25 + 273.15, 'AbsTol', 1e-6, ...
                'temp 25 deg C should be stored as 298.15 K');
        end

        function testGrpdlyCorrectedPresent(testCase)
            % P08: proc.grpdly_corrected must be explicitly set to false for Varian
            nmrData = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyTrue(isfield(nmrData.proc, 'grpdly_corrected'), ...
                'proc.grpdly_corrected field must exist (Varian parity with Bruker/JEOL)');
            testCase.verifyFalse(nmrData.proc.grpdly_corrected, ...
                'Varian has no digital filter delay; grpdly_corrected must be false');
        end
    end

    %% --- P11: array experiment 2D mis-classification guard (M3.7 Step 5) ---
    methods (Test)
        function testArrayExperimentTreatedAs1D(testCase)
            % nblocks=4, ni absent (defaults to 1) → must be treated as 1D.
            % The old dead-code condition `(nblocks>1) && (ni>1 || nblocks>1)`
            % would always classify this as 2D (wrong); the P11 fix requires ni>1.
            arrDir = string(tempname); mkdir(arrDir);
            testCase.addTeardown(@() rmdir(arrDir, 's'));
            sp = generateSyntheticVarian(arrDir, ...
                'sfrq', 400.0, 'sw', 4000.0, 'npComplex', 256, ...
                'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.5], ...
                'nblocks', 4);   % 4 blocks, no ni/sw1 in procpar → array experiment
            d = nmr.io.loadVarian(sp);
            testCase.verifyEqual(d.raw.dim, 1, ...
                'Array experiment (nblocks>1, ni=1) must be treated as 1D (raw.dim=1)');
        end
    end

    %% --- BUG-01b: int32 FID round-trip (M4.6) ---
    methods (Test)
        function testInt32FidLoadedWithNoNan(testCase)
            % Regression test for BUG-01: status S_32=1/S_FLOAT=0 must be
            % read as int32, not float32 (float32 misread produces NaN).
            int32Dir = string(tempname); mkdir(int32Dir);
            testCase.addTeardown(@() rmdir(int32Dir, 's'));
            sp = generateSyntheticVarian(int32Dir, ...
                'sfrq', 500.0, 'sw', 5000.0, 'npComplex', 512, ...
                'frequencies', [200], 'amplitudes', [1.0], 'T2', [0.3], ...
                'dtype', 'int32');
            d = nmr.io.loadVarian(sp);
            testCase.verifyEqual(sum(~isfinite(d.raw.fid(:))), 0, ...
                'int32 FID must not contain NaN/Inf after loading');
        end

        function testInt32FidIsComplex(testCase)
            int32Dir = string(tempname); mkdir(int32Dir);
            testCase.addTeardown(@() rmdir(int32Dir, 's'));
            sp = generateSyntheticVarian(int32Dir, ...
                'sfrq', 500.0, 'sw', 5000.0, 'npComplex', 256, ...
                'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.3], ...
                'dtype', 'int32');
            d = nmr.io.loadVarian(sp);
            testCase.verifyTrue(~isreal(d.raw.fid), ...
                'int32 FID must be returned as complex double');
        end

        function testInt32FidRoundTrip(testCase)
            % Verify FID values match within int32 quantization tolerance.
            int32Dir = string(tempname); mkdir(int32Dir);
            testCase.addTeardown(@() rmdir(int32Dir, 's'));
            freq = 300; amp = 1000; T2 = 0.4; sw = 4000; npts = 512;
            sp = generateSyntheticVarian(int32Dir, ...
                'sfrq', 400.0, 'sw', sw, 'npComplex', npts, ...
                'frequencies', freq, 'amplitudes', amp, 'T2', T2, ...
                'dtype', 'int32');
            d = nmr.io.loadVarian(sp);
            t = linspace(0, npts/sw, npts)';
            expected = amp * exp(1i*2*pi*freq*t) .* exp(-t/T2);
            % int32: quantization step is 1 LSB, so AbsTol=1.0 covers max complex
            % error of sqrt(0.5^2+0.5^2) ~= 0.71 per sample.
            testCase.verifyEqual(d.raw.fid, expected, 'AbsTol', 1.0, ...
                'int32 round-trip error too large');
        end
    end

    %% --- D1, pw, flip_angle, reffrq (ADR-014, S-02 Phase 3) ---
    methods (Test)
        function testD1Parameter(testCase)
            % ADR-014: d1 from procpar must be stored as params.d1 (s)
            d1Dir = string(tempname); mkdir(d1Dir);
            testCase.addTeardown(@() rmdir(d1Dir, 's'));
            sp = generateSyntheticVarian(d1Dir, ...
                'sfrq', 500.0, 'sw', 6000.0, 'npComplex', 1024, ...
                'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.5], ...
                'd1', 1.5);
            d = nmr.io.loadVarian(sp);
            testCase.verifyTrue(isfield(d.params, 'd1'), ...
                'params.d1 must be present when d1 is in procpar');
            testCase.verifyEqual(d.params.d1, 1.5, 'AbsTol', 1e-9, ...
                'd1 must equal procpar d1 value (s)');
        end

        function testPwParameter(testCase)
            % ADR-014: pw from procpar must be stored as params.pw (us)
            pwDir = string(tempname); mkdir(pwDir);
            testCase.addTeardown(@() rmdir(pwDir, 's'));
            sp = generateSyntheticVarian(pwDir, ...
                'sfrq', 500.0, 'sw', 6000.0, 'npComplex', 1024, ...
                'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.5], ...
                'pw', 8.0);
            d = nmr.io.loadVarian(sp);
            testCase.verifyTrue(isfield(d.params, 'pw'), ...
                'params.pw must be present when pw is in procpar');
            testCase.verifyEqual(d.params.pw, 8.0, 'AbsTol', 1e-9, ...
                'pw must equal procpar pw value (us)');
        end

        function testFlipAngle90deg(testCase)
            % ADR-014: flip_angle = pw/pw90*90. pw=pw90 -> 90 deg
            faDir = string(tempname); mkdir(faDir);
            testCase.addTeardown(@() rmdir(faDir, 's'));
            sp = generateSyntheticVarian(faDir, ...
                'sfrq', 500.0, 'sw', 6000.0, 'npComplex', 1024, ...
                'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.5], ...
                'pw', 9.0, 'pw90', 9.0);
            d = nmr.io.loadVarian(sp);
            testCase.verifyTrue(isfield(d.params, 'flip_angle'), ...
                'params.flip_angle must be present when pw and pw90 are in procpar');
            testCase.verifyEqual(d.params.flip_angle, 90.0, 'AbsTol', 1e-9, ...
                'flip_angle must be 90 when pw == pw90');
        end

        function testFlipAngle45deg(testCase)
            % ADR-014: flip_angle = pw/pw90*90. pw=pw90/2 -> 45 deg
            faDir = string(tempname); mkdir(faDir);
            testCase.addTeardown(@() rmdir(faDir, 's'));
            sp = generateSyntheticVarian(faDir, ...
                'sfrq', 500.0, 'sw', 6000.0, 'npComplex', 1024, ...
                'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.5], ...
                'pw', 4.5, 'pw90', 9.0);
            d = nmr.io.loadVarian(sp);
            testCase.verifyEqual(d.params.flip_angle, 45.0, 'AbsTol', 1e-9, ...
                'flip_angle must be 45 when pw = pw90/2');
        end

        function testFlipAngleAbsentWhenPw90Missing(testCase)
            % ADR-014: flip_angle must NOT be set when pw90 is absent
            sp = testCase.SynthPath;  % default generator: no pw/pw90
            d = nmr.io.loadVarian(sp);
            testCase.verifyFalse(isfield(d.params, 'flip_angle'), ...
                'params.flip_angle must not be set when pw90 is absent from procpar');
        end

        function testRefPpmFromReffrq(testCase)
            % ref_ppm=(sfrq-reffrq)/sfrq*1e6. reffrq close to sfrq -> small ppm offset.
            rfDir = string(tempname); mkdir(rfDir);
            testCase.addTeardown(@() rmdir(rfDir, 's'));
            sfrq = 499.828391;
            % 4.7 ppm -> reffrq = sfrq * (1 - 4.7e-6)
            reffrq = sfrq * (1 - 4.7e-6);
            sp = generateSyntheticVarian(rfDir, ...
                'sfrq', sfrq, 'sw', 6000.0, 'npComplex', 1024, ...
                'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.5], ...
                'reffrq', reffrq);
            d = nmr.io.loadVarian(sp);
            testCase.verifyEqual(d.params.ref_ppm, 4.7, 'AbsTol', 1e-4, ...
                'ref_ppm must equal (sfrq-reffrq)/sfrq*1e6 when reffrq is in procpar');
        end
    end

    %% --- NUC-A5: 31P nucleus (synthetic, dtype=int32) ---
    methods (Test)
        function testP31NucleusNormalized(testCase)
            % Varian stores 31P as 'P31'; loadVarian must normalize to '31P'.
            p31Dir = string(tempname); mkdir(p31Dir);
            testCase.addTeardown(@() rmdir(p31Dir, 's'));
            sp = generateSyntheticVarian(p31Dir, ...
                'sfrq', 242.87, 'sw', 15122.9, 'npComplex', 256, ...
                'frequencies', [500], 'amplitudes', [1.0], 'T2', [0.3], ...
                'nucleus', 'P31', 'dtype', 'int32');
            d = nmr.io.loadVarian(sp);
            testCase.verifyEqual(d.params.nucleus, '31P', ...
                'Varian P31 must be normalized to 31P in params.nucleus');
        end

        function testP31BfMatchesSfrq(testCase)
            % bf must equal sfrq exactly (within float precision).
            % 31P at 600 MHz proton field -> sfrq ~ 242.87 MHz.
            p31Dir = string(tempname); mkdir(p31Dir);
            testCase.addTeardown(@() rmdir(p31Dir, 's'));
            sp = generateSyntheticVarian(p31Dir, ...
                'sfrq', 242.87, 'sw', 15122.9, 'npComplex', 256, ...
                'frequencies', [500], 'amplitudes', [1.0], 'T2', [0.3], ...
                'nucleus', 'P31', 'dtype', 'int32');
            d = nmr.io.loadVarian(sp);
            testCase.verifyEqual(d.params.bf, 242.87, 'AbsTol', 1e-6, ...
                'bf must equal sfrq (AbsTol=1e-6 MHz, consistent with testObservationFrequency)');
        end

        function testP31SwHz(testCase)
            % sw_hz must equal procpar sw for 31P experiment.
            p31Dir = string(tempname); mkdir(p31Dir);
            testCase.addTeardown(@() rmdir(p31Dir, 's'));
            sp = generateSyntheticVarian(p31Dir, ...
                'sfrq', 242.87, 'sw', 15122.9, 'npComplex', 256, ...
                'frequencies', [500], 'amplitudes', [1.0], 'T2', [0.3], ...
                'nucleus', 'P31', 'dtype', 'int32');
            d = nmr.io.loadVarian(sp);
            testCase.verifyEqual(d.params.sw_hz, 15122.9, 'AbsTol', 1e-6, ...
                'sw_hz must equal procpar sw for 31P experiment');
        end

        function testP31Npts(testCase)
            % npts must equal npComplex for 31P experiment.
            p31Dir = string(tempname); mkdir(p31Dir);
            testCase.addTeardown(@() rmdir(p31Dir, 's'));
            sp = generateSyntheticVarian(p31Dir, ...
                'sfrq', 242.87, 'sw', 15122.9, 'npComplex', 512, ...
                'frequencies', [500], 'amplitudes', [1.0], 'T2', [0.3], ...
                'nucleus', 'P31', 'dtype', 'int32');
            d = nmr.io.loadVarian(sp);
            testCase.verifyEqual(d.params.npts, 512, ...
                'npts must equal npComplex for 31P experiment');
        end

        function testP31Int32FidIsComplex(testCase)
            % int32 31P FID must be returned as complex double.
            % Regression: nucleus='P31' must not affect dtype handling.
            p31Dir = string(tempname); mkdir(p31Dir);
            testCase.addTeardown(@() rmdir(p31Dir, 's'));
            sp = generateSyntheticVarian(p31Dir, ...
                'sfrq', 242.87, 'sw', 15122.9, 'npComplex', 256, ...
                'frequencies', [500], 'amplitudes', [1.0e5], 'T2', [0.3], ...
                'nucleus', 'P31', 'dtype', 'int32');
            d = nmr.io.loadVarian(sp);
            testCase.verifyFalse(isreal(d.raw.fid), ...
                '31P int32 FID must be returned as complex double');
        end

        function testP31Int32FidNoNan(testCase)
            % Real MTBLS123 31P FIDs are int32. Verify no NaN/Inf after load.
            % Regression: same study (MTBLS123) 1H FIDs were float32+NaN;
            % 31P FIDs are int32 and must be NaN-free.
            p31Dir = string(tempname); mkdir(p31Dir);
            testCase.addTeardown(@() rmdir(p31Dir, 's'));
            sp = generateSyntheticVarian(p31Dir, ...
                'sfrq', 242.87, 'sw', 15122.9, 'npComplex', 1024, ...
                'frequencies', [500], 'amplitudes', [1.0e5], 'T2', [0.3], ...
                'nucleus', 'P31', 'dtype', 'int32');
            d = nmr.io.loadVarian(sp);
            nNaN = sum(~isfinite(d.raw.fid(:)));
            testCase.verifyEqual(nNaN, 0, ...
                '31P int32 FID must contain no NaN/Inf after loading');
        end

        function testP31PpmAxisRange(testCase)
            % 31P ppm axis after FFT must span the expected sw/bf range.
            % sw=15122.9 Hz, bf=242.87 MHz -> sw_ppm = sw/bf ~ 62.3 ppm.
            p31Dir = string(tempname); mkdir(p31Dir);
            testCase.addTeardown(@() rmdir(p31Dir, 's'));
            sp = generateSyntheticVarian(p31Dir, ...
                'sfrq', 242.87, 'sw', 15122.9, 'npComplex', 1024, ...
                'frequencies', [500], 'amplitudes', [1.0], 'T2', [0.3], ...
                'nucleus', 'P31', 'dtype', 'int32');
            d = nmr.io.loadVarian(sp);
            d = nmr.processing.doFFT(d);
            sw_ppm_expected = d.params.sw_hz / d.params.bf;
            sw_ppm_actual   = max(d.spec.ppm) - min(d.spec.ppm);
            testCase.verifyEqual(sw_ppm_actual, sw_ppm_expected, 'RelTol', 1e-4, ...
                '31P ppm axis span must match sw_hz/bf');
        end
    end

    %% --- NUC-A11: 11B nucleus ---
    methods (Test)
        function testB11NucleusNormalized(testCase)
            % Varian stores 11B as 'B11'; loadVarian must normalize to '11B'.
            % Zenodo 7053728: Li(BH3NH2BH2NH2BH3) 11B solution NMR.
            b11Dir = string(tempname); mkdir(b11Dir);
            testCase.addTeardown(@() rmdir(b11Dir, 's'));
            sp = generateSyntheticVarian(b11Dir, ...
                'sfrq', 192.4455323, 'sw', 10000.0, 'npComplex', 2000, ...
                'frequencies', [50], 'amplitudes', [1.0], 'T2', [0.02], ...
                'nucleus', 'B11');
            d = nmr.io.loadVarian(sp);
            testCase.verifyEqual(d.params.nucleus, '11B', ...
                'Varian B11 must be normalized to 11B in params.nucleus');
        end

        function testB11BfMatchesSfrq(testCase)
            % bf must equal sfrq exactly (within float precision).
            % 11B at 600 MHz proton field -> sfrq ~ 192.4 MHz (gamma_rel = 0.3209).
            b11Dir = string(tempname); mkdir(b11Dir);
            testCase.addTeardown(@() rmdir(b11Dir, 's'));
            sp = generateSyntheticVarian(b11Dir, ...
                'sfrq', 192.4455323, 'sw', 10000.0, 'npComplex', 256, ...
                'frequencies', [50], 'amplitudes', [1.0], 'T2', [0.02], ...
                'nucleus', 'B11');
            d = nmr.io.loadVarian(sp);
            testCase.verifyEqual(d.params.bf, 192.4455323, 'AbsTol', 1e-6, ...
                'bf must equal sfrq for 11B experiment');
        end

        function testB11SwHz(testCase)
            % sw_hz must equal procpar sw for 11B experiment.
            b11Dir = string(tempname); mkdir(b11Dir);
            testCase.addTeardown(@() rmdir(b11Dir, 's'));
            sp = generateSyntheticVarian(b11Dir, ...
                'sfrq', 192.4455323, 'sw', 10000.0, 'npComplex', 256, ...
                'frequencies', [50], 'amplitudes', [1.0], 'T2', [0.02], ...
                'nucleus', 'B11');
            d = nmr.io.loadVarian(sp);
            testCase.verifyEqual(d.params.sw_hz, 10000.0, 'AbsTol', 1e-6, ...
                'sw_hz must equal procpar sw for 11B experiment');
        end

        function testB11Npts(testCase)
            % npts must equal npComplex for 11B experiment.
            b11Dir = string(tempname); mkdir(b11Dir);
            testCase.addTeardown(@() rmdir(b11Dir, 's'));
            sp = generateSyntheticVarian(b11Dir, ...
                'sfrq', 192.4455323, 'sw', 10000.0, 'npComplex', 512, ...
                'frequencies', [50], 'amplitudes', [1.0], 'T2', [0.02], ...
                'nucleus', 'B11');
            d = nmr.io.loadVarian(sp);
            testCase.verifyEqual(d.params.npts, 512, ...
                'npts must equal npComplex for 11B experiment');
        end

        function testB11FidIsComplex(testCase)
            % 11B FID must be returned as complex double.
            b11Dir = string(tempname); mkdir(b11Dir);
            testCase.addTeardown(@() rmdir(b11Dir, 's'));
            sp = generateSyntheticVarian(b11Dir, ...
                'sfrq', 192.4455323, 'sw', 10000.0, 'npComplex', 256, ...
                'frequencies', [50], 'amplitudes', [1.0e4], 'T2', [0.02], ...
                'nucleus', 'B11');
            d = nmr.io.loadVarian(sp);
            testCase.verifyFalse(isreal(d.raw.fid), ...
                '11B FID must be returned as complex double');
        end

        function testB11PpmAxisRange(testCase)
            % 11B ppm axis after FFT must span the expected sw/bf range.
            % sw=10000 Hz, bf=192.44 MHz -> sw_ppm = 10000/192.44 ~ 51.97 ppm.
            b11Dir = string(tempname); mkdir(b11Dir);
            testCase.addTeardown(@() rmdir(b11Dir, 's'));
            sp = generateSyntheticVarian(b11Dir, ...
                'sfrq', 192.4455323, 'sw', 10000.0, 'npComplex', 2000, ...
                'frequencies', [50], 'amplitudes', [1.0], 'T2', [0.02], ...
                'nucleus', 'B11');
            d = nmr.io.loadVarian(sp);
            d = nmr.processing.doFFT(d);
            sw_ppm_expected = d.params.sw_hz / d.params.bf;
            sw_ppm_actual   = max(d.spec.ppm) - min(d.spec.ppm);
            testCase.verifyEqual(sw_ppm_actual, sw_ppm_expected, 'RelTol', 1e-4, ...
                '11B ppm axis span must match sw_hz/bf');
        end
    end
end
