classdef TestProcessFid < matlab.unittest.TestCase
% Tests for the FID processing helpers moved out of NmrAnalyzerApp.

    properties (TestParameter)
        sample  = {'bruker_1h', 'bruker_cosy'};
        nucleus = struct('h1', {{'1H', 0.5}}, 'c13', {{'13C', 2.0}}, ...
            'f19', {{'19F', 1.0}}, 'p31', {{'31P', 5.0}}, ...
            'spaces', {{' 13c ', 2.0}}, 'empty', {{'', 0.5}});
    end

    methods (TestClassSetup)
        function addSource(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(projectRoot(), 'src')));
        end
    end

    methods (Test)
        function transformFidMatchesFftForDimension(testCase, sample)
            d = loadSample(sample);
            if d.raw.dim == 2
                expected = nmr.processing.doFFT2D(d);
            else
                expected = nmr.processing.doFFT(d);
            end
            actual = nmr.processing.transformFid(d);
            testCase.verifyEqual(actual.spec, expected.spec);
        end

        function processFidMatchesStepByStep(testCase, sample)
            d = loadSample(sample);
            e = nmr.processing.applyWindow(d, 'em', 'lb', 1.5);
            e = nmr.processing.zeroFill(e, 'factor', 4);
            e = nmr.processing.transformFid(e);
            actual = nmr.processing.processFid(d, 'em', 1.5, 4);
            testCase.verifyEqual(actual.spec, e.spec);
            testCase.verifyEqual({actual.proc.history.operation}, ...
                {e.proc.history.operation});
        end

        function defaultLineBroadeningByNucleus(testCase, nucleus)
            testCase.verifyEqual( ...
                nmr.processing.defaultLineBroadening(nucleus{1}), nucleus{2});
        end

        function setPhaseReachesAbsoluteAngles(testCase)
            ref = nmr.processing.processFid(loadSample('bruker_1h'), 'em', 0.5, 2);
            ref = nmr.processing.correctPhase(ref, 10, -5);
            actual = nmr.processing.setPhase(ref, 45.7, 259.2);
            expected = nmr.processing.correctPhase(ref, ...
                45.7 - ref.proc.ph0, 259.2 - ref.proc.ph1);
            testCase.verifyEqual(actual.spec.data, expected.spec.data);
            testCase.verifyEqual(actual.proc.ph0, 45.7, 'AbsTol', 1e-9);
            testCase.verifyEqual(actual.proc.ph1, 259.2, 'AbsTol', 1e-9);
        end
    end
end

function root = projectRoot()
    root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
end

function d = loadSample(name)
    d = nmr.io.loadAuto(fullfile(projectRoot(), 'data', 'sample', name, '1'));
end
