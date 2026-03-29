classdef TestRunPLSDA < matlab.unittest.TestCase
% TestRunPLSDA — Unit tests for nmr.ml.runPLSDA (ADR-018)
%
% 合成 Lorentzian スペクトルを用いて PLS-DA の動作を検証する。
% 2 グループ・3 グループ分離, VIP スコア, CV 精度を中心に検証する。

    properties (Constant)
        SW_HZ = 4000;   % Hz
        N     = 1024;   % データ点数
        BF    = 400;    % MHz
    end

    properties
        TwoGroup    % 2 クラス (A × 4, B × 4) の table
        ThreeGroup  % 3 クラス (A × 3, B × 3, C × 3) の table
        LabelsTwo   % 2 クラスラベル (categorical)
        LabelsThree % 3 クラスラベル (categorical)
        PpmRng
    end

    methods (TestClassSetup)
        function setupPaths(~) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
        end
    end

    methods (TestMethodSetup)
        function buildData(testCase)
            testCase.PpmRng = [0, 5];

            % グループ A: ピーク 200 Hz (0.5 ppm)
            dA1 = testCase.makeSynth(200, 'A1');
            dA2 = testCase.makeSynth(200, 'A2');
            dA3 = testCase.makeSynth(200, 'A3');
            dA4 = testCase.makeSynth(200, 'A4');
            % グループ B: ピーク 1600 Hz (4.0 ppm)
            dB1 = testCase.makeSynth(1600, 'B1');
            dB2 = testCase.makeSynth(1600, 'B2');
            dB3 = testCase.makeSynth(1600, 'B3');
            dB4 = testCase.makeSynth(1600, 'B4');

            arr2 = [dA1, dA2, dA3, dA4, dB1, dB2, dB3, dB4];
            testCase.TwoGroup = nmr.ml.buildFeatureMatrix(arr2, ...
                'PpmRange', testCase.PpmRng, 'BinWidth', 0.05, ...
                'Normalize', 'none', 'IncludeMeta', false);
            testCase.LabelsTwo = categorical( ...
                {'A','A','A','A','B','B','B','B'}');

            % グループ C: ピーク 800 Hz (2.0 ppm)
            dC1 = testCase.makeSynth(800, 'C1');
            dC2 = testCase.makeSynth(800, 'C2');
            dC3 = testCase.makeSynth(800, 'C3');

            arr3 = [dA1, dA2, dA3, dB1, dB2, dB3, dC1, dC2, dC3];
            testCase.ThreeGroup = nmr.ml.buildFeatureMatrix(arr3, ...
                'PpmRange', testCase.PpmRng, 'BinWidth', 0.05, ...
                'Normalize', 'none', 'IncludeMeta', false);
            testCase.LabelsThree = categorical( ...
                {'A','A','A','B','B','B','C','C','C'}');
        end
    end

    % ============================================================
    %  出力構造体の基本検証
    % ============================================================
    methods (Test)

        function testPLSDA_outputFields_exist(testCase)
            % 必須フィールドが全て存在する (ADR-018)
            result = nmr.ml.runPLSDA(testCase.TwoGroup, testCase.LabelsTwo);
            testCase.verifyTrue(isfield(result, 'XScores'));
            testCase.verifyTrue(isfield(result, 'XLoadings'));
            testCase.verifyTrue(isfield(result, 'XWeights'));
            testCase.verifyTrue(isfield(result, 'YScores'));
            testCase.verifyTrue(isfield(result, 'YLoadings'));
            testCase.verifyTrue(isfield(result, 'Bpls'));
            testCase.verifyTrue(isfield(result, 'VIP'));
            testCase.verifyTrue(isfield(result, 'explained'));
            testCase.verifyTrue(isfield(result, 'classes'));
            testCase.verifyTrue(isfield(result, 'nComp'));
            testCase.verifyTrue(isfield(result, 'N'));
            testCase.verifyTrue(isfield(result, 'nFeatures'));
            testCase.verifyTrue(isfield(result, 'nClasses'));
            testCase.verifyTrue(isfield(result, 'scale'));
            testCase.verifyTrue(isfield(result, 'mu'));
            testCase.verifyTrue(isfield(result, 'ppm'));
        end

        function testPLSDA_N_correct(testCase)
            % .N が入力行数と一致する
            result = nmr.ml.runPLSDA(testCase.TwoGroup, testCase.LabelsTwo);
            testCase.verifyEqual(result.N, height(testCase.TwoGroup));
        end

        function testPLSDA_nClasses_twoGroup(testCase)
            % 2 クラスデータで .nClasses = 2
            result = nmr.ml.runPLSDA(testCase.TwoGroup, testCase.LabelsTwo);
            testCase.verifyEqual(result.nClasses, 2);
        end

        function testPLSDA_nClasses_threeGroup(testCase)
            % 3 クラスデータで .nClasses = 3
            result = nmr.ml.runPLSDA(testCase.ThreeGroup, testCase.LabelsThree);
            testCase.verifyEqual(result.nClasses, 3);
        end

        function testPLSDA_concreteValues(testCase)
            % isfield テストに対応する具体値テスト (M5.5 isfield 昇格)
            % TwoGroup: 8 サンプル × 100 bins (PpmRange=[0,5], BinWidth=0.05)
            % nComp = min(N-1, nFeat, 10) = min(7, 100, 10) = 7
            result = nmr.ml.runPLSDA(testCase.TwoGroup, testCase.LabelsTwo);
            testCase.verifyEqual(result.N,         8,   'TwoGroup は 8 サンプル');
            testCase.verifyEqual(result.nFeatures, 100, 'round((5-0)/0.05) = 100 bins');
            testCase.verifyEqual(result.nComp,     7,   'min(N-1,nFeat,10)=min(7,100,10)=7');
            testCase.verifyEqual(result.nClasses,  2,   '2 クラスデータ → nClasses=2');
        end

        function testPLSDA_XScores_size(testCase)
            % XScores は N × nComp
            result = nmr.ml.runPLSDA(testCase.TwoGroup, testCase.LabelsTwo);
            testCase.verifyEqual(size(result.XScores, 1), result.N);
            testCase.verifyEqual(size(result.XScores, 2), result.nComp);
        end

        function testPLSDA_XLoadings_size(testCase)
            % XLoadings は nFeat × nComp
            result = nmr.ml.runPLSDA(testCase.TwoGroup, testCase.LabelsTwo);
            testCase.verifyEqual(size(result.XLoadings, 1), result.nFeatures);
            testCase.verifyEqual(size(result.XLoadings, 2), result.nComp);
        end

        function testPLSDA_VIP_size(testCase)
            % VIP は nFeat × 1 の列ベクトル
            result = nmr.ml.runPLSDA(testCase.TwoGroup, testCase.LabelsTwo);
            testCase.verifyEqual(size(result.VIP), [result.nFeatures, 1]);
        end

        function testPLSDA_VIP_nonnegative(testCase)
            % VIP スコアは全て非負 (sqrt の結果)
            result = nmr.ml.runPLSDA(testCase.TwoGroup, testCase.LabelsTwo);
            testCase.verifyGreaterThanOrEqual(min(result.VIP), 0);
        end

        function testPLSDA_explained_fields(testCase)
            % .explained が .X と .Y フィールドを持つ
            result = nmr.ml.runPLSDA(testCase.TwoGroup, testCase.LabelsTwo);
            testCase.verifyTrue(isfield(result.explained, 'X'));
            testCase.verifyTrue(isfield(result.explained, 'Y'));
        end

        function testPLSDA_explained_positive(testCase)
            % .explained.X と .Y は正の値
            result = nmr.ml.runPLSDA(testCase.TwoGroup, testCase.LabelsTwo);
            testCase.verifyGreaterThan(sum(result.explained.X), 0);
            testCase.verifyGreaterThan(sum(result.explained.Y), 0);
        end

        function testPLSDA_classes_categorical(testCase)
            % .classes は categorical
            result = nmr.ml.runPLSDA(testCase.TwoGroup, testCase.LabelsTwo);
            testCase.verifyTrue(iscategorical(result.classes));
        end

        function testPLSDA_classes_sorted(testCase)
            % .classes が A, B の順 (ソート済み)
            result = nmr.ml.runPLSDA(testCase.TwoGroup, testCase.LabelsTwo);
            testCase.verifyEqual(char(result.classes(1)), 'A');
            testCase.verifyEqual(char(result.classes(2)), 'B');
        end

    end

    % ============================================================
    %  VIP で判別変数が検出されることの確認
    % ============================================================
    methods (Test)

        function testPLSDA_VIP_discriminatingBin_highest(testCase)
            % 判別的な ppm 領域 (A ピーク 0.5ppm / B ピーク 4.0ppm) の VIP が
            % 背景領域 (2.0–3.0 ppm) の平均 VIP より大きい
            result = nmr.ml.runPLSDA(testCase.TwoGroup, testCase.LabelsTwo, ...
                'NumComponents', 2);
            ppm = result.ppm;
            % 判別エリア: 0.3–0.7 ppm と 3.8–4.2 ppm
            discMask = (ppm >= 0.3 & ppm <= 0.7) | (ppm >= 3.8 & ppm <= 4.2);
            % 背景エリア: 1.5–3.5 ppm
            bgMask   = ppm >= 1.5 & ppm <= 3.5;
            if sum(discMask) > 0 && sum(bgMask) > 0
                testCase.verifyGreaterThan(mean(result.VIP(discMask)), ...
                    mean(result.VIP(bgMask)), ...
                    'discriminating ppm の平均 VIP が background より大きくありません');
            end
        end

    end

    % ============================================================
    %  ラベル入力形式
    % ============================================================
    methods (Test)

        function testPLSDA_labels_string(testCase)
            % string 配列でも受け付ける
            labStr = string({'A','A','A','A','B','B','B','B'}');
            result = nmr.ml.runPLSDA(testCase.TwoGroup, labStr);
            testCase.verifyEqual(result.nClasses, 2);
        end

        function testPLSDA_labels_cellchar(testCase)
            % cell of char でも受け付ける
            labCell = {'A','A','A','A','B','B','B','B'}';
            result = nmr.ml.runPLSDA(testCase.TwoGroup, labCell);
            testCase.verifyEqual(result.nClasses, 2);
        end

        function testPLSDA_labels_numeric(testCase)
            % numeric label でも受け付ける
            labNum = [1;1;1;1;2;2;2;2];
            result = nmr.ml.runPLSDA(testCase.TwoGroup, labNum);
            testCase.verifyEqual(result.nClasses, 2);
        end

    end

    % ============================================================
    %  NumComponents / Scale オプション
    % ============================================================
    methods (Test)

        function testPLSDA_numComponents_2(testCase)
            % NumComponents=2 → nComp=2
            result = nmr.ml.runPLSDA(testCase.TwoGroup, testCase.LabelsTwo, ...
                'NumComponents', 2);
            testCase.verifyEqual(result.nComp, 2);
        end

        function testPLSDA_scaleAuto_sigmaNotEmpty(testCase)
            % Scale='auto' → .sigma が nFeat 長
            result = nmr.ml.runPLSDA(testCase.TwoGroup, testCase.LabelsTwo, ...
                'Scale', 'auto');
            testCase.verifyEqual(numel(result.sigma), result.nFeatures);
        end

        function testPLSDA_scaleCenter_sigmaEmpty(testCase)
            % Scale='center' (デフォルト) → .sigma は空
            result = nmr.ml.runPLSDA(testCase.TwoGroup, testCase.LabelsTwo);
            testCase.verifyEmpty(result.sigma);
        end

    end

    % ============================================================
    %  cross-validation
    % ============================================================
    methods (Test)

        function testPLSDA_cvFolds_fields_exist(testCase)
            % CVFolds=4 → .cv フィールドが存在する
            result = nmr.ml.runPLSDA(testCase.TwoGroup, testCase.LabelsTwo, ...
                'CVFolds', 4);
            testCase.verifyTrue(isfield(result, 'cv'));
            testCase.verifyTrue(isfield(result.cv, 'confusion'));
            testCase.verifyTrue(isfield(result.cv, 'accuracy'));
            testCase.verifyTrue(isfield(result.cv, 'folds'));
        end

        function testPLSDA_cvFolds_accuracy_range(testCase)
            % CVFolds=4 → accuracy は [0, 1]
            result = nmr.ml.runPLSDA(testCase.TwoGroup, testCase.LabelsTwo, ...
                'CVFolds', 4);
            testCase.verifyGreaterThanOrEqual(result.cv.accuracy, 0);
            testCase.verifyLessThanOrEqual(result.cv.accuracy, 1);
        end

        function testPLSDA_cvFolds_wellSeparated_highAccuracy(testCase)
            % 完全に分離された 2 グループでは CV 精度 >= 0.75 を期待する
            result = nmr.ml.runPLSDA(testCase.TwoGroup, testCase.LabelsTwo, ...
                'CVFolds', 4, 'NumComponents', 2);
            testCase.verifyGreaterThanOrEqual(result.cv.accuracy, 0.75, ...
                sprintf('2 グループ完全分離のはずが CV accuracy=%.2f', result.cv.accuracy));
        end

        function testPLSDA_cvFolds0_no_cv_field(testCase)
            % CVFolds=0 (デフォルト) → .cv フィールドなし
            result = nmr.ml.runPLSDA(testCase.TwoGroup, testCase.LabelsTwo);
            testCase.verifyFalse(isfield(result, 'cv'));
        end

        function testPLSDA_confusion_size(testCase)
            % 混同行列は nClasses × nClasses
            result = nmr.ml.runPLSDA(testCase.TwoGroup, testCase.LabelsTwo, ...
                'CVFolds', 4);
            testCase.verifyEqual(size(result.cv.confusion), [2, 2]);
        end

    end

    % ============================================================
    %  入力検証
    % ============================================================
    methods (Test)

        function testPLSDA_labelMismatch_throws(testCase)
            % ラベル長が N と不一致 → error
            wrongLabels = categorical({'A','B'}');
            testCase.verifyError(@() nmr.ml.runPLSDA(testCase.TwoGroup, wrongLabels), ...
                'nmr:ml:runPLSDA:labelMismatch');
        end

        function testPLSDA_singleClass_throws(testCase)
            % クラスが 1 種のみ → error
            oneClassLab = categorical(repmat({'A'}, 8, 1));
            testCase.verifyError(@() nmr.ml.runPLSDA(testCase.TwoGroup, oneClassLab), ...
                'nmr:ml:runPLSDA:tooFewClasses');
        end

        function testPLSDA_notTable_throws(testCase)
            % table 以外 → error
            testCase.verifyError( ...
                @() nmr.ml.runPLSDA(rand(8,10), testCase.LabelsTwo), ...
                'nmr:ml:runPLSDA:invalidInput');
        end

    end

    % ============================================================
    %  ヘルパー
    % ============================================================
    methods (Static)

        function d = makeSynth(peakHz, src)
        % 単純な Lorentzian FID を FFT して nmrData 構造体を返す
            N     = TestRunPLSDA.N;
            sw_hz = TestRunPLSDA.SW_HZ;
            bf    = TestRunPLSDA.BF;
            t     = (0:N-1)' / sw_hz;
            fid   = exp(1i*2*pi*peakHz*t) .* exp(-t/0.1);

            ppmVec = ((N/2-1:-1:-N/2) * sw_hz / N / bf);

            d.raw.fid        = fid;
            d.raw.dim        = 1;
            d.raw.time       = t;
            d.spec.data      = fftshift(fft(fid));
            d.spec.ppm       = ppmVec;
            d.spec.hz        = ppmVec * bf;
            d.params.bf      = bf;
            d.params.sw_hz   = sw_hz;
            d.params.npts    = N;
            d.params.nucleus = '1H';
            d.params.ref_ppm = 0;
            d.proc.isFT      = true;
            d.proc.isPhased  = false;
            d.info.vendor    = 'Synthetic';
            d.info.source_path = src;
        end

    end

end
