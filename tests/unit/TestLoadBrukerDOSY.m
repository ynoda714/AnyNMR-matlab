classdef TestLoadBrukerDOSY < matlab.unittest.TestCase
% TestLoadBrukerDOSY - Unit tests for DOSY mode in nmr.io.loadBruker (ADR-030)
%
% Tests that loadBruker correctly sets DOSY-specific fields when a difflist
% is present:  raw.grad (T/m),  params.dosy_delta,  params.dosy_Delta.

    properties
        SynthDir   string
        DOSYPath   string
        NormPath   string   % regular 2D without difflist (control)

        P30_us     = 2000   % synthetic P[30] value (us)
        D20_s      = 0.1    % synthetic D[20] value (s)
        GradMin    = 2.0    % G/cm
        GradMax    = 28.0   % G/cm
        NGrad      = 8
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

            % DOSY synthetic dataset
            testCase.DOSYPath = generateSyntheticBrukerDOSY(testCase.SynthDir, ...
                'BF1',         500.0, ...
                'SW_h',        5000.0, ...
                'npF2',        64,    ...
                'nGrad',       testCase.NGrad, ...
                'GRPDLY',      0,     ...
                'PULPROG',     'ledbpgp2s', ...
                'p30_us',      testCase.P30_us, ...
                'D20_s',       testCase.D20_s, ...
                'gradMin_gcm', testCase.GradMin, ...
                'gradMax_gcm', testCase.GradMax);

            % Regular 2D without difflist (control: DOSY fields must NOT be set)
            testCase.NormPath = generateSyntheticBruker2D(testCase.SynthDir, ...
                'BF1',      600.0, ...
                'SW_h',     6000.0, ...
                'npF2',     64,    ...
                'npF1',     8,     ...
                'GRPDLY',   0,     ...
                'nucleus1', '1H',  ...
                'nucleus2', '1H',  ...
                'FnMODE',   4);
        end
    end

    %% --- raw.grad tests ---
    methods (Test)
        function testRawGradIsSet(testCase)
            d = nmr.io.loadBruker(testCase.DOSYPath);
            testCase.verifyTrue(isfield(d.raw, 'grad'), ...
                'raw.grad must be set when difflist is present');
        end

        function testRawGradIsColumnVector(testCase)
            d = nmr.io.loadBruker(testCase.DOSYPath);
            testCase.verifyEqual(size(d.raw.grad, 2), 1, ...
                'raw.grad must be a column vector [nGrad x 1]');
        end

        function testRawGradLength(testCase)
            d = nmr.io.loadBruker(testCase.DOSYPath);
            testCase.verifyEqual(numel(d.raw.grad), testCase.NGrad, ...
                'raw.grad length must equal nGrad in difflist');
        end

        function testRawGradIsPositive(testCase)
            d = nmr.io.loadBruker(testCase.DOSYPath);
            testCase.verifyTrue(all(d.raw.grad > 0), ...
                'raw.grad values must all be positive');
        end

        function testRawGradUnitsT_m(testCase)
            % difflist has values [2, 28] G/cm -> [0.02, 0.28] T/m
            d = nmr.io.loadBruker(testCase.DOSYPath);
            expectedMin = testCase.GradMin * 0.01;   % G/cm -> T/m
            expectedMax = testCase.GradMax * 0.01;
            testCase.verifyEqual(d.raw.grad(1), expectedMin, 'AbsTol', 1e-6, ...
                'raw.grad(1) must equal gradMin_gcm * 0.01 T/m');
            testCase.verifyEqual(d.raw.grad(end), expectedMax, 'AbsTol', 1e-6, ...
                'raw.grad(end) must equal gradMax_gcm * 0.01 T/m');
        end

        function testRawGradMatchesFidColumns(testCase)
            d = nmr.io.loadBruker(testCase.DOSYPath);
            testCase.verifyEqual(numel(d.raw.grad), size(d.raw.fid, 2), ...
                'raw.grad length must equal number of FID columns (nGrad)');
        end
    end

    %% --- params.dosy_delta tests ---
    methods (Test)
        function testDosyDeltaIsSet(testCase)
            d = nmr.io.loadBruker(testCase.DOSYPath);
            testCase.verifyTrue(isfield(d.params, 'dosy_delta'), ...
                'params.dosy_delta must be set when difflist is present');
        end

        function testDosyDeltaIsPositive(testCase)
            d = nmr.io.loadBruker(testCase.DOSYPath);
            testCase.verifyGreaterThan(d.params.dosy_delta, 0, ...
                'params.dosy_delta must be positive (s)');
        end

        function testDosyDeltaValue(testCase)
            % P[30] in acqus = p30_us µs -> dosy_delta = p30_us / 1e6 s
            d = nmr.io.loadBruker(testCase.DOSYPath);
            expected = testCase.P30_us / 1e6;
            testCase.verifyEqual(d.params.dosy_delta, expected, 'AbsTol', 1e-9, ...
                'params.dosy_delta must equal P[30]/1e6 (s)');
        end
    end

    %% --- params.dosy_Delta tests ---
    methods (Test)
        function testDosyDeltaLargeIsSet(testCase)
            d = nmr.io.loadBruker(testCase.DOSYPath);
            testCase.verifyTrue(isfield(d.params, 'dosy_Delta'), ...
                'params.dosy_Delta must be set when difflist is present');
        end

        function testDosyDeltaLargeIsPositive(testCase)
            d = nmr.io.loadBruker(testCase.DOSYPath);
            testCase.verifyGreaterThan(d.params.dosy_Delta, 0, ...
                'params.dosy_Delta must be positive (s)');
        end

        function testDosyDeltaLargeValue(testCase)
            % D[20] in acqus = D20_s s
            d = nmr.io.loadBruker(testCase.DOSYPath);
            testCase.verifyEqual(d.params.dosy_Delta, testCase.D20_s, 'AbsTol', 1e-9, ...
                'params.dosy_Delta must equal D[20] (s)');
        end
    end

    %% --- Structure sanity (DOSY is pseudo-2D) ---
    methods (Test)
        function testRawDimIs2(testCase)
            d = nmr.io.loadBruker(testCase.DOSYPath);
            testCase.verifyEqual(d.raw.dim, 2, ...
                'raw.dim must be 2 for DOSY (pseudo-2D)');
        end

        function testFidIsComplex(testCase)
            d = nmr.io.loadBruker(testCase.DOSYPath);
            testCase.verifyTrue(~isreal(d.raw.fid), ...
                'raw.fid must be complex');
        end

        function testVendorIsBruker(testCase)
            d = nmr.io.loadBruker(testCase.DOSYPath);
            testCase.verifyEqual(d.info.vendor, 'Bruker');
        end

        function testPulprogSet(testCase)
            d = nmr.io.loadBruker(testCase.DOSYPath);
            testCase.verifyTrue(isfield(d.info, 'experiment'), ...
                'info.experiment (PULPROG) must be set');
        end
    end

    %% --- Control: regular 2D WITHOUT difflist must NOT have DOSY fields ---
    methods (Test)
        function testNoDosyFieldsWithoutDifflist(testCase)
            d = nmr.io.loadBruker(testCase.NormPath);
            testCase.verifyFalse(isfield(d.raw, 'grad'), ...
                'raw.grad must NOT be set for regular 2D without difflist');
            testCase.verifyFalse(isfield(d.params, 'dosy_delta'), ...
                'params.dosy_delta must NOT be set for regular 2D without difflist');
            testCase.verifyFalse(isfield(d.params, 'dosy_Delta'), ...
                'params.dosy_Delta must NOT be set for regular 2D without difflist');
        end
    end

    %% --- Additional validation tests ---
    methods (Test)
        function testRawGradIsDouble(testCase)
            % raw.grad must be double — single/int would corrupt b-value calculation
            d = nmr.io.loadBruker(testCase.DOSYPath);
            testCase.verifyClass(d.raw.grad, 'double', ...
                'raw.grad must be class double for b-value calculation');
        end

        function testRawGradIsMonotone(testCase)
            % difflist values must be read in order (monotonically non-decreasing)
            d = nmr.io.loadBruker(testCase.DOSYPath);
            testCase.verifyTrue(all(diff(d.raw.grad) >= 0), ...
                'raw.grad must be monotonically non-decreasing (difflist order preserved)');
        end

        function testDosyDeltaPhysicalOrder(testCase)
            % Physical requirement: big Delta must exceed little delta
            % for Stejskal-Tanner to produce valid attenuation
            d = nmr.io.loadBruker(testCase.DOSYPath);
            testCase.verifyGreaterThan(d.params.dosy_Delta, d.params.dosy_delta, ...
                'dosy_Delta (big Delta) must be > dosy_delta (little delta)');
        end

        function testBfIsPositive(testCase)
            % params.bf must remain positive and correct after DOSY param attachment
            d = nmr.io.loadBruker(testCase.DOSYPath);
            testCase.verifyGreaterThan(d.params.bf, 0, ...
                'params.bf must be positive');
        end

        function testPulprogValue(testCase)
            % info.experiment must equal the PULPROG string written in acqus
            d = nmr.io.loadBruker(testCase.DOSYPath);
            testCase.verifyEqual(d.info.experiment, 'ledbpgp2s', ...
                'info.experiment must equal the PULPROG used (ledbpgp2s)');
        end
    end
end
