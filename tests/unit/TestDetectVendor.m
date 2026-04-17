classdef TestDetectVendor < matlab.unittest.TestCase
% TestDetectVendor - Unit tests for nmr.util.detectVendor

    properties
        TempDir string
    end

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            addpath(genpath(fullfile(fileparts(fileparts(fileparts( ...
                mfilename('fullpath')))), 'src')));
        end
    end

    methods (TestMethodSetup)
        function makeTempDir(testCase)
            testCase.TempDir = string(tempname);
            mkdir(testCase.TempDir);
            testCase.addTeardown(@() rmdir(testCase.TempDir, 's'));
        end
    end

    methods
        function p = makeDir(testCase, name)
            p = fullfile(testCase.TempDir, name);
            mkdir(p);
        end

        function touch(~, path)
            fclose(fopen(path, 'w'));
        end
    end

    methods (Test)
        %% --- Varian detection ---
        function testVarianDotFidFolder(testCase)
            d = testCase.makeDir('sample.fid');
            testCase.touch(fullfile(d, 'fid'));
            testCase.touch(fullfile(d, 'procpar'));
            testCase.verifyEqual(nmr.util.detectVendor(d), 'Varian');
        end

        function testVarianNoDotFidExt(testCase)
            % Even without .fid extension, fid+procpar → Varian
            d = testCase.makeDir('sample_data');
            testCase.touch(fullfile(d, 'fid'));
            testCase.touch(fullfile(d, 'procpar'));
            testCase.verifyEqual(nmr.util.detectVendor(d), 'Varian');
        end

        function testVarianMissingProcpar(testCase)
            d = testCase.makeDir('no_procpar.fid');
            testCase.touch(fullfile(d, 'fid'));
            % no procpar → should NOT be detected as Varian
            testCase.verifyNotEqual(nmr.util.detectVendor(d), 'Varian');
        end

        %% --- Bruker detection ---
        function testBrukerWithFid(testCase)
            d = testCase.makeDir('bruker_exp');
            testCase.touch(fullfile(d, 'acqus'));
            testCase.touch(fullfile(d, 'fid'));
            testCase.verifyEqual(nmr.util.detectVendor(d), 'Bruker');
        end

        function testBrukerWithoutFid(testCase)
            % acqus alone is enough for Bruker detection
            d = testCase.makeDir('bruker_no_fid');
            testCase.touch(fullfile(d, 'acqus'));
            testCase.verifyEqual(nmr.util.detectVendor(d), 'Bruker');
        end

        %% --- JEOL detection ---
        function testJeolJdfFile(testCase)
            p = fullfile(testCase.TempDir, 'sample.jdf');
            testCase.touch(p);
            testCase.verifyEqual(nmr.util.detectVendor(p), 'JEOL');
        end

        function testJeolCaseInsensitive(testCase)
            p = fullfile(testCase.TempDir, 'sample.JDF');
            testCase.touch(p);
            testCase.verifyEqual(nmr.util.detectVendor(p), 'JEOL');
        end

        %% --- Unknown ---
        function testUnknownFolder(testCase)
            d = testCase.makeDir('mystery');
            testCase.verifyEqual(nmr.util.detectVendor(d), '');
        end

        function testNonexistentPath(testCase)
            testCase.verifyEqual(nmr.util.detectVendor('/nonexistent/path'), '');
        end

        %% --- Varian priority over Bruker ---
        function testVarianWinsIfBothPresent(testCase)
            % If somehow both fid+procpar and acqus exist, Varian wins (checked first)
            d = testCase.makeDir('mixed.fid');
            testCase.touch(fullfile(d, 'fid'));
            testCase.touch(fullfile(d, 'procpar'));
            testCase.touch(fullfile(d, 'acqus'));
            testCase.verifyEqual(nmr.util.detectVendor(d), 'Varian');
        end

        %% --- JCAMP-DX detection (ADR-026) ---
        function testJcampDxJdxExtension(testCase)
            p = fullfile(testCase.TempDir, 'spectrum.jdx');
            testCase.touch(p);
            testCase.verifyEqual(nmr.util.detectVendor(p), 'JCAMP-DX');
        end

        function testJcampDxDxExtension(testCase)
            p = fullfile(testCase.TempDir, 'spectrum.dx');
            testCase.touch(p);
            testCase.verifyEqual(nmr.util.detectVendor(p), 'JCAMP-DX');
        end

        function testJcampDxCaseInsensitive(testCase)
            p = fullfile(testCase.TempDir, 'spectrum.JDX');
            testCase.touch(p);
            testCase.verifyEqual(nmr.util.detectVendor(p), 'JCAMP-DX');
        end

        function testJcampExtension(testCase)
        % .jcamp extension (NMRShiftDB2 format) should be detected as JCAMP-DX (D-4)
            p = fullfile(testCase.TempDir, 'peaks.jcamp');
            testCase.touch(p);
            testCase.verifyEqual(nmr.util.detectVendor(p), 'JCAMP-DX');
        end

        function testJcampExtensionCaseInsensitive(testCase)
            p = fullfile(testCase.TempDir, 'peaks.JCAMP');
            testCase.touch(p);
            testCase.verifyEqual(nmr.util.detectVendor(p), 'JCAMP-DX');
        end

        %% --- nmrML detection (ADR-026) ---
        function testNmrMlExtension(testCase)
            p = fullfile(testCase.TempDir, 'sample.nmrML');
            testCase.touch(p);
            testCase.verifyEqual(nmr.util.detectVendor(p), 'nmrML');
        end

        function testNmrMlCaseInsensitive(testCase)
            p = fullfile(testCase.TempDir, 'sample.NMRML');
            testCase.touch(p);
            testCase.verifyEqual(nmr.util.detectVendor(p), 'nmrML');
        end
    end
end
