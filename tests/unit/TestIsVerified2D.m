classdef TestIsVerified2D < matlab.unittest.TestCase
% TestIsVerified2D - Unit tests for nmr.util.isVerified2D

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            addpath(genpath(fullfile(fileparts(fileparts(fileparts( ...
                mfilename('fullpath')))), 'src')));
        end
    end

    methods (Access = private)
        function nd = make2D(~, experiment)
            nd.raw.dim  = 2;
            nd.info.experiment = experiment;
        end

        function nd = make1D(~, experiment)
            nd.raw.dim  = 1;
            nd.info.experiment = experiment;
        end
    end

    methods (Test)
        %% --- 1D は常に false ---
        function test1DAlwaysFalse(testCase)
            nd = testCase.make1D('cosy');
            testCase.verifyFalse(nmr.util.isVerified2D(nd));
        end

        %% --- dim フィールド欠落 → false ---
        function testMissingDim(testCase)
            nd.info.experiment = 'cosy';
            testCase.verifyFalse(nmr.util.isVerified2D(nd));
        end

        %% --- experiment フィールド欠落 → false (fail-safe) ---
        function testMissingExperimentField(testCase)
            nd.raw.dim = 2;
            nd.info.nucleus = '1H';
            testCase.verifyFalse(nmr.util.isVerified2D(nd));
        end

        %% --- info フィールド欠落 → false ---
        function testMissingInfoField(testCase)
            nd.raw.dim = 2;
            testCase.verifyFalse(nmr.util.isVerified2D(nd));
        end

        %% --- experiment が空 → false (fail-safe) ---
        function testEmptyExperiment(testCase)
            nd = testCase.make2D('');
            testCase.verifyFalse(nmr.util.isVerified2D(nd));
        end

        %% --- COSY family → true ---
        function testCosy(testCase)
            testCase.verifyTrue(nmr.util.isVerified2D(testCase.make2D('cosy')));
        end

        function testCosyQf(testCase)
            testCase.verifyTrue(nmr.util.isVerified2D(testCase.make2D('cosyqf')));
        end

        function testGcosy(testCase)
            testCase.verifyTrue(nmr.util.isVerified2D(testCase.make2D('gcosy')));
        end

        function testDqfcosy(testCase)
            testCase.verifyFalse(nmr.util.isVerified2D(testCase.make2D('dqfcosy')));
        end

        %% --- HSQC family → true ---
        function testHsqc(testCase)
            testCase.verifyTrue(nmr.util.isVerified2D(testCase.make2D('hsqc')));
        end

        function testHsqcEtgp(testCase)
            testCase.verifyTrue(nmr.util.isVerified2D(testCase.make2D('hsqcetgp')));
        end

        function testGhsqc(testCase)
            testCase.verifyTrue(nmr.util.isVerified2D(testCase.make2D('ghsqc')));
        end

        function testDeptHsqc(testCase)
            testCase.verifyTrue(nmr.util.isVerified2D(testCase.make2D('dept-hsqc')));
        end

        %% --- HMBC family → true ---
        function testHmbc(testCase)
            testCase.verifyTrue(nmr.util.isVerified2D(testCase.make2D('hmbc')));
        end

        function testHmbcGplpndqf(testCase)
            testCase.verifyTrue(nmr.util.isVerified2D(testCase.make2D('hmbcgplpndqf')));
        end

        function testGhmbc(testCase)
            testCase.verifyTrue(nmr.util.isVerified2D(testCase.make2D('ghmbc')));
        end

        %% --- 大文字小文字の正規化 ---
        function testCaseNormalizationUpper(testCase)
            testCase.verifyTrue(nmr.util.isVerified2D(testCase.make2D('COSY')));
        end

        function testCaseNormalizationMixed(testCase)
            testCase.verifyTrue(nmr.util.isVerified2D(testCase.make2D('HSQCETGP')));
        end

        function testCaseNormalizationHmbc(testCase)
            testCase.verifyTrue(nmr.util.isVerified2D(testCase.make2D('HMBC')));
        end

        %% --- 前後空白の正規化 ---
        function testTrimWhitespace(testCase)
            testCase.verifyTrue(nmr.util.isVerified2D(testCase.make2D('  cosy  ')));
        end

        %% --- 未検証実験タイプ → false ---
        function testNoesyFalse(testCase)
            % NOESY: Bruker ✅ / Varian ✅ / JEOL ⬜ → not all-vendor
            testCase.verifyFalse(nmr.util.isVerified2D(testCase.make2D('noesy')));
        end

        function testNoesyphswFalse(testCase)
            testCase.verifyFalse(nmr.util.isVerified2D(testCase.make2D('noesyphsw')));
        end

        function testRoesyFalse(testCase)
            testCase.verifyFalse(nmr.util.isVerified2D(testCase.make2D('roesy')));
        end

        function testRoesyphprFalse(testCase)
            testCase.verifyFalse(nmr.util.isVerified2D(testCase.make2D('roesyphpr')));
        end

        function testTocsyFalse(testCase)
            testCase.verifyFalse(nmr.util.isVerified2D(testCase.make2D('tocsy')));
        end

        function testUnknownFalse(testCase)
            testCase.verifyFalse(nmr.util.isVerified2D(testCase.make2D('unknown_exp')));
        end

        function testDosyFalse(testCase)
            % DOSY is 2D but uses separate pipeline; not in verified list
            testCase.verifyFalse(nmr.util.isVerified2D(testCase.make2D('dosy')));
        end

        %% --- string 型入力 ---
        function testStringInput(testCase)
            nd.raw.dim = 2;
            nd.info.experiment = "cosy";   % MATLAB string (not char)
            testCase.verifyTrue(nmr.util.isVerified2D(nd));
        end

        %% --- 非構造体入力 (防御) ---
        function testNonStructInput(testCase)
            testCase.verifyFalse(nmr.util.isVerified2D([]));
        end
    end
end
