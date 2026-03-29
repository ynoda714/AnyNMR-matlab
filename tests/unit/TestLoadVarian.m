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
end
