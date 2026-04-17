classdef TestAttachDosy < matlab.unittest.TestCase
% TestAttachDosy  nmr.relax.attachDosy の単体テスト (ADR-030)
%
% 実行方法:
%   addpath(genpath('src'));
%   results = runtests('tests/unit/TestAttachDosy.m');
%   disp(results);

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
        end
    end

    % =========================================================================
    % ヘルパー
    % =========================================================================
    methods (Access = private)
        function result = makeResult(~)
            % 最小限の fitDOSY 風 result 構造体
            result.bValues    = (0:3)';
            result.D          = [NaN; 1e-9; NaN; NaN];
            result.D_ci       = NaN(4, 2);
            result.I0         = NaN(4, 1);
            result.r_squared  = NaN(4, 1);
            result.converged  = false(4, 1);
            result.signalMask = false(4, 1);
            result.method     = 'mono_exp';
            result.fitOptions = struct('MinSNR', 3.0);
            result.timestamp  = '2026-04-03 00:00:00';
        end

        function d = makeNmrData(~)
            % 最小 nmrData (proc.history なし)
            d.raw.fid   = rand(64, 1) + 1i * rand(64, 1);
            d.proc.isFT = false;
            % proc.history は意図的に未設定
        end
    end

    % =========================================================================
    % エラーハンドリング
    % =========================================================================
    methods (Test)

        function testRejectsNonStructNmrData(testCase)
            result = testCase.makeResult();
            testCase.verifyError( ...
                @() nmr.relax.attachDosy('not_a_struct', result), ...
                'nmr:relax:attachDosy:badInput');
        end

        function testRejectsResultWithoutD(testCase)
            d = testCase.makeNmrData();
            bad = struct('bValues', (0:3)', 'method', 'mono_exp');  % .D なし
            testCase.verifyError( ...
                @() nmr.relax.attachDosy(d, bad), ...
                'nmr:relax:attachDosy:badResult');
        end

        function testRejectsNonStructResult(testCase)
            d = testCase.makeNmrData();
            testCase.verifyError( ...
                @() nmr.relax.attachDosy(d, 'not_a_struct'), ...
                'nmr:relax:attachDosy:badResult');
        end

    end

    % =========================================================================
    % nmrData.dosy への書き込み
    % =========================================================================
    methods (Test)

        function testDosyFieldSet(testCase)
            d      = testCase.makeNmrData();
            result = testCase.makeResult();
            d2     = nmr.relax.attachDosy(d, result);
            testCase.verifyTrue(isfield(d2, 'dosy'));
        end

        function testDosyContainsDField(testCase)
            d      = testCase.makeNmrData();
            result = testCase.makeResult();
            d2     = nmr.relax.attachDosy(d, result);
            testCase.verifyTrue(isfield(d2.dosy, 'D'));
        end

        function testDosyDMatchesResult(testCase)
            d      = testCase.makeNmrData();
            result = testCase.makeResult();
            d2     = nmr.relax.attachDosy(d, result);
            testCase.verifyEqual(d2.dosy.D, result.D);
        end

        function testDosyMethodStored(testCase)
            d      = testCase.makeNmrData();
            result = testCase.makeResult();
            d2     = nmr.relax.attachDosy(d, result);
            testCase.verifyEqual(d2.dosy.method, 'mono_exp');
        end

        function testDosyBValuesStored(testCase)
            d      = testCase.makeNmrData();
            result = testCase.makeResult();
            d2     = nmr.relax.attachDosy(d, result);
            testCase.verifyEqual(d2.dosy.bValues, result.bValues);
        end

    end

    % =========================================================================
    % proc.history 記録
    % =========================================================================
    methods (Test)

        function testHistoryAppended(testCase)
            % proc.history が存在しない場合に新規作成されること
            d      = testCase.makeNmrData();
            result = testCase.makeResult();
            d2     = nmr.relax.attachDosy(d, result);
            testCase.verifyTrue(isfield(d2.proc, 'history'));
        end

        function testHistoryOperationName(testCase)
            d      = testCase.makeNmrData();
            result = testCase.makeResult();
            d2     = nmr.relax.attachDosy(d, result);
            testCase.verifyEqual(d2.proc.history(end).operation, 'attachDosy');
        end

        function testHistoryTimestampNonEmpty(testCase)
            d      = testCase.makeNmrData();
            result = testCase.makeResult();
            d2     = nmr.relax.attachDosy(d, result);
            testCase.verifyNotEmpty(d2.proc.history(end).timestamp);
        end

        function testHistoryParamsHasMethod(testCase)
            d      = testCase.makeNmrData();
            result = testCase.makeResult();
            d2     = nmr.relax.attachDosy(d, result);
            testCase.verifyTrue(isfield(d2.proc.history(end).params, 'method'));
        end

        function testHistoryParamsHasNFitted(testCase)
            % history.params.nFitted が signalMask の sum と一致すること
            d      = testCase.makeNmrData();
            result = testCase.makeResult();
            result.signalMask = logical([0; 1; 1; 0]);  % 2 points fitted
            d2     = nmr.relax.attachDosy(d, result);
            testCase.verifyTrue(isfield(d2.proc.history(end).params, 'nFitted'), ...
                'history.params.nFitted must be present');
            testCase.verifyEqual(d2.proc.history(end).params.nFitted, 2, ...
                'history.params.nFitted must equal sum(signalMask)');
        end

        function testHistoryParamsHasNConverged(testCase)
            % history.params.nConverged が converged の sum と一致すること
            d      = testCase.makeNmrData();
            result = testCase.makeResult();
            result.converged = logical([0; 1; 0; 0]);   % 1 converged
            d2     = nmr.relax.attachDosy(d, result);
            testCase.verifyTrue(isfield(d2.proc.history(end).params, 'nConverged'), ...
                'history.params.nConverged must be present');
            testCase.verifyEqual(d2.proc.history(end).params.nConverged, 1, ...
                'history.params.nConverged must equal sum(converged)');
        end

        function testHistoryAppendedNotReplaced(testCase)
            % 既存 proc.history に追記されること (上書きでないこと)
            d         = testCase.makeNmrData();
            d.proc.history(1).operation = 'prev_op';
            d.proc.history(1).params    = struct();
            d.proc.history(1).timestamp = '2026-01-01 00:00:00';
            result = testCase.makeResult();
            d2     = nmr.relax.attachDosy(d, result);
            testCase.verifyLength(d2.proc.history, 2);
            testCase.verifyEqual(d2.proc.history(1).operation, 'prev_op');
            testCase.verifyEqual(d2.proc.history(2).operation, 'attachDosy');
        end

    end

    % =========================================================================
    % 元の nmrData 不変性
    % =========================================================================
    methods (Test)

        function testOriginalNmrDataUnchanged(testCase)
            % attachDosy は入力 nmrData を変更しないこと
            d      = testCase.makeNmrData();
            result = testCase.makeResult();
            nmr.relax.attachDosy(d, result);
            testCase.verifyFalse(isfield(d, 'dosy'), ...
                '入力 nmrData が変更されてはいけません');
        end

    end

end
