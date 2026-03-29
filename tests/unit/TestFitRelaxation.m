classdef TestFitRelaxation < matlab.unittest.TestCase
% TestFitRelaxation  nmr.relax.fitRelaxation の単体テスト
%
% 実行方法:
%   addpath(genpath('src'));
%   results = runtests('tests/unit/TestFitRelaxation.m');
%   disp(results);

    % =========================================================================
    % テスト固定値
    % =========================================================================
    properties (Constant)
        % T1_IR: M(τ) = M0*(1 - c*exp(-τ/T1))
        T1_IR_delays     = [0.01; 0.05; 0.1; 0.2; 0.5; 1.0; 2.0; 5.0]
        T1_IR_T1_true    = 1.2
        T1_IR_M0_true    = 100.0
        T1_IR_c_true     = 2.0

        % T1_SR: M(τ) = M0*(1 - exp(-τ/T1))
        T1_SR_delays     = [0.1; 0.5; 1.0; 2.0; 5.0; 10.0]
        T1_SR_T1_true    = 2.0
        T1_SR_M0_true    = 50.0

        % T2_CPMG: M(t) = M0*exp(-t/T2)
        T2_CPMG_delays   = [0.01; 0.05; 0.1; 0.2; 0.5; 1.0]
        T2_CPMG_T2_true  = 0.3
        T2_CPMG_M0_true  = 200.0
    end

    % =========================================================================
    % ヘルパーメソッド
    % =========================================================================
    methods (Access = private)
        function y = makeT1IR(testCase)  %#ok<MANU>
            y = testCase.T1_IR_M0_true * ( ...
                1 - testCase.T1_IR_c_true * exp(-testCase.T1_IR_delays / testCase.T1_IR_T1_true));
        end

        function y = makeT1SR(testCase)  %#ok<MANU>
            y = testCase.T1_SR_M0_true * ( ...
                1 - exp(-testCase.T1_SR_delays / testCase.T1_SR_T1_true));
        end

        function y = makeT2CPMG(testCase)  %#ok<MANU>
            y = testCase.T2_CPMG_M0_true * exp(-testCase.T2_CPMG_delays / testCase.T2_CPMG_T2_true);
        end
    end

    % =========================================================================
    % T1 Inversion Recovery
    % =========================================================================
    methods (Test)

        function testT1_IR_T1_noiseless(testCase)
            % T1 値がノイズなしデータで 1% 以内に収束すること
            y      = testCase.makeT1IR();
            result = nmr.relax.fitRelaxation(testCase.T1_IR_delays, y, 'T1_IR');
            testCase.verifyEqual(result.fits(1).T_value, testCase.T1_IR_T1_true, ...
                'RelTol', 0.01, 'T1_IR: T_value が真値から 1% 以上ずれています');
        end

        function testT1_IR_M0_noiseless(testCase)
            % M0 値がノイズなしデータで 1% 以内に収束すること
            y      = testCase.makeT1IR();
            result = nmr.relax.fitRelaxation(testCase.T1_IR_delays, y, 'T1_IR');
            testCase.verifyEqual(result.fits(1).M0, testCase.T1_IR_M0_true, ...
                'RelTol', 0.01, 'T1_IR: M0 が真値から 1% 以上ずれています');
        end

        function testT1_IR_c_noiseless(testCase)
            % c パラメータがノイズなしデータで 1% 以内に収束すること
            y      = testCase.makeT1IR();
            result = nmr.relax.fitRelaxation(testCase.T1_IR_delays, y, 'T1_IR');
            testCase.verifyEqual(result.fits(1).c, testCase.T1_IR_c_true, ...
                'RelTol', 0.01, 'T1_IR: c が真値から 1% 以上ずれています');
        end

        function testT1_IR_r2_noiseless(testCase)
            % ノイズなしデータで R² > 0.999 であること
            y      = testCase.makeT1IR();
            result = nmr.relax.fitRelaxation(testCase.T1_IR_delays, y, 'T1_IR');
            testCase.verifyGreaterThan(result.fits(1).r_squared, 0.999);
        end

        function testT1_IR_converged(testCase)
            y      = testCase.makeT1IR();
            result = nmr.relax.fitRelaxation(testCase.T1_IR_delays, y, 'T1_IR');
            testCase.verifyTrue(result.fits(1).converged);
        end

        function testT1_IR_noisy(testCase)
            % 1% ノイズ付きデータで T1 が真値の 5% 以内に収まること
            rng(42);
            y      = testCase.makeT1IR();
            y_noisy = y + 0.01 * testCase.T1_IR_M0_true * randn(size(y));
            result = nmr.relax.fitRelaxation(testCase.T1_IR_delays, y_noisy, 'T1_IR');
            testCase.verifyEqual(result.fits(1).T_value, testCase.T1_IR_T1_true, ...
                'RelTol', 0.05, 'T1_IR ノイズあり: T_value が 5% 以上ずれています');
        end

        function testT1_IR_ci_contains_true(testCase)
            % 95% CI が真値 T1 を含むこと (ノイズなし = CI が真値を囲む)
            y      = testCase.makeT1IR();
            result = nmr.relax.fitRelaxation(testCase.T1_IR_delays, y, 'T1_IR');
            ci     = result.fits(1).T_ci;
            testCase.verifyGreaterThanOrEqual(testCase.T1_IR_T1_true, ci(1));
            testCase.verifyLessThanOrEqual(testCase.T1_IR_T1_true,    ci(2));
        end

        function testT1_IR_multiRegion(testCase)
            % 2 領域を同時フィットできること
            delays = testCase.T1_IR_delays;
            y1 = 100 * (1 - 2*exp(-delays/1.0));
            y2 =  50 * (1 - 2*exp(-delays/2.0));
            ints = [y1, y2]';               % 2×N
            result = nmr.relax.fitRelaxation(delays, ints, 'T1_IR');
            testCase.verifyEqual(result.nRegions, 2);
            testCase.verifyEqual(result.fits(1).T_value, 1.0, 'RelTol', 0.01);
            testCase.verifyEqual(result.fits(2).T_value, 2.0, 'RelTol', 0.01);
        end

    end

    % =========================================================================
    % T1 Saturation Recovery
    % =========================================================================
    methods (Test)

        function testT1_SR_T1_noiseless(testCase)
            y      = testCase.makeT1SR();
            result = nmr.relax.fitRelaxation(testCase.T1_SR_delays, y, 'T1_SR');
            testCase.verifyEqual(result.fits(1).T_value, testCase.T1_SR_T1_true, ...
                'RelTol', 0.01);
        end

        function testT1_SR_M0_noiseless(testCase)
            y      = testCase.makeT1SR();
            result = nmr.relax.fitRelaxation(testCase.T1_SR_delays, y, 'T1_SR');
            testCase.verifyEqual(result.fits(1).M0, testCase.T1_SR_M0_true, ...
                'RelTol', 0.01);
        end

        function testT1_SR_r2_noiseless(testCase)
            y      = testCase.makeT1SR();
            result = nmr.relax.fitRelaxation(testCase.T1_SR_delays, y, 'T1_SR');
            testCase.verifyGreaterThan(result.fits(1).r_squared, 0.999);
        end

        function testT1_SR_c_is_nan(testCase)
            % T1_SR では c フィールドが NaN であること (T1_IR 専用パラメータ)
            y      = testCase.makeT1SR();
            result = nmr.relax.fitRelaxation(testCase.T1_SR_delays, y, 'T1_SR');
            testCase.verifyTrue(isnan(result.fits(1).c));
            testCase.verifyTrue(all(isnan(result.fits(1).c_ci)));
        end

        function testT1_SR_noisy(testCase)
            % 1% ノイズ付きデータで T1 が真値の 5% 以内
            rng(7);
            y       = testCase.makeT1SR();
            y_noisy = y + 0.01 * testCase.T1_SR_M0_true * randn(size(y));
            result  = nmr.relax.fitRelaxation(testCase.T1_SR_delays, y_noisy, 'T1_SR');
            testCase.verifyEqual(result.fits(1).T_value, testCase.T1_SR_T1_true, ...
                'RelTol', 0.05);
        end

    end

    % =========================================================================
    % T2 CPMG
    % =========================================================================
    methods (Test)

        function testT2_CPMG_T2_noiseless(testCase)
            y      = testCase.makeT2CPMG();
            result = nmr.relax.fitRelaxation(testCase.T2_CPMG_delays, y, 'T2_CPMG');
            testCase.verifyEqual(result.fits(1).T_value, testCase.T2_CPMG_T2_true, ...
                'RelTol', 0.01);
        end

        function testT2_CPMG_M0_noiseless(testCase)
            y      = testCase.makeT2CPMG();
            result = nmr.relax.fitRelaxation(testCase.T2_CPMG_delays, y, 'T2_CPMG');
            testCase.verifyEqual(result.fits(1).M0, testCase.T2_CPMG_M0_true, ...
                'RelTol', 0.01);
        end

        function testT2_CPMG_r2_noiseless(testCase)
            y      = testCase.makeT2CPMG();
            result = nmr.relax.fitRelaxation(testCase.T2_CPMG_delays, y, 'T2_CPMG');
            testCase.verifyGreaterThan(result.fits(1).r_squared, 0.999);
        end

        function testT2_CPMG_c_is_nan(testCase)
            % T2_CPMG では c フィールドが NaN であること
            y      = testCase.makeT2CPMG();
            result = nmr.relax.fitRelaxation(testCase.T2_CPMG_delays, y, 'T2_CPMG');
            testCase.verifyTrue(isnan(result.fits(1).c));
            testCase.verifyTrue(all(isnan(result.fits(1).c_ci)));
        end

        function testT2_CPMG_noisy(testCase)
            % 1% ノイズ付きデータで T2 が真値の 5% 以内
            rng(99);
            y       = testCase.makeT2CPMG();
            y_noisy = y + 0.01 * testCase.T2_CPMG_M0_true * randn(size(y));
            result  = nmr.relax.fitRelaxation(testCase.T2_CPMG_delays, y_noisy, 'T2_CPMG');
            testCase.verifyEqual(result.fits(1).T_value, testCase.T2_CPMG_T2_true, ...
                'RelTol', 0.05);
        end

        function testT2_CPMG_multiRegion_2x6(testCase)
            % 複数領域 (2×6 行列) を同時フィットできること
            delays = testCase.T2_CPMG_delays;
            y1 = 200 * exp(-delays/0.3);
            y2 = 150 * exp(-delays/0.6);
            ints = [y1, y2]';           % 2×6
            result = nmr.relax.fitRelaxation(delays, ints, 'T2_CPMG');
            testCase.verifyEqual(result.nRegions, 2);
            testCase.verifyEqual(result.fits(1).T_value, 0.3, 'RelTol', 0.01);
            testCase.verifyEqual(result.fits(2).T_value, 0.6, 'RelTol', 0.01);
        end

    end

    % =========================================================================
    % 出力構造体フィールド検証
    % =========================================================================
    methods (Test)

        function testOutputTopLevelFields_T1_IR(testCase)
            % result に必須トップレベルフィールドが全て存在すること
            y      = testCase.makeT1IR();
            result = nmr.relax.fitRelaxation(testCase.T1_IR_delays, y, 'T1_IR');
            required = {'experiment','delays','nRegions','nPoints','model', ...
                        'fitOptions','fits','timestamp'};
            for i = 1:numel(required)
                testCase.verifyTrue(isfield(result, required{i}), ...
                    sprintf('フィールド result.%s が存在しません', required{i}));
            end
        end

        function testOutputFitsSubFields(testCase)
            % result.fits(1) に必須サブフィールドが全て存在すること
            y      = testCase.makeT2CPMG();
            result = nmr.relax.fitRelaxation(testCase.T2_CPMG_delays, y, 'T2_CPMG');
            required = {'T_value','T_ci','M0','M0_ci','c','c_ci', ...
                        'intensities_obs','intensities_fit','residuals', ...
                        'r_squared','rmse','converged'};
            for i = 1:numel(required)
                testCase.verifyTrue(isfield(result.fits(1), required{i}), ...
                    sprintf('フィールド result.fits(1).%s が存在しません', required{i}));
            end
        end

        function testFitOptionsFields(testCase)
            y      = testCase.makeT1SR();
            result = nmr.relax.fitRelaxation(testCase.T1_SR_delays, y, 'T1_SR');
            fo     = result.fitOptions;
            testCase.verifyTrue(isfield(fo, 'MaxIter'));
            testCase.verifyTrue(isfield(fo, 'TolFun'));
            testCase.verifyTrue(isfield(fo, 'TolX'));
            testCase.verifyTrue(isfield(fo, 'Robust'));
        end

    end

    % =========================================================================
    % メタデータ整合性
    % =========================================================================
    methods (Test)

        function testExperimentField_T1_IR(testCase)
            y      = testCase.makeT1IR();
            result = nmr.relax.fitRelaxation(testCase.T1_IR_delays, y, 'T1_IR');
            testCase.verifyEqual(result.experiment, 'T1_IR');
        end

        function testExperimentField_T2_CPMG(testCase)
            y      = testCase.makeT2CPMG();
            result = nmr.relax.fitRelaxation(testCase.T2_CPMG_delays, y, 'T2_CPMG');
            testCase.verifyEqual(result.experiment, 'T2_CPMG');
        end

        function testDelaysStored(testCase)
            % result.delays が入力遅延時間と一致すること
            y      = testCase.makeT1IR();
            result = nmr.relax.fitRelaxation(testCase.T1_IR_delays, y, 'T1_IR');
            testCase.verifyEqual(result.delays, testCase.T1_IR_delays);
        end

        function testNRegions_single(testCase)
            y      = testCase.makeT1IR();
            result = nmr.relax.fitRelaxation(testCase.T1_IR_delays, y, 'T1_IR');
            testCase.verifyEqual(result.nRegions, 1);
        end

        function testNPoints(testCase)
            y      = testCase.makeT1IR();
            result = nmr.relax.fitRelaxation(testCase.T1_IR_delays, y, 'T1_IR');
            testCase.verifyEqual(result.nPoints, numel(testCase.T1_IR_delays));
        end

        function testModelStr_T1_IR(testCase)
            y      = testCase.makeT1IR();
            result = nmr.relax.fitRelaxation(testCase.T1_IR_delays, y, 'T1_IR');
            testCase.verifyEqual(result.model, 'M0 * (1 - c * exp(-x/T1))');
        end

        function testModelStr_T1_SR(testCase)
            y      = testCase.makeT1SR();
            result = nmr.relax.fitRelaxation(testCase.T1_SR_delays, y, 'T1_SR');
            testCase.verifyEqual(result.model, 'M0 * (1 - exp(-x/T1))');
        end

        function testModelStr_T2_CPMG(testCase)
            y      = testCase.makeT2CPMG();
            result = nmr.relax.fitRelaxation(testCase.T2_CPMG_delays, y, 'T2_CPMG');
            testCase.verifyEqual(result.model, 'M0 * exp(-x/T2)');
        end

        function testTimestamp_nonEmpty(testCase)
            y      = testCase.makeT1IR();
            result = nmr.relax.fitRelaxation(testCase.T1_IR_delays, y, 'T1_IR');
            testCase.verifyNotEmpty(result.timestamp);
            testCase.verifyTrue(ischar(result.timestamp));
        end

    end

    % =========================================================================
    % 残差・統計量
    % =========================================================================
    methods (Test)

        function testResiduals_obsMinusFit(testCase)
            % residuals = intensities_obs - intensities_fit であること
            y      = testCase.makeT2CPMG();
            result = nmr.relax.fitRelaxation(testCase.T2_CPMG_delays, y, 'T2_CPMG');
            f      = result.fits(1);
            expected = f.intensities_obs - f.intensities_fit;
            testCase.verifyEqual(f.residuals, expected, 'AbsTol', 1e-10);
        end

        function testIntensitiesObs_matchesInput(testCase)
            % intensities_obs が入力データと一致すること
            y      = testCase.makeT2CPMG();
            result = nmr.relax.fitRelaxation(testCase.T2_CPMG_delays, y, 'T2_CPMG');
            testCase.verifyEqual(result.fits(1).intensities_obs, y(:)', 'AbsTol', 1e-12);
        end

        function testT_ci_size(testCase)
            % T_ci が 1×2 であること
            y      = testCase.makeT1IR();
            result = nmr.relax.fitRelaxation(testCase.T1_IR_delays, y, 'T1_IR');
            testCase.verifySize(result.fits(1).T_ci,   [1, 2]);
            testCase.verifySize(result.fits(1).M0_ci,  [1, 2]);
            testCase.verifySize(result.fits(1).c_ci,   [1, 2]);
        end

        function testT_ci_lowerLessThanUpper(testCase)
            % CI の下限 < 上限 であること
            y      = testCase.makeT1IR();
            result = nmr.relax.fitRelaxation(testCase.T1_IR_delays, y, 'T1_IR');
            ci = result.fits(1).T_ci;
            testCase.verifyLessThan(ci(1), ci(2));
        end

    end

    % =========================================================================
    % 入力形式の柔軟性
    % =========================================================================
    methods (Test)

        function testDelays_columnVector(testCase)
            % 列ベクトルの delays が正常に処理されること
            y      = testCase.makeT2CPMG();
            result = nmr.relax.fitRelaxation(testCase.T2_CPMG_delays(:), y, 'T2_CPMG');
            testCase.verifyEqual(result.fits(1).T_value, testCase.T2_CPMG_T2_true, 'RelTol', 0.01);
        end

        function testDelays_rowVector(testCase)
            % 行ベクトルの delays も受け付けること (内部で列変換)
            y      = testCase.makeT2CPMG();
            result = nmr.relax.fitRelaxation(testCase.T2_CPMG_delays(:)', y, 'T2_CPMG');
            testCase.verifyEqual(result.fits(1).T_value, testCase.T2_CPMG_T2_true, 'RelTol', 0.01);
        end

        function testIntensities_1xN_rowVector(testCase)
            % intensities が 1×N 行ベクトルでも動作すること
            y      = testCase.makeT2CPMG();
            result = nmr.relax.fitRelaxation(testCase.T2_CPMG_delays, y(:)', 'T2_CPMG');
            testCase.verifyEqual(result.nRegions, 1);
            testCase.verifyEqual(result.fits(1).T_value, testCase.T2_CPMG_T2_true, 'RelTol', 0.01);
        end

        function testIntensities_autoTranspose(testCase)
            % N×M 行列 (転置形式) が自動で M×N に補正されること
            delays = testCase.T2_CPMG_delays;
            y1 = 200 * exp(-delays/0.3);
            y2 = 150 * exp(-delays/0.6);
            ints_NxM = [y1, y2];        % N×2 (自動変換を期待)
            result = nmr.relax.fitRelaxation(delays, ints_NxM, 'T2_CPMG');
            testCase.verifyEqual(result.nRegions, 2);
        end

    end

    % =========================================================================
    % エラーハンドリング
    % =========================================================================
    methods (Test)

        function testError_sizeMismatch(testCase)
            % delays と intensities の次元が完全不一致の場合エラーが出ること
            delays = [1;2;3];
            ints   = [1, 2, 3, 4; 5, 6, 7, 8];   % 2×4: N も nRegions も delays と不一致
            testCase.verifyError( ...
                @() nmr.relax.fitRelaxation(delays, ints, 'T2_CPMG'), ...
                'nmr:relax:fitRelaxation:sizeMismatch');
        end

        function testError_unknownExperiment(testCase)
            % 不正な experiment 文字列でエラーが出ること
            y = testCase.makeT2CPMG();
            testCase.verifyError( ...
                @() nmr.relax.fitRelaxation(testCase.T2_CPMG_delays, y, 'T3_XXX'), ...
                'nmr:relax:fitRelaxation:unknownExperiment');
        end

    end

    % =========================================================================
    % オプション動作
    % =========================================================================
    methods (Test)

        function testOption_Robust_Bisquare(testCase)
            % Robust='Bisquare' オプションが受け付けられ、収束すること
            y      = testCase.makeT2CPMG();
            result = nmr.relax.fitRelaxation(testCase.T2_CPMG_delays, y, 'T2_CPMG', ...
                'Robust', 'Bisquare');
            testCase.verifyTrue(result.fits(1).converged);
            testCase.verifyEqual(result.fitOptions.Robust, 'Bisquare');
        end

        function testOption_MaxIter_stored(testCase)
            % 指定した MaxIter が fitOptions に保存されること
            y      = testCase.makeT1SR();
            result = nmr.relax.fitRelaxation(testCase.T1_SR_delays, y, 'T1_SR', ...
                'MaxIter', 500);
            testCase.verifyEqual(result.fitOptions.MaxIter, 500);
        end

        function testOption_TolFun_stored(testCase)
            y      = testCase.makeT1SR();
            result = nmr.relax.fitRelaxation(testCase.T1_SR_delays, y, 'T1_SR', ...
                'TolFun', 1e-7);
            testCase.verifyEqual(result.fitOptions.TolFun, 1e-7);
        end

    end

    % =========================================================================
    % nmr.relax.plotRelaxation
    % =========================================================================
    methods (Test)

        function testPlotRelaxation_returnsFigure(testCase)
            % plotRelaxation は figure handle を返すこと
            y      = testCase.makeT1IR();
            result = nmr.relax.fitRelaxation(testCase.T1_IR_delays, y, 'T1_IR');
            fig    = nmr.relax.plotRelaxation(result, 'Visible', 'off');
            testCase.verifyClass(fig, 'matlab.ui.Figure');
            close(fig);
        end

        function testPlotRelaxation_T2CPMG_noError(testCase)
            % T2_CPMG でもエラーなく動作すること
            y      = testCase.makeT2CPMG();
            result = nmr.relax.fitRelaxation(testCase.T2_CPMG_delays, y, 'T2_CPMG');
            fig    = nmr.relax.plotRelaxation(result, 'Visible', 'off');
            testCase.verifyClass(fig, 'matlab.ui.Figure');
            close(fig);
        end

        function testPlotRelaxation_visibleOff(testCase)
            % Visible='off' 指定時に figure が非表示であること
            y      = testCase.makeT1IR();
            result = nmr.relax.fitRelaxation(testCase.T1_IR_delays, y, 'T1_IR');
            fig    = nmr.relax.plotRelaxation(result, 'Visible', 'off');
            testCase.verifyEqual(lower(char(fig.Visible)), 'off');
            close(fig);
        end

        function testPlotRelaxation_parentOption_reusesFigure(testCase)
            % Parent 指定時に既存 figure を再利用すること
            y      = testCase.makeT1IR();
            result = nmr.relax.fitRelaxation(testCase.T1_IR_delays, y, 'T1_IR');
            fig0   = figure('Visible', 'off');
            ax0    = axes(fig0);
            fig    = nmr.relax.plotRelaxation(result, 'Parent', ax0);
            testCase.verifyEqual(fig, fig0, 'Parent オプション時は既存 figure を再利用すること');
            close(fig0);
        end

        function testPlotRelaxation_invalidRegionIdx_throwsError(testCase)
            % RegionIdx が nRegions を超えた場合はエラーを投げること
            y      = testCase.makeT1IR();
            result = nmr.relax.fitRelaxation(testCase.T1_IR_delays, y, 'T1_IR');
            testCase.verifyError( ...
                @() nmr.relax.plotRelaxation(result, 'RegionIdx', 99, 'Visible', 'off'), ...
                'nmr:relax:plotRelaxation:invalidRegionIdx');
        end

    end

end
