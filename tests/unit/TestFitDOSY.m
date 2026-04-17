classdef TestFitDOSY < matlab.unittest.TestCase
% TestFitDOSY  nmr.relax.fitDOSY の単体テスト (ADR-030)
%
% 実行方法:
%   addpath(genpath('src')); addpath(genpath('tests/util'));
%   results = runtests('tests/unit/TestFitDOSY.m');
%   disp(results);

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
            addpath(genpath(fullfile(root, 'tests', 'util')));
        end
    end

    % =========================================================================
    % ヘルパー
    % =========================================================================
    methods (Access = private)
        function [b, spec] = makeSinglePeak(~, D_true, I0_true, nGrad, noiseAmp)
            % シングルピーク合成データ (ノイズなし/あり)
            gamma = 2.6752218744e8;
            delta = 0.002; Delta = 0.1;
            g = linspace(0.02, 0.60, nGrad)';
            b = (gamma * delta * g).^2 * (Delta - delta/3);
            nPts = 128;
            spec = zeros(nPts, nGrad);
            spec(64, :) = I0_true * exp(-b' * D_true);
            if nargin >= 5 && noiseAmp > 0
                rng(42);
                spec = spec + noiseAmp * randn(size(spec));
            end
        end
    end

    % =========================================================================
    % エラーハンドリング
    % =========================================================================
    methods (Test)

        function testRejectsSizeMismatch(testCase)
            % bValues と specMatrix の列数が不一致 → エラー
            b    = (1:10)';
            spec = rand(50, 8);   % 8 != 10
            testCase.verifyError( ...
                @() nmr.relax.fitDOSY(b, spec), ...
                'nmr:relax:fitDOSY:sizeMismatch');
        end

        function testRejectsNegativeBValues(testCase)
            % 負の b-ファクター → inputParser エラー
            b    = [-1; 0; 1; 2];
            spec = rand(50, 4);
            testCase.verifyError( ...
                @() nmr.relax.fitDOSY(b, spec), ...
                'MATLAB:InputParser:ArgumentFailedValidation');
        end

        function testRejectsComplexSpecMatrix(testCase)
            % 複素数 specMatrix → inputParser エラー
            b    = (1:8)';
            spec = rand(50, 8) + 1i * rand(50, 8);
            testCase.verifyError( ...
                @() nmr.relax.fitDOSY(b, spec), ...
                'MATLAB:InputParser:ArgumentFailedValidation');
        end

    end

    % =========================================================================
    % 出力構造体フィールド検証
    % =========================================================================
    methods (Test)

        function testOutputTopLevelFields(testCase)
            % result に必須トップレベルフィールドが全て存在すること
            [b, spec] = testCase.makeSinglePeak(1e-9, 1.0, 16);
            result = nmr.relax.fitDOSY(b, spec);
            required = {'bValues','D','D_ci','I0','r_squared','converged', ...
                        'signalMask','method','fitOptions','timestamp'};
            for i = 1:numel(required)
                testCase.verifyTrue(isfield(result, required{i}), ...
                    sprintf('result.%s が存在しません', required{i}));
            end
        end

        function testOutputSizes(testCase)
            % D, D_ci, I0, r_squared, converged, signalMask のサイズが [nPts x 1] / [nPts x 2]
            [b, spec] = testCase.makeSinglePeak(1e-9, 1.0, 16);
            nPts   = size(spec, 1);
            result = nmr.relax.fitDOSY(b, spec);
            testCase.verifySize(result.D,          [nPts 1]);
            testCase.verifySize(result.D_ci,       [nPts 2]);
            testCase.verifySize(result.I0,         [nPts 1]);
            testCase.verifySize(result.r_squared,  [nPts 1]);
            testCase.verifySize(result.converged,  [nPts 1]);
            testCase.verifySize(result.signalMask, [nPts 1]);
        end

        function testBValuesStored(testCase)
            % result.bValues が入力 b-ファクターと一致すること
            [b, spec] = testCase.makeSinglePeak(1e-9, 1.0, 16);
            result = nmr.relax.fitDOSY(b, spec);
            testCase.verifyEqual(result.bValues, b);
        end

        function testMethodIsMono_exp(testCase)
            [b, spec] = testCase.makeSinglePeak(1e-9, 1.0, 16);
            result = nmr.relax.fitDOSY(b, spec);
            testCase.verifyEqual(result.method, 'mono_exp');
        end

        function testTimestampNonEmpty(testCase)
            [b, spec] = testCase.makeSinglePeak(1e-9, 1.0, 16);
            result = nmr.relax.fitDOSY(b, spec);
            testCase.verifyNotEmpty(result.timestamp);
            testCase.verifyTrue(ischar(result.timestamp));
        end

        function testFitOptionsFields(testCase)
            [b, spec] = testCase.makeSinglePeak(1e-9, 1.0, 16);
            result = nmr.relax.fitDOSY(b, spec);
            fo = result.fitOptions;
            testCase.verifyTrue(isfield(fo, 'MinSNR'));
            testCase.verifyTrue(isfield(fo, 'MaxIter'));
            testCase.verifyTrue(isfield(fo, 'TolFun'));
            testCase.verifyTrue(isfield(fo, 'TolX'));
        end

    end

    % =========================================================================
    % 単一指数フィット精度 (ノイズなし)
    % =========================================================================
    methods (Test)

        function testD_noiseless_5pct(testCase)
            % ノイズなしで真の D が 5% 以内に回収できること
            D_true = 1e-9;
            [b, spec] = testCase.makeSinglePeak(D_true, 1.0, 16);
            result = nmr.relax.fitDOSY(b, spec, 'MinSNR', 0);
            testCase.verifyEqual(result.D(64), D_true, 'RelTol', 0.05, ...
                'D が真値の 5% 以上ずれています');
        end

        function testI0_noiseless_5pct(testCase)
            % ノイズなしで I0 が真値の 5% 以内に回収できること
            I0_true = 0.75;
            [b, spec] = testCase.makeSinglePeak(1e-9, I0_true, 16);
            result = nmr.relax.fitDOSY(b, spec, 'MinSNR', 0);
            testCase.verifyEqual(result.I0(64), I0_true, 'RelTol', 0.05, ...
                'I0 が真値の 5% 以上ずれています');
        end

        function testR2_noiseless(testCase)
            % ノイズなしで R² > 0.999 であること
            [b, spec] = testCase.makeSinglePeak(1e-9, 1.0, 16);
            result = nmr.relax.fitDOSY(b, spec, 'MinSNR', 0);
            testCase.verifyGreaterThan(result.r_squared(64), 0.999);
        end

        function testConverged_noiseless(testCase)
            % ノイズなしで converged が true であること
            [b, spec] = testCase.makeSinglePeak(1e-9, 1.0, 16);
            result = nmr.relax.fitDOSY(b, spec, 'MinSNR', 0);
            testCase.verifyTrue(result.converged(64));
        end

    end

    % =========================================================================
    % ノイズあり精度検証
    % =========================================================================
    methods (Test)

        function testD_noisy_10pct(testCase)
            % 1% ノイズ付きデータで D が真値の 10% 以内
            % g_max=0.20 にして b_max*D ≈ 1.1 (過減衰を回避)
            D_true = 1e-9;
            gamma  = 2.6752218744e8;
            delta  = 0.002; Delta = 0.1;
            g      = linspace(0.02, 0.20, 16)';
            b      = (gamma * delta * g).^2 * (Delta - delta/3);
            nPts   = 128;
            rng(42);
            spec   = zeros(nPts, 16);
            spec(64, :) = 1.0 * exp(-b' * D_true);
            spec   = spec + 0.01 * randn(size(spec));
            result = nmr.relax.fitDOSY(b, spec, 'MinSNR', 3);
            testCase.verifyEqual(result.D(64), D_true, 'RelTol', 0.10, ...
                'D (ノイズあり) が真値の 10% 以上ずれています');
        end

        function testD_noisy_CI_contains_true(testCase)
            % 0.5% ノイズあり 95% CI が真値を含むこと
            % noiseless では confint が NaN になるため微小ノイズを付与
            D_true = 5e-10;
            gamma  = 2.6752218744e8;
            delta  = 0.002; Delta = 0.1;
            g      = linspace(0.02, 0.20, 16)';
            b      = (gamma * delta * g).^2 * (Delta - delta/3);
            nPts   = 128;
            rng(7);
            spec   = zeros(nPts, 16);
            spec(64, :) = 1.0 * exp(-b' * D_true);
            spec   = spec + 0.005 * randn(size(spec));
            result = nmr.relax.fitDOSY(b, spec, 'MinSNR', 3);
            ci = result.D_ci(64, :);
            testCase.verifyGreaterThanOrEqual(D_true, ci(1));
            testCase.verifyLessThanOrEqual(D_true,    ci(2));
        end

    end

    % =========================================================================
    % SNR フィルタ
    % =========================================================================
    methods (Test)

        function testSignalMask_noPeak_isAllFalse(testCase)
            % スペクトルが全ゼロ → MinSNR > 0 では signalMask が全 false
            b    = (1:16)';
            spec = zeros(64, 16);
            result = nmr.relax.fitDOSY(b, spec, 'MinSNR', 1.0);
            testCase.verifyFalse(any(result.signalMask));
        end

        function testSignalMask_minSNR0_fitAll(testCase)
            % MinSNR=0 では SNR フィルタを無効化し、非ゼロ点を全てフィットすること
            % (ゼロ振幅点は peakAmp==0 で正常にスキップされる)
            [b, spec] = testCase.makeSinglePeak(1e-9, 1.0, 16);
            result = nmr.relax.fitDOSY(b, spec, 'MinSNR', 0);
            % シングルピーク → 非ゼロ行は 1 点だけ signalMask=true
            testCase.verifyEqual(sum(result.signalMask), 1);
        end

        function testNaN_where_not_fitted(testCase)
            % フィットしなかった点は D が NaN であること
            [b, spec] = testCase.makeSinglePeak(1e-9, 1.0, 16);
            result = nmr.relax.fitDOSY(b, spec, 'MinSNR', 3.0);
            noFit = ~result.signalMask;
            testCase.verifyTrue(all(isnan(result.D(noFit))));
        end

    end

    % =========================================================================
    % 複数ピーク (generateSyntheticDosyData 使用)
    % =========================================================================
    methods (Test)

        function testTwoSpeciesD_5pct(testCase)
            % 2 種混合: 各 D が真値の 5% 以内で回収できること
            data = generateSyntheticDosyData('noiseAmp', 0);
            result = nmr.relax.fitDOSY(data.bValues, data.specMatrix, 'MinSNR', 0);
            for k = 1:numel(data.species)
                idx   = data.species(k).ppmIdx;
                D_ref = data.species(k).D;
                testCase.verifyEqual(result.D(idx), D_ref, 'RelTol', 0.05, ...
                    sprintf('species(%d): D が真値の 5%% 以上ずれています', k));
            end
        end

        function testTwoSpeciesSignalMask_bothTrue(testCase)
            % 2 ピーク点が signalMask = true であること
            data = generateSyntheticDosyData('noiseAmp', 0);
            result = nmr.relax.fitDOSY(data.bValues, data.specMatrix, 'MinSNR', 3.0);
            for k = 1:numel(data.species)
                idx = data.species(k).ppmIdx;
                testCase.verifyTrue(result.signalMask(idx), ...
                    sprintf('species(%d) の signalMask が false です', k));
            end
        end

        function testNonPeakPointsNaN(testCase)
            % ピーク外 (ゼロ) 点の D が NaN であること
            data = generateSyntheticDosyData('noiseAmp', 0);
            result = nmr.relax.fitDOSY(data.bValues, data.specMatrix, 'MinSNR', 0.5);
            % ゼロ行 → signalMask=false → D=NaN
            zeroRows = all(data.specMatrix == 0, 2);
            testCase.verifyTrue(all(isnan(result.D(zeroRows))));
        end

    end

    % =========================================================================
    % Name-Value オプション検証
    % =========================================================================
    methods (Test)

        function testCustomMinSNR_storesInFitOptions(testCase)
            [b, spec] = testCase.makeSinglePeak(1e-9, 1.0, 16);
            result = nmr.relax.fitDOSY(b, spec, 'MinSNR', 5.0);
            testCase.verifyEqual(result.fitOptions.MinSNR, 5.0);
        end

        function testCustomMaxIter_storesInFitOptions(testCase)
            [b, spec] = testCase.makeSinglePeak(1e-9, 1.0, 16);
            result = nmr.relax.fitDOSY(b, spec, 'MaxIter', 500);
            testCase.verifyEqual(result.fitOptions.MaxIter, 500);
        end

    end

end
