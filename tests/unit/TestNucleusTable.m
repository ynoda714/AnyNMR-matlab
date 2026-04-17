classdef TestNucleusTable < matlab.unittest.TestCase
% TestNucleusTable - Unit tests for nmr.util.nucleusTable

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            addpath(genpath(fullfile(fileparts(fileparts(fileparts( ...
                mfilename('fullpath')))), 'src')));
        end
    end

    methods (Test)
        %% --- get() ---
        function testGet1H(testCase)
            info = nmr.util.nucleusTable.get('1H');
            testCase.verifyEqual(info.nucleus, '1H');
            testCase.verifyEqual(info.gamma_rel, 1.0, 'AbsTol', 1e-6);
        end

        function testGet13C(testCase)
            info = nmr.util.nucleusTable.get('13C');
            testCase.verifyEqual(info.nucleus, '13C');
            testCase.verifyGreaterThan(info.gamma_rel, 0.2);
            testCase.verifyLessThan(info.gamma_rel, 0.3);
        end

        function testGetUnknownThrows(testCase)
            testCase.verifyError( ...
                @() nmr.util.nucleusTable.get('42X'), ...
                'nmr:util:nucleusTable:unknown');
        end

        function testGetHasRequiredFields(testCase)
            info = nmr.util.nucleusTable.get('1H');
            testCase.verifyTrue(isfield(info, 'gamma_rel'));
            testCase.verifyTrue(isfield(info, 'ppm_min'));
            testCase.verifyTrue(isfield(info, 'ppm_max'));
        end

        %% --- isKnown() ---
        function testIsKnownTrue(testCase)
            testCase.verifyTrue(nmr.util.nucleusTable.isKnown('1H'));
            testCase.verifyTrue(nmr.util.nucleusTable.isKnown('13C'));
            testCase.verifyTrue(nmr.util.nucleusTable.isKnown('19F'));
            testCase.verifyTrue(nmr.util.nucleusTable.isKnown('31P'));
        end

        function testIsKnownFalse(testCase)
            testCase.verifyFalse(nmr.util.nucleusTable.isKnown('42X'));
            testCase.verifyFalse(nmr.util.nucleusTable.isKnown('H1'));
        end

        %% --- inferBf() ---
        function testInferBf13C(testCase)
            % 13C at ~600 MHz 1H ≈ 150.87 MHz
            bf13C = nmr.util.nucleusTable.inferBf('13C', 600.0);
            testCase.verifyGreaterThan(bf13C, 140);
            testCase.verifyLessThan(bf13C, 160);
        end

        function testInferBf1HIsItself(testCase)
            bf1H = nmr.util.nucleusTable.inferBf('1H', 400.0);
            testCase.verifyEqual(bf1H, 400.0, 'AbsTol', 1e-6);
        end

        %% --- isPpmInRange() ---
        function testPpmInRangeNormal1H(testCase)
            % 1H typical 10 ppm range
            testCase.verifyTrue(nmr.util.nucleusTable.isPpmInRange('1H', 20));
        end

        function testPpmInRangeOutrageous1H(testCase)
            % 1H 10000 ppm would be suspicious
            testCase.verifyFalse(nmr.util.nucleusTable.isPpmInRange('1H', 10000));
        end

        %% --- list() ---
        function testListContains1H(testCase)
            nuclei = nmr.util.nucleusTable.list();
            testCase.verifyTrue(any(strcmp(nuclei, '1H')));
            testCase.verifyTrue(any(strcmp(nuclei, '13C')));
        end

        function testListReturnsCellArray(testCase)
            nuclei = nmr.util.nucleusTable.list();
            testCase.verifyClass(nuclei, 'cell');
        end
    end
end
