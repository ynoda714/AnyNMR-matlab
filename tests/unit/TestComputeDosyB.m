classdef TestComputeDosyB < matlab.unittest.TestCase
% TestComputeDosyB  nmr.relax.computeDosyB の単体テスト (ADR-030)
%
% 実行方法:
%   addpath(genpath('src'));
%   results = runtests('tests/unit/TestComputeDosyB.m');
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
        function d = makeNmrData(~, varargin)
            % DOSY 必須フィールドを持つ最小 nmrData を組み立てる
            p = inputParser;
            p.CaseSensitive = true;
            addParameter(p, 'nucleus',     '1H');
            addParameter(p, 'dosy_delta',  0.002);
            addParameter(p, 'dosy_Delta',  0.1);
            addParameter(p, 'grad',        linspace(0.02, 0.6, 8)');
            parse(p, varargin{:});
            o = p.Results;

            d.params.nucleus     = o.nucleus;
            d.params.dosy_delta  = o.dosy_delta;
            d.params.dosy_Delta  = o.dosy_Delta;
            d.raw.grad           = o.grad;
        end
    end

    % =========================================================================
    % エラーハンドリング
    % =========================================================================
    methods (Test)

        function testRejectsMissingGrad(testCase)
            d = testCase.makeNmrData();
            d.raw = rmfield(d.raw, 'grad');
            testCase.verifyError( ...
                @() nmr.relax.computeDosyB(d), ...
                'nmr:relax:computeDosyB:noGrad');
        end

        function testRejectsEmptyGrad(testCase)
            d = testCase.makeNmrData();
            d.raw.grad = [];
            testCase.verifyError( ...
                @() nmr.relax.computeDosyB(d), ...
                'nmr:relax:computeDosyB:noGrad');
        end

        function testRejectsMissingDelta(testCase)
            d = testCase.makeNmrData();
            d.params = rmfield(d.params, 'dosy_delta');
            testCase.verifyError( ...
                @() nmr.relax.computeDosyB(d), ...
                'nmr:relax:computeDosyB:noDelta');
        end

        function testRejectsMissingDeltaBig(testCase)
            d = testCase.makeNmrData();
            d.params = rmfield(d.params, 'dosy_Delta');
            testCase.verifyError( ...
                @() nmr.relax.computeDosyB(d), ...
                'nmr:relax:computeDosyB:noDeltaBig');
        end

    end

    % =========================================================================
    % 出力形状と基本性質
    % =========================================================================
    methods (Test)

        function testOutputIsColumnVector(testCase)
            d = testCase.makeNmrData('grad', (0.1:0.1:0.8)');
            b = nmr.relax.computeDosyB(d);
            testCase.verifySize(b, [8 1]);
        end

        function testOutputLengthMatchesGrad(testCase)
            nGrad = 20;
            g = linspace(0.01, 0.5, nGrad)';
            d = testCase.makeNmrData('grad', g);
            b = nmr.relax.computeDosyB(d);
            testCase.verifyLength(b, nGrad);
        end

        function testOutputIsNonnegative(testCase)
            % b-ファクターは非負であること
            d = testCase.makeNmrData();
            b = nmr.relax.computeDosyB(d);
            testCase.verifyTrue(all(b >= 0));
        end

        function testOutputIsMonotonicallyIncreasing(testCase)
            % g が昇順なら b も昇順であること
            d = testCase.makeNmrData('grad', linspace(0.02, 0.6, 16)');
            b = nmr.relax.computeDosyB(d);
            testCase.verifyTrue(all(diff(b) >= 0));
        end

        function testZeroGradGivesZeroB(testCase)
            % g=0 のとき b=0 であること
            d = testCase.makeNmrData('grad', [0; 0.1; 0.2]);
            b = nmr.relax.computeDosyB(d);
            testCase.verifyEqual(b(1), 0.0, 'AbsTol', 1e-30);
        end

    end

    % =========================================================================
    % 数値的正確性
    % =========================================================================
    methods (Test)

        function testBValueFormula_1H(testCase)
            % 1H の既知値で Stejskal-Tanner 公式を直接検証
            % b = (gamma * delta * g)^2 * (Delta - delta/3)
            GAMMA_1H = 2.6752218744e8;   % rad/s/T
            delta = 0.002; Delta = 0.1;
            g = 0.3;   % T/m (単一点)
            b_expected = (GAMMA_1H * delta * g)^2 * (Delta - delta/3);

            d = testCase.makeNmrData('nucleus', '1H', ...
                'dosy_delta', delta, 'dosy_Delta', Delta, 'grad', g);
            b_actual = nmr.relax.computeDosyB(d);
            testCase.verifyEqual(b_actual, b_expected, 'RelTol', 1e-10);
        end

        function testBValueFormula_13C(testCase)
            % 13C のジャイロ磁気比で計算値が変わることを検証
            GAMMA_1H   = 2.6752218744e8;
            gamma_rel  = 0.251450;   % 13C relative gamma
            GAMMA_13C  = gamma_rel * GAMMA_1H;
            delta = 0.003; Delta = 0.12;
            g = 0.4;
            b_expected = (GAMMA_13C * delta * g)^2 * (Delta - delta/3);

            d = testCase.makeNmrData('nucleus', '13C', ...
                'dosy_delta', delta, 'dosy_Delta', Delta, 'grad', g);
            b_actual = nmr.relax.computeDosyB(d);
            testCase.verifyEqual(b_actual, b_expected, 'RelTol', 1e-10);
        end

        function testBValueScalesWithGSquared(testCase)
            % g を 2 倍にすると b は 4 倍になること
            d1 = testCase.makeNmrData('grad', 0.20);
            d2 = testCase.makeNmrData('grad', 0.40);
            b1 = nmr.relax.computeDosyB(d1);
            b2 = nmr.relax.computeDosyB(d2);
            testCase.verifyEqual(b2, 4 * b1, 'RelTol', 1e-10);
        end

        function testBValueScalesWithDeltaSquared(testCase)
            % delta を 2 倍にすると b は 4*(Delta-2*delta/3)/(Delta-delta/3) 倍になること
            % b = (gamma*delta*g)^2 * (Delta - delta/3) なので純粋な delta^2
            % 比例とはならない点を正確に検証する
            delta  = 0.002;
            Delta  = 0.1;   % makeNmrData のデフォルト
            d1 = testCase.makeNmrData('dosy_delta', delta);
            d2 = testCase.makeNmrData('dosy_delta', 2 * delta);
            b1 = nmr.relax.computeDosyB(d1);
            b2 = nmr.relax.computeDosyB(d2);
            expectedRatio = 4 * (Delta - 2*delta/3) / (Delta - delta/3);
            testCase.verifyEqual(b2(1) / b1(1), expectedRatio, 'RelTol', 1e-10);
        end

        function testUnknownNucleusUses1HGamma(testCase)
            % 未登録核種では 1H のジャイロ磁気比で代替し計算が続行できること
            % 注: フォールバックは nmr.util.log.warn (MATLAB warning() ではない)
            d_1H  = testCase.makeNmrData('nucleus', '1H', 'grad', 0.3);
            d_unk = testCase.makeNmrData('nucleus', '999X', 'grad', 0.3);
            b_1H  = nmr.relax.computeDosyB(d_1H);
            b_unk = nmr.relax.computeDosyB(d_unk);
            testCase.verifyEqual(b_unk, b_1H, 'RelTol', 1e-10);
        end

    end

end
