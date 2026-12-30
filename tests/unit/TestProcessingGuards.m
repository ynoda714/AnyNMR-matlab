classdef TestProcessingGuards < matlab.unittest.TestCase
% TestProcessingGuards - Inputs at the edge of the 1-D processing functions

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
        end
    end

    methods (Test)
        function testIntegrateOnePointRegionIsZero(testCase)
            % One point has no width, with or without the in-region baseline
            d = testCase.spectrum1D();
            p = d.spec.ppm(500);
            step = abs(d.spec.ppm(2) - d.spec.ppm(1));
            for baselineCorr = [false true]
                for method = ["trapz" "simpson"]
                    out = nmr.processing.integrate(d, [p + 0.4*step, p - 0.4*step], ...
                        'baselineCorr', baselineCorr, 'method', char(method), 'sensitivity', true);
                    testCase.verifyEqual(out.quant.regions(1).integral, 0);
                end
            end
        end

        function testSnipIterationsBeyondTheLength(testCase)
            % A window wider than the spectrum gives the same result as one of
            % the spectrum length
            d = testCase.spectrum1D();
            d.spec.data = d.spec.data(1:101);
            d.spec.ppm = d.spec.ppm(1:101);
            d.spec.hz = d.spec.hz(1:101);
            expected = nmr.processing.correctBaseline(d, 'method', 'snip', 'niter', 101);
            out = nmr.processing.correctBaseline(d, 'method', 'snip', 'niter', 303);
            testCase.verifyEqual(out.spec.data, expected.spec.data);
        end

        function testTwoDimensionalSpectrumIsRefused(testCase)
            d = testCase.spectrum2D();
            testCase.verifyError(@() nmr.processing.correctBaseline(d), ...
                'nmr:processing:correctBaseline:not1D');
            testCase.verifyError(@() nmr.processing.integrate(d, [2 0]), ...
                'nmr:processing:integrate:not1D');
            testCase.verifyError(@() nmr.processing.pickPeaks(d), ...
                'nmr:processing:pickPeaks:not1D');
            testCase.verifyError(@() nmr.processing.estimateSNR(d), ...
                'nmr:processing:estimateSNR:not1D');
        end

        function testArrayedSpectraAreStillCorrected(testCase)
            % A stack of 1-D spectra (DOSY, T1) has no F1 axis
            d = testCase.spectrum1D();
            d.spec.data = [d.spec.data, 0.5 * d.spec.data];
            d.raw.dim = 2;
            out = nmr.processing.correctBaseline(d, 'method', 'snip');
            testCase.verifySize(out.spec.data, size(d.spec.data));
        end

        function testT2starDoesNotDependOnPeakPpm(testCase)
            % Documented behaviour: only the magnitude of the FID is fitted
            d = testCase.fidData();
            a = nmr.processing.estimateT2starFid(d, 'peakPpm', 1.25);
            b = nmr.processing.estimateT2starFid(d, 'peakPpm', -2.25);
            testCase.verifyEqual(a, b, 'RelTol', 1e-9);
        end
    end

    methods
        function d = fidData(~)
            n = 1024; sw = 4000; t = (0:n-1)' / sw;
            fid = exp(2i*pi*500*t) .* exp(-t/0.1) + 0.3 * exp(-2i*pi*900*t) .* exp(-t/0.02);
            d.raw = struct('fid', fid, 'dim', 1, 'time', t);
            d.params = struct('bf', 400, 'sw_hz', sw, 'npts', n, 'nucleus', '1H', ...
                'ref_ppm', 0, 'grpdly', 0);
            d.proc = struct('isFT', false, 'isPhased', false, 'ph0', 0, 'ph1', 0, ...
                'history', struct([]));
            d.info = struct('vendor', 'Test', 'source_path', '', 'orig_header', struct());
            d.spec = struct();
        end

        function d = spectrum1D(testCase)
            d = nmr.processing.doFFT(testCase.fidData());
        end

        function d = spectrum2D(testCase)
            d = testCase.fidData();
            d.raw.dim = 2;
            d.raw.fid = repmat(d.raw.fid, 1, 16);
            d.params.fnmode_f1 = 'QF';
            d.params.sw_hz_f1 = 4000;
            d.params.bf_f1 = 400;
            d.params.npts_f1 = 16;
            d.params.ref_ppm_f1 = 0;
            d.params.nucleus_f1 = '1H';
            d = nmr.processing.doFFT2D(d);
        end
    end
end
