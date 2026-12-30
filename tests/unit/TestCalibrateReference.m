classdef TestCalibrateReference < matlab.unittest.TestCase
% TestCalibrateReference - Unit tests for nmr.processing.calibrateReference (CAL-01)
%
% Run: addpath(genpath('src')); addpath('tests/util'); runtests('tests/unit/TestCalibrateReference')

    properties
        SynthDir string
    end

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
            addpath(fullfile(root, 'tests', 'util'));
        end

        function createTempDir(testCase)
            testCase.SynthDir = string(tempname);
            mkdir(testCase.SynthDir);
            testCase.addTeardown(@() rmdir(testCase.SynthDir, 's'));
        end
    end

    %% --- Helper: build a processed 1D nmrData with a peak at knownPpm ---
    methods (Access = private)
        function nmrData = makeProcessed1D(testCase, knownPpm, bf_mhz, sw_hz, npts, refPpm0)
            % Build synthetic nmrData with spec.ppm axis and a Lorentzian
            % peak at knownPpm, with the raw ref_ppm = refPpm0 (carrier offset).
            if nargin < 5; refPpm0 = 0; end

            hz_axis  = linspace(sw_hz/2, -sw_hz/2, npts)';  % descending Hz
            ppm_axis = hz_axis / bf_mhz + refPpm0;

            % Gaussian peak at knownPpm (in spectrum space)
            sigma = (sw_hz / npts) * 5;  % ~5-point width in Hz
            peakHz = (knownPpm - refPpm0) * bf_mhz;
            spectrum = exp(-0.5 * ((hz_axis - peakHz) / sigma).^2);

            nmrData = struct();
            nmrData.raw.fid     = zeros(npts, 1) + 1i*0;
            nmrData.raw.dim     = 1;
            nmrData.raw.time    = (0:npts-1)' / sw_hz;
            nmrData.raw.nblocks = 1;
            nmrData.raw.ntraces = 1;
            nmrData.spec.data   = spectrum;
            nmrData.spec.ppm    = ppm_axis;
            nmrData.spec.hz     = hz_axis;
            nmrData.params.bf      = bf_mhz;
            nmrData.params.sw_hz   = sw_hz;
            nmrData.params.npts    = npts;
            nmrData.params.nucleus = '1H';
            nmrData.params.ref_ppm = refPpm0;
            nmrData.params.solvent = 'DMSO-d6';
            nmrData.proc.isFT             = true;
            nmrData.proc.isPhased         = false;
            nmrData.proc.ph0              = 0;
            nmrData.proc.ph1              = 0;
            nmrData.proc.grpdly_corrected = false;
            nmrData.info.vendor      = 'JEOL';
            nmrData.info.source_path = '<synthetic>';
            nmrData.info.orig_header = struct();
        end
    end

    %% --- Basic solvent calibration (1H DMSO-d6) ---
    methods (Test)
        function testDMSOH1CalibrationRefPpm(testCase)
            % Simulate a small carrier offset (0.05 ppm) from TMS origin.
            % After calibration, ref_ppm should shift back to ~0.
            % (Real JEOL data: carrier is set close to the solvent peak,
            %  so the offset is typically within ±1.0 ppm of 2.50 ppm.)
            bf     = 400.0;  sw = 4000.0;  npts = 1024;
            offset = 0.05;   % carrier offset (ppm)
            nmrData = testCase.makeProcessed1D(2.50, bf, sw, npts, 0.0);
            % Introduce the carrier offset: peak now at 2.50 - 0.05 = 2.45 ppm
            nmrData.params.ref_ppm = -offset;
            nmrData.spec.ppm = nmrData.spec.hz / bf + (-offset);
            dOut = nmr.processing.calibrateReference(nmrData, 'solvent', 'DMSO-d6');
            testCase.verifyEqual(dOut.params.ref_ppm, 0.0, 'AbsTol', 0.03, ...
                'After calibration ref_ppm should be ~0 (TMS origin)');
        end

        function testDMSOH1PpmAxisAfterCalibration(testCase)
            % After calibration the peak at knownPpm should map to 2.50 ppm.
            bf = 400.0; sw = 4000.0; npts = 1024;
            % Put peak at 2.50 ppm (correct position already)
            nmrData = testCase.makeProcessed1D(2.50, bf, sw, npts, 0.0);
            nmrData.params.solvent = 'DMSO-d6';
            dOut = nmr.processing.calibrateReference(nmrData);
            % Axis max should be near sw_hz/2/bf + ref_ppm
            [~, pkIdx] = max(real(dOut.spec.data));
            testCase.verifyEqual(dOut.spec.ppm(pkIdx), 2.50, 'AbsTol', 0.05, ...
                'Peak position in calibrated ppm axis must be ~2.50 ppm');
        end

        function testCDCl3H1Calibration(testCase)
            bf = 400.0; sw = 8000.0; npts = 2048;
            nmrData = testCase.makeProcessed1D(7.26, bf, sw, npts, 0.0);
            nmrData.params.solvent = 'CDCl3';
            dOut = nmr.processing.calibrateReference(nmrData);
            [~, pkIdx] = max(real(dOut.spec.data));
            testCase.verifyEqual(dOut.spec.ppm(pkIdx), 7.26, 'AbsTol', 0.05);
        end

        function testCalibrationAccuracyWithinTolerance(testCase)
            % Tolerance requirement: ±0.02 ppm (CAL-01g)
            % Use a sub-window carrier offset (0.15 ppm) so the DMSO peak
            % at 2.35 ppm is well within the ±1.5 ppm search window.
            bf = 400.0; sw = 4000.0; npts = 4096;
            offset = 0.15;   % carrier offset small enough to stay in window
            nmrData = testCase.makeProcessed1D(2.50, bf, sw, npts, 0.0);
            % Peak is now at 2.50 - 0.15 = 2.35 ppm
            nmrData.params.ref_ppm = -offset;
            nmrData.spec.ppm = nmrData.spec.hz / bf + (-offset);
            nmrData.params.solvent = 'DMSO-d6';
            dOut = nmr.processing.calibrateReference(nmrData);
            % ref_ppm correction should bring peak near 2.50 ppm
            [~, pkIdx] = max(real(dOut.spec.data));
            testCase.verifyEqual(dOut.spec.ppm(pkIdx), 2.50, 'AbsTol', 0.02, ...
                'calibrateReference accuracy must be within ±0.02 ppm');
        end

        function testHistoryAppended(testCase)
            bf = 400.0; sw = 4000.0; npts = 1024;
            nmrData = testCase.makeProcessed1D(2.50, bf, sw, npts, 0.0);
            nmrData.params.solvent = 'DMSO-d6';
            dOut = nmr.processing.calibrateReference(nmrData);
            testCase.verifyTrue(isfield(dOut.proc, 'history'), ...
                'proc.history must exist after calibrateReference');
        end

        function testErrorOnNotFT(testCase)
            bf = 400.0; sw = 4000.0; npts = 1024;
            nmrData = testCase.makeProcessed1D(2.50, bf, sw, npts, 0.0);
            nmrData.proc.isFT = false;
            testCase.verifyError( ...
                @() nmr.processing.calibrateReference(nmrData, 'solvent', 'DMSO-d6'), ...
                'nmr:processing:calibrateReference:notFT');
        end

        function testErrorOnNoSolvent(testCase)
            bf = 400.0; sw = 4000.0; npts = 1024;
            nmrData = testCase.makeProcessed1D(2.50, bf, sw, npts, 0.0);
            nmrData.params = rmfield(nmrData.params, 'solvent');
            testCase.verifyError( ...
                @() nmr.processing.calibrateReference(nmrData), ...
                'nmr:processing:calibrateReference:noSolvent');
        end

        function testUnknownSolventWarnsAndReturns(testCase)
            bf = 400.0; sw = 4000.0; npts = 1024;
            nmrData = testCase.makeProcessed1D(2.50, bf, sw, npts, 0.0);
            % Should warn but not error; ref_ppm unchanged
            origRef = nmrData.params.ref_ppm;
            dOut = testCase.verifyWarning( ...
                @() nmr.processing.calibrateReference(nmrData, 'solvent', 'Xenon-d2'), ...
                'nmr:processing:calibrateReference:unknownSolvent');
            testCase.verifyEqual(dOut.params.ref_ppm, origRef, ...
                'ref_ppm must be unchanged for unknown solvent');
        end
    end

    %% --- 2D: F1 axis ---
    methods (Test)
        function testF1UsesF1Projection(testCase)
        % spec.data is F2 x F1. The F1 solvent peak must be searched along F1.
            nF2 = 512; nF1 = 128; bf = 400.0; swF2 = 4000.0; swF1 = 4000.0;
            nmrData = testCase.makeProcessed1D(2.50, bf, swF2, nF2, 0.0);
            nmrData.raw.dim           = 2;
            nmrData.params.nucleus_f1 = '1H';
            nmrData.params.bf_f1      = bf;
            nmrData.params.sw_hz_f1   = swF1;
            nmrData.params.npts_f1    = nF1;
            nmrData.params.ref_ppm_f1 = 0;
            nmrData = nmr.util.calcAxes(nmrData);

            % One peak: F2 = 2.50 ppm, F1 = 2.20 ppm (0.30 ppm off)
            [~, i2] = min(abs(nmrData.spec.ppm    - 2.50));
            [~, i1] = min(abs(nmrData.spec.ppm_f1 - 2.20));
            nmrData.spec.data = zeros(nF2, nF1);
            nmrData.spec.data(i2, i1) = 1;

            dOut = nmr.processing.calibrateReference(nmrData, ...
                'solvent', 'DMSO-d6', 'axis', 'F1');

            testCase.verifyEqual(dOut.spec.ppm_f1(i1), 2.50, 'AbsTol', 1e-9);
            testCase.verifyEqual(dOut.params.ref_ppm, nmrData.params.ref_ppm, ...
                'F2 reference must not change');
        end
    end

    %% --- CAL-01f: carrier_relative flag ---
    methods (Test)
        function testCarrierRelativeFlagSetByLoadJeol(testCase)
            % JEOL loadJeol must set info.carrier_relative = true (CAL-01f)
            jdfPath = generateSyntheticJeol(testCase.SynthDir, ...
                'bf', 400.0, 'sw_hz', 4000.0, 'npComplex', 256, ...
                'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.3]);
            d = nmr.io.loadJeol(jdfPath);
            testCase.verifyTrue(isfield(d.info, 'carrier_relative'), ...
                'loadJeol must set info.carrier_relative');
            testCase.verifyTrue(d.info.carrier_relative, ...
                'info.carrier_relative must be true for JEOL data');
        end
    end
end
