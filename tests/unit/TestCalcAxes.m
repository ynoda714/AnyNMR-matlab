classdef TestCalcAxes < matlab.unittest.TestCase
% TestCalcAxes - Unit tests for nmr.util.calcAxes

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            addpath(genpath(fullfile(fileparts(fileparts(fileparts( ...
                mfilename('fullpath')))), 'src')));
        end
    end

    methods
        function nmrData = makeMinimalNmrData(~, bf, sw, npts, ref)
            nmrData.params.bf      = bf;
            nmrData.params.sw_hz   = sw;
            nmrData.params.npts    = npts;
            nmrData.params.ref_ppm = ref;
            nmrData.spec           = struct();
        end
    end

    methods (Test)
        %% --- F2 axis lengths ---
        function testHzLength(testCase)
            d = testCase.makeMinimalNmrData(400, 4000, 1024, 0);
            d = nmr.util.calcAxes(d);
            testCase.verifyLength(d.spec.hz, 1024);
        end

        function testPpmLength(testCase)
            d = testCase.makeMinimalNmrData(400, 4000, 1024, 0);
            d = nmr.util.calcAxes(d);
            testCase.verifyLength(d.spec.ppm, 1024);
        end

        %% --- Hz axis range ---
        function testHzHighEnd(testCase)
            d = testCase.makeMinimalNmrData(400, 4000, 1024, 0);
            d = nmr.util.calcAxes(d);
            testCase.verifyEqual(d.spec.hz(1), 2000, 'AbsTol', 1e-9);
        end

        function testHzLowEnd(testCase)
            d = testCase.makeMinimalNmrData(400, 4000, 1024, 0);
            d = nmr.util.calcAxes(d);
            testCase.verifyEqual(d.spec.hz(end), -2000, 'AbsTol', 1e-9);
        end

        %% --- ppm axis correctness ---
        function testPpmCenter(testCase)
            % At ref_ppm=0, centre point should be near 0 ppm
            d = testCase.makeMinimalNmrData(400, 4000, 1024, 0);
            d = nmr.util.calcAxes(d);
            midIdx = round(1024 / 2);
            testCase.verifyEqual(d.spec.ppm(midIdx), d.spec.hz(midIdx) / 400, 'AbsTol', 1e-9);
        end

        function testPpmHighEnd(testCase)
            % sw_hz/2 / bf = expected high-end ppm
            d = testCase.makeMinimalNmrData(600, 6000, 32768, 0);
            d = nmr.util.calcAxes(d);
            testCase.verifyEqual(d.spec.ppm(1), 5, 'AbsTol', 1e-9);
        end

        function testPpmLowEnd(testCase)
            d = testCase.makeMinimalNmrData(600, 6000, 32768, 0);
            d = nmr.util.calcAxes(d);
            testCase.verifyEqual(d.spec.ppm(end), -5, 'AbsTol', 1e-9);
        end

        %% --- ref_ppm offset (non-destructive) ---
        function testRefPpmShiftsAxisOnly(testCase)
            d0 = testCase.makeMinimalNmrData(400, 4000, 1024, 0);
            d0 = nmr.util.calcAxes(d0);

            d1 = testCase.makeMinimalNmrData(400, 4000, 1024, 1.5);
            d1 = nmr.util.calcAxes(d1);

            % ppm should shift by exactly ref_ppm; hz should be identical
            testCase.verifyEqual(d1.spec.ppm, d0.spec.ppm + 1.5, 'AbsTol', 1e-9);
            testCase.verifyEqual(d1.spec.hz,  d0.spec.hz,         'AbsTol', 1e-9);
        end

        %% --- Idempotency ---
        function testIdempotent(testCase)
            d = testCase.makeMinimalNmrData(500, 5000, 2048, 0.5);
            d = nmr.util.calcAxes(d);
            ppm1 = d.spec.ppm;
            d = nmr.util.calcAxes(d);   % call again
            testCase.verifyEqual(d.spec.ppm, ppm1, 'AbsTol', 1e-12);
        end

        %% --- 2D F1 axes ---
        function testF1AxesCreated(testCase)
            d = testCase.makeMinimalNmrData(400, 4000, 1024, 0);
            d.params.sw_hz_f1   = 5000;
            d.params.npts_f1    = 256;
            d.params.bf_f1      = 100.6;
            d = nmr.util.calcAxes(d);
            testCase.verifyTrue(isfield(d.spec, 'hz_f1'));
            testCase.verifyTrue(isfield(d.spec, 'ppm_f1'));
            testCase.verifyLength(d.spec.hz_f1,  256);
            testCase.verifyLength(d.spec.ppm_f1, 256);
        end

        function testF1AxesRange(testCase)
            d = testCase.makeMinimalNmrData(400, 4000, 1024, 0);
            d.params.sw_hz_f1   = 5000;
            d.params.npts_f1    = 256;
            d.params.bf_f1      = 100.6;
            d = nmr.util.calcAxes(d);
            testCase.verifyEqual(d.spec.hz_f1(1),   2500,  'AbsTol', 1e-9);
            testCase.verifyEqual(d.spec.hz_f1(end), -2500, 'AbsTol', 1e-9);
        end

        %% --- No F1 axes when params absent ---
        function testNoF1WhenParamsMissing(testCase)
            d = testCase.makeMinimalNmrData(400, 4000, 1024, 0);
            d = nmr.util.calcAxes(d);
            testCase.verifyFalse(isfield(d.spec, 'hz_f1'));
        end

        %% --- E-1a: axis orientation (must be column vectors) ---
        function testHzIsColumnVector(testCase)
            % spec.hz must be a column vector (N×1) per E-1a convention
            d = testCase.makeMinimalNmrData(400, 4000, 1024, 0);
            d = nmr.util.calcAxes(d);
            testCase.verifyEqual(size(d.spec.hz, 2), 1, ...
                'spec.hz must be a column vector (N×1)');
        end

        function testPpmIsColumnVector(testCase)
            % spec.ppm must be a column vector (N×1) per E-1a convention
            d = testCase.makeMinimalNmrData(400, 4000, 1024, 0);
            d = nmr.util.calcAxes(d);
            testCase.verifyEqual(size(d.spec.ppm, 2), 1, ...
                'spec.ppm must be a column vector (N×1)');
        end

        function testF1HzIsColumnVector(testCase)
            % spec.hz_f1 must be a column vector (M×1) per E-1a convention
            d = testCase.makeMinimalNmrData(400, 4000, 1024, 0);
            d.params.sw_hz_f1 = 5000;
            d.params.npts_f1  = 256;
            d.params.bf_f1    = 100.6;
            d = nmr.util.calcAxes(d);
            testCase.verifyEqual(size(d.spec.hz_f1, 2), 1, ...
                'spec.hz_f1 must be a column vector (M×1)');
        end

        function testF1PpmIsColumnVector(testCase)
            % spec.ppm_f1 must be a column vector (M×1) per E-1a convention
            d = testCase.makeMinimalNmrData(400, 4000, 1024, 0);
            d.params.sw_hz_f1 = 5000;
            d.params.npts_f1  = 256;
            d.params.bf_f1    = 100.6;
            d = nmr.util.calcAxes(d);
            testCase.verifyEqual(size(d.spec.ppm_f1, 2), 1, ...
                'spec.ppm_f1 must be a column vector (M×1)');
        end
    end
end
