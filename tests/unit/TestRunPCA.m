classdef TestRunPCA < matlab.unittest.TestCase
% TestRunPCA — Unit tests for nmr.ml.runPCA (ADR-018)
%
% 合成 Lorentzian スペクトルを用いて PCA の動作を検証する。
% グループ間で異なるピーク位置を持つスペクトル群が PC1 で分離されることを確認する。

    properties (Constant)
        SW_HZ = 4000;   % Hz
        N     = 1024;   % データ点数
        BF    = 400;    % MHz
    end

    properties
        TwoGroup   % 2 グループ (A=0.5ppm × 4, B=4.0ppm × 4) の buildFeatureMatrix table
        SingleSpec % 単一サンプルの table (エラー確認用)
        TwoSpec    % 2 サンプルの table
        PpmRng     % [lo, hi]
    end

    methods (TestClassSetup)
        function setupPaths(~) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
        end
    end

    methods (TestMethodSetup)
        function buildData(testCase)
            % グループ A: ピーク 200 Hz (0.5 ppm)
            dA1 = testCase.makeSynth(200, '1H', 'Synthetic', 'A1');
            dA2 = testCase.makeSynth(200, '1H', 'Synthetic', 'A2');
            dA3 = testCase.makeSynth(200, '1H', 'Synthetic', 'A3');
            dA4 = testCase.makeSynth(200, '1H', 'Synthetic', 'A4');
            % グループ B: ピーク 1600 Hz (4.0 ppm)
            dB1 = testCase.makeSynth(1600, '1H', 'Bruker', 'B1');
            dB2 = testCase.makeSynth(1600, '1H', 'Bruker', 'B2');
            dB3 = testCase.makeSynth(1600, '1H', 'Bruker', 'B3');
            dB4 = testCase.makeSynth(1600, '1H', 'Bruker', 'B4');

            arr = [dA1, dA2, dA3, dA4, dB1, dB2, dB3, dB4];
            testCase.PpmRng = [0, 5];
            testCase.TwoGroup = nmr.ml.buildFeatureMatrix(arr, ...
                'PpmRange', testCase.PpmRng, 'BinWidth', 0.05, ...
                'Normalize', 'none', 'IncludeMeta', false);

            testCase.SingleSpec = nmr.ml.buildFeatureMatrix(dA1, ...
                'PpmRange', testCase.PpmRng, 'BinWidth', 0.05, ...
                'Normalize', 'none', 'IncludeMeta', false);

            testCase.TwoSpec = nmr.ml.buildFeatureMatrix([dA1, dB1], ...
                'PpmRange', testCase.PpmRng, 'BinWidth', 0.05, ...
                'Normalize', 'none', 'IncludeMeta', false);
        end
    end

    % ============================================================
    %  出力構造体の基本検証
    % ============================================================
    methods (Test)

        function testPCA_outputFields_exist(testCase)
            % 必須フィールドが全て存在する (ADR-018)
            result = nmr.ml.runPCA(testCase.TwoGroup);
            testCase.verifyTrue(isfield(result, 'score'));
            testCase.verifyTrue(isfield(result, 'coeff'));
            testCase.verifyTrue(isfield(result, 'latent'));
            testCase.verifyTrue(isfield(result, 'explained'));
            testCase.verifyTrue(isfield(result, 'cum_explained'));
            testCase.verifyTrue(isfield(result, 'mu'));
            testCase.verifyTrue(isfield(result, 'ppm'));
            testCase.verifyTrue(isfield(result, 'nComp'));
            testCase.verifyTrue(isfield(result, 'N'));
            testCase.verifyTrue(isfield(result, 'nFeatures'));
            testCase.verifyTrue(isfield(result, 'scale'));
        end

        function testPCA_N_correct(testCase)
            % .N が入力行数と一致する
            result = nmr.ml.runPCA(testCase.TwoGroup);
            testCase.verifyEqual(result.N, height(testCase.TwoGroup));
        end

        function testPCA_nFeatures_correct(testCase)
            % .nFeatures が特徴量列数と一致する
            result = nmr.ml.runPCA(testCase.TwoGroup);
            varNames = testCase.TwoGroup.Properties.VariableNames;
            nFeat = sum(~cellfun(@isempty, regexp(varNames, '^[bf]\d', 'once')));
            testCase.verifyEqual(result.nFeatures, nFeat);
        end

        function testPCA_concreteValues(testCase)
            % isfield テストに対応する具体値テスト (M5.5 isfield 昇格)
            % TwoGroup: 8 サンプル × 100 bins (PpmRange=[0,5], BinWidth=0.05)
            % nComp = min(N-1, nFeatures) = min(7, 100) = 7
            result = nmr.ml.runPCA(testCase.TwoGroup);
            testCase.verifyEqual(result.N,         8,   'TwoGroup は 8 サンプル');
            testCase.verifyEqual(result.nFeatures, 100, 'round((5-0)/0.05) = 100 bins');
            testCase.verifyEqual(result.nComp,     7,   'min(N-1, nFeat) = min(7,100) = 7');
        end

        function testPCA_latent_sortedDescending(testCase)
            % latent (固有値) は大きい順にソートされている (PCA の基本的性質)
            result = nmr.ml.runPCA(testCase.TwoGroup);
            diffs = diff(result.latent);
            testCase.verifyLessThanOrEqual(max(diffs), 1e-10, ...
                'latent は降順でなければなりません');
        end

        function testPCA_scoreSize(testCase)
            % score は N × nComp 行列
            result = nmr.ml.runPCA(testCase.TwoGroup);
            testCase.verifyEqual(size(result.score, 1), result.N);
            testCase.verifyEqual(size(result.score, 2), result.nComp);
        end

        function testPCA_coeffSize(testCase)
            % coeff は nFeatures × nComp 行列
            result = nmr.ml.runPCA(testCase.TwoGroup);
            testCase.verifyEqual(size(result.coeff, 1), result.nFeatures);
            testCase.verifyEqual(size(result.coeff, 2), result.nComp);
        end

        function testPCA_latentPositive(testCase)
            % latent (固有値) は全て正
            result = nmr.ml.runPCA(testCase.TwoGroup);
            testCase.verifyGreaterThan(min(result.latent), 0);
        end

        function testPCA_explainedSums100(testCase)
            % explained の合計は 100 (%) に近い (Economy モードでは全 PC を含まない場合あり)
            % 少なくとも最初の 2 成分の合計 > 0
            result = nmr.ml.runPCA(testCase.TwoGroup);
            testCase.verifyGreaterThan(sum(result.explained), 0);
            testCase.verifyLessThanOrEqual(sum(result.explained), 100 + 1e-9);
        end

        function testPCA_cumExplained_monotone(testCase)
            % cum_explained は単調増加
            result = nmr.ml.runPCA(testCase.TwoGroup);
            diffs = diff(result.cum_explained);
            testCase.verifyGreaterThanOrEqual(min(diffs), -1e-10);
        end

        function testPCA_ppm_length(testCase)
            % .ppm の長さが nFeatures と一致する
            result = nmr.ml.runPCA(testCase.TwoGroup);
            testCase.verifyEqual(numel(result.ppm), result.nFeatures);
        end

        function testPCA_scale_field(testCase)
            % .scale が入力値を正確に記録する
            result = nmr.ml.runPCA(testCase.TwoGroup, 'Scale', 'auto');
            testCase.verifyEqual(result.scale, 'auto');
        end

    end

    % ============================================================
    %  グループ分離
    % ============================================================
    methods (Test)

        function testPCA_twoGroups_separatePC1(testCase)
            % A グループ (ppm 0.5) と B グループ (ppm 4.0) が PC1 スコアで分離される
            result = nmr.ml.runPCA(testCase.TwoGroup);
            scA = result.score(1:4, 1);
            scB = result.score(5:8, 1);
            % A グループと B グループの平均スコアが異なる方向
            testCase.verifyNotEqual(sign(mean(scA)), sign(mean(scB)), ...
                'PC1 がグループを分離できていません');
        end

        function testPCA_twoGroups_PC1variance_dominant(testCase)
            % 2 グループのデータでは PC1 が 80% 以上の分散を説明する
            result = nmr.ml.runPCA(testCase.TwoGroup);
            testCase.verifyGreaterThan(result.explained(1), 80, ...
                sprintf('PC1 寄与率 %.1f%% が 80%% を超えていません', result.explained(1)));
        end

    end

    % ============================================================
    %  NumComponents オプション
    % ============================================================
    methods (Test)

        function testPCA_numComponents_2(testCase)
            % NumComponents=2 → nComp=2, score が N×2
            result = nmr.ml.runPCA(testCase.TwoGroup, 'NumComponents', 2);
            testCase.verifyEqual(result.nComp, 2);
            testCase.verifyEqual(size(result.score, 2), 2);
        end

        function testPCA_numComponents_clamp_to_max(testCase)
            % NumComponents が N-1 を超えた場合は切り詰められる
            result = nmr.ml.runPCA(testCase.TwoSpec, 'NumComponents', 999);
            testCase.verifyEqual(result.nComp, 1);   % N=2 → max = N-1 = 1
        end

    end

    % ============================================================
    %  Scale オプション
    % ============================================================
    methods (Test)

        function testPCA_scaleAuto_sigmaField(testCase)
            % Scale='auto' → .sigma フィールドが nFeatures 長のベクトル
            result = nmr.ml.runPCA(testCase.TwoGroup, 'Scale', 'auto');
            testCase.verifyEqual(numel(result.sigma), result.nFeatures);
        end

        function testPCA_scaleCenter_sigmaEmpty(testCase)
            % Scale='center' (デフォルト) → .sigma は空
            result = nmr.ml.runPCA(testCase.TwoGroup);
            testCase.verifyEmpty(result.sigma);
        end

        function testPCA_scaleNone_muZero(testCase)
            % Scale='none' → .mu は全ゼロ
            result = nmr.ml.runPCA(testCase.TwoGroup, 'Scale', 'none');
            testCase.verifyEqual(result.mu, zeros(1, result.nFeatures), 'AbsTol', 1e-12);
        end

    end

    % ============================================================
    %  入力検証
    % ============================================================
    methods (Test)

        function testPCA_singleSample_throws(testCase)
            % N=1 → error
            testCase.verifyError(@() nmr.ml.runPCA(testCase.SingleSpec), ...
                'nmr:ml:runPCA:tooFewSamples');
        end

        function testPCA_notTable_throws(testCase)
            % table 以外 → error
            testCase.verifyError(@() nmr.ml.runPCA(rand(5, 10)), ...
                'nmr:ml:runPCA:invalidInput');
        end

        function testPCA_noFeatureCols_throws(testCase)
            % 特徴量列がない table → error
            T = table(rand(5,1), 'VariableNames', {'Other'});
            testCase.verifyError(@() nmr.ml.runPCA(T), ...
                'nmr:ml:runPCA:noFeatureCols');
        end

    end

    % ============================================================
    %  S-11 Phase 3: 追加テスト
    % ============================================================
    methods (Test)

        function testPCA_numComponents_3(testCase)
            % NumComponents=3 → nComp=3, score が N×3 (S-11 Phase 2 で 3 成分使用)
            result = nmr.ml.runPCA(testCase.TwoGroup, 'NumComponents', 3);
            testCase.verifyEqual(result.nComp, 3);
            testCase.verifyEqual(size(result.score, 1), result.N);
            testCase.verifyEqual(size(result.score, 2), 3);
        end

        function testPCA_ppm_matchesBinCenters(testCase)
            % .ppm フィールドが buildFeatureMatrix の bin_centers に一致する (E2E)
            % S-11 では ppmAxis = T.Properties.UserData.bin_centers として使用した
            result = nmr.ml.runPCA(testCase.TwoGroup);
            bc = testCase.TwoGroup.Properties.UserData.bin_centers;
            testCase.verifyEqual(result.ppm, bc, 'AbsTol', 1e-12, ...
                'runPCA.ppm が buildFeatureMatrix.bin_centers と一致しません');
        end

        function testPCA_cumExplained_lastMatchesSum(testCase)
            % cum_explained(end) == sum(explained) (理論値)
            result = nmr.ml.runPCA(testCase.TwoGroup);
            testCase.verifyEqual(result.cum_explained(end), sum(result.explained), ...
                'AbsTol', 1e-9, ...
                'cum_explained の最終値が explained の合計と一致しません');
        end

        function testPCA_10samples_nComp(testCase)
            % 10 サンプル入力: N=10, nComp=min(N-1, nFeatures)=min(9,100)=9
            % S-11 Phase 2 で 10 サンプル × 501 bins で PCA を実行した
            arr10 = [];
            for k = 1:5
                arr10 = [arr10, testCase.makeSynth(200, '1H', 'Synthetic', sprintf('A%d',k))]; %#ok<AGROW>
            end
            for k = 1:5
                arr10 = [arr10, testCase.makeSynth(1600, '1H', 'Bruker', sprintf('B%d',k))]; %#ok<AGROW>
            end
            T10 = nmr.ml.buildFeatureMatrix(arr10, ...
                'PpmRange', testCase.PpmRng, 'BinWidth', 0.05, ...
                'Normalize', 'none', 'IncludeMeta', false);
            result = nmr.ml.runPCA(T10);
            testCase.verifyEqual(result.N, 10, '10 サンプルで N=10 になりません');
            testCase.verifyEqual(result.nComp, 9, ... % min(N-1=9, nFeat=100)=9
                sprintf('nComp が期待値 9 でありません (実際: %d)', result.nComp));
        end

        function testPCA_explainedLengthMatchesNComp(testCase)
            % NumComponents=2 を指定したとき result.explained の長さが nComp=2 に等しい (P4-01 fix)
            result = nmr.ml.runPCA(testCase.TwoGroup, 'NumComponents', 2);
            testCase.verifyEqual(numel(result.explained), result.nComp, ...
                'result.explained の長さが nComp と一致しません');
            testCase.verifyEqual(numel(result.cum_explained), result.nComp, ...
                'result.cum_explained の長さが nComp と一致しません');
        end

    end

    % ============================================================
    %  ヘルパー
    % ============================================================
    methods (Static)

        function d = makeSynth(peakHz, nucleus, vendor, src)
        % 単純な Lorentzian FID を FFT して nmrData 構造体を返す
            N     = TestRunPCA.N;
            sw_hz = TestRunPCA.SW_HZ;
            bf    = TestRunPCA.BF;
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
            d.params.nucleus = nucleus;
            d.params.ref_ppm = 0;
            d.proc.isFT      = true;
            d.proc.isPhased  = false;
            d.info.vendor    = vendor;
            d.info.source_path = src;
        end

    end

end
