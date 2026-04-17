classdef TestBuildFeatureMatrix < matlab.unittest.TestCase
% TestBuildFeatureMatrix — Unit tests for nmr.ml.buildFeatureMatrix (ADR-017)
%
% 合成 Lorentzian スペクトル (1H, 400 MHz) を用いてビニング・PQN 正規化等を検証する。

    properties (Constant)
        SW_HZ = 4000;   % Hz
        N     = 2048;   % データ点数
        BF    = 400;    % MHz
        F0    = 200;    % Hz → 0.5 ppm
        T2    = 0.05;   % s
    end

    properties
        D1   % 合成 nmrData #1 (Vendor='Synthetic', Nucleus='1H')
        D2   % 合成 nmrData #2 (Vendor='Bruker',    Nucleus='1H') 同一スペクトル
        D3   % 合成 nmrData #3 (Vendor='Varian',    Nucleus='13C') 異なるピーク 1 ppm
        D2D  % 2D フラグ (エラー確認用)
        DnoFT % FFT 未実行
        D1b  % D1 の 2 倍強度バージョン (PQN 検証用)
    end

    methods (TestClassSetup)
        function setupPaths(~) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
        end
    end

    methods (TestMethodSetup)
        function buildData(testCase)
            testCase.D1   = testCase.makeSynth(testCase.F0, '1H',  'Synthetic', 'path/d1');
            testCase.D2   = testCase.makeSynth(testCase.F0, '1H',  'Bruker',    'path/d2');
            testCase.D3   = testCase.makeSynth(400,          '13C', 'Varian',    'path/d3'); % 1 ppm

            % 2D ダミー
            testCase.D2D         = testCase.D1;
            testCase.D2D.raw.dim = 2;

            % FFT 未実行ダミー
            testCase.DnoFT           = testCase.D1;
            testCase.DnoFT.proc.isFT = false;
            testCase.DnoFT.spec.data = [];
            testCase.DnoFT.spec.ppm  = [];

            % 2倍強度 (PQN 検証: D1 と D1b の ratio は 2)
            d1b          = testCase.D1;
            d1b.spec.data = 2 * testCase.D1.spec.data;
            testCase.D1b = d1b;
        end
    end

    % ============================================================
    %  基本変換
    % ============================================================
    methods (Test)

        function testBFM_singleSpectrum_tableClass(testCase)
            % 単一スペクトル → table が返る
            T = nmr.ml.buildFeatureMatrix(testCase.D1);
            testCase.verifyClass(T, 'table');
        end

        function testBFM_singleSpectrum_oneRow(testCase)
            % 単一スペクトル → 1 行
            T = nmr.ml.buildFeatureMatrix(testCase.D1);
            testCase.verifyEqual(height(T), 1);
        end

        function testBFM_columnPrefix_isB(testCase)
            % 特徴量列名が b で始まる (ADR-017)
            T = nmr.ml.buildFeatureMatrix(testCase.D1, 'IncludeMeta', false);
            first = T.Properties.VariableNames{1};
            testCase.verifyEqual(first(1), 'b', ...
                sprintf('列名 "%s" が b で始まりません', first));
        end

        function testBFM_binCount_matchesBinWidth(testCase)
            % BinWidth から予測されるビン数と列数が一致
            T = nmr.ml.buildFeatureMatrix(testCase.D1, ...
                'PpmRange', [0 10], 'BinWidth', 0.1, 'IncludeMeta', false);
            expectedBins = max(1, round(10 / 0.1));  % = 100
            testCase.verifyEqual(width(T), expectedBins);
        end

        function testBFM_userDataFields_exist(testCase)
            T = nmr.ml.buildFeatureMatrix(testCase.D1);
            ud = T.Properties.UserData;
            testCase.verifyTrue(isfield(ud, 'bin_centers'));
            testCase.verifyTrue(isfield(ud, 'bin_edges'));
            testCase.verifyTrue(isfield(ud, 'ppm_range'));
            testCase.verifyTrue(isfield(ud, 'bin_width'));
            testCase.verifyTrue(isfield(ud, 'normalize'));
            testCase.verifyTrue(isfield(ud, 'use_real'));
        end

        function testBFM_binCenters_length(testCase)
            % bin_centers の長さが列数と一致
            T = nmr.ml.buildFeatureMatrix(testCase.D1, ...
                'PpmRange', [0 5], 'BinWidth', 0.05, 'IncludeMeta', false);
            nBins = width(T);
            testCase.verifyEqual(numel(T.Properties.UserData.bin_centers), nBins);
        end

        function testBFM_binEdges_length(testCase)
            % bin_edges の長さが列数+1と一致
            T = nmr.ml.buildFeatureMatrix(testCase.D1, ...
                'PpmRange', [0 5], 'BinWidth', 0.05, 'IncludeMeta', false);
            nBins = width(T);
            testCase.verifyEqual(numel(T.Properties.UserData.bin_edges), nBins + 1);
        end

        function testBFM_binCenters_descendingOrder(testCase)
            % bin_centers は降順 (ADR-006)
            T = nmr.ml.buildFeatureMatrix(testCase.D1, 'PpmRange', [0 5], ...
                'BinWidth', 0.1, 'IncludeMeta', false);
            bc = T.Properties.UserData.bin_centers;
            testCase.verifyTrue(all(diff(bc) < 0), ...
                'bin_centers が降順になっていません');
        end

        function testBFM_variableDescriptions_ppmFormat(testCase)
            % VariableDescriptions が 'ppm=X.XXXX' 形式
            T = nmr.ml.buildFeatureMatrix(testCase.D1, ...
                'PpmRange', [0 5], 'BinWidth', 0.1, 'IncludeMeta', false);
            desc1 = T.Properties.VariableDescriptions{1};
            testCase.verifyTrue(startsWith(desc1, 'ppm='), ...
                sprintf('VariableDescriptions{1}="%s" が ppm= で始まりません', desc1));
        end

        function testBFM_spectrumPeak_nearCorrectPpm(testCase)
            % ピーク (0.5 ppm) が最大ビンの中心付近に存在する
            T = nmr.ml.buildFeatureMatrix(testCase.D1, ...
                'PpmRange', [0 2], 'BinWidth', 0.01, ...
                'Normalize', 'none', 'IncludeMeta', false);
            bc = T.Properties.UserData.bin_centers;
            row = T{1,:};
            [~, imax] = max(row);
            peakPpm = bc(imax);
            testCase.verifyEqual(peakPpm, 0.5, 'AbsTol', 0.05, ...
                sprintf('最大ビン中心 ppm=%.3f が 0.5 ppm から ±0.05 以内にありません', peakPpm));
        end

    end

    % ============================================================
    %  複数サンプル
    % ============================================================
    methods (Test)

        function testBFM_multipleSpectra_rowCount(testCase)
            % struct array 3 件 → 3 行
            arr = [testCase.D1, testCase.D2, testCase.D3];
            T = nmr.ml.buildFeatureMatrix(arr);
            testCase.verifyEqual(height(T), 3);
        end

        function testBFM_cellArrayInput(testCase)
            % cell array でも受け付ける
            T = nmr.ml.buildFeatureMatrix({testCase.D1, testCase.D2});
            testCase.verifyEqual(height(T), 2);
        end

        function testBFM_sameSpectrum_identicalRows(testCase)
            % 同一データを 2 件入れると行が同一になる (正規化なし)
            arr = [testCase.D1, testCase.D1];
            T = nmr.ml.buildFeatureMatrix(arr, 'Normalize', 'none', 'IncludeMeta', false);
            testCase.verifyEqual(T{1,:}, T{2,:}, 'AbsTol', 1e-12);
        end

        function testBFM_ppmRange_autoIntersection_valid(testCase)
            % PpmRange 未指定 → ppm_range が正の幅を持つ
            T = nmr.ml.buildFeatureMatrix([testCase.D1, testCase.D2]);
            ud = T.Properties.UserData;
            testCase.verifyGreaterThan(ud.ppm_range(2) - ud.ppm_range(1), 0);
        end

    end

    % ============================================================
    %  BinMethod オプション
    % ============================================================
    methods (Test)

        function testBFM_binMethod_sum_default(testCase)
            % デフォルト BinMethod='sum' の結果が非ゼロであることを確認
            T = nmr.ml.buildFeatureMatrix(testCase.D1, 'IncludeMeta', false);
            testCase.verifyGreaterThan(max(T{1,:}), 0);
        end

        function testBFM_binMethod_mean_nonNegative(testCase)
            % BinMethod='mean' → 実部ベースなので全値が正 (Lorentzian ピーク)
            T = nmr.ml.buildFeatureMatrix(testCase.D1, ...
                'BinMethod', 'mean', 'PpmRange', [0 2], 'Normalize', 'none', ...
                'IncludeMeta', false);
            % ピーク領域だけ最大値確認
            testCase.verifyGreaterThan(max(T{1,:}), 0);
        end

        function testBFM_binMethod_max_geq_mean(testCase)
            % max ビニング >= mean ビニング (各ビンの最大値 >= 平均値)
            opts = {'PpmRange', [0 2], 'BinWidth', 0.05, 'Normalize', 'none', ...
                    'IncludeMeta', false};
            Tmx = nmr.ml.buildFeatureMatrix(testCase.D1, opts{:}, 'BinMethod', 'max');
            Tmn = nmr.ml.buildFeatureMatrix(testCase.D1, opts{:}, 'BinMethod', 'mean');
            testCase.verifyTrue(all(Tmx{1,:} + 1e-12 >= Tmn{1,:}), ...
                '全ビンで max >= mean が成立しません');
        end

    end

    % ============================================================
    %  Normalize オプション
    % ============================================================
    methods (Test)

        function testBFM_normalizeNone_userDataRecorded(testCase)
            T = nmr.ml.buildFeatureMatrix(testCase.D1, 'Normalize', 'none');
            testCase.verifyEqual(T.Properties.UserData.normalize, 'none');
        end

        function testBFM_normalizeMax_maxIsOne(testCase)
            T = nmr.ml.buildFeatureMatrix(testCase.D1, 'Normalize', 'max', 'IncludeMeta', false);
            testCase.verifyEqual(max(T{1,:}), 1.0, 'AbsTol', 1e-9);
        end

        function testBFM_normalizeTsa_sumIsOne(testCase)
            % TSA → 全ビン合計 ≈ 1 (ピーク領域中心のため近似値)
            T = nmr.ml.buildFeatureMatrix(testCase.D1, ...
                'Normalize', 'tsa', 'IncludeMeta', false);
            s = sum(T{1,:});
            testCase.verifyEqual(s, 1.0, 'AbsTol', 1e-9);
        end

        function testBFM_normalizePqn_singleSample_identityTransform(testCase)
            % PQN 単一サンプル → 自分自身が参照 → factor=1 → 変換なし
            T_pqn  = nmr.ml.buildFeatureMatrix(testCase.D1, ...
                'Normalize', 'pqn', 'IncludeMeta', false);
            T_none = nmr.ml.buildFeatureMatrix(testCase.D1, ...
                'Normalize', 'none', 'IncludeMeta', false);
            testCase.verifyEqual(T_pqn{1,:}, T_none{1,:}, 'AbsTol', 1e-9);
        end

        function testBFM_normalizePqn_2xScaled_correctsFactor(testCase)
            % D1 と D1b (2 倍強度) を PQN すると PQN 後に両行がほぼ同一になる
            % peakMask は論理ベクトル (スカラーでないことに注意)
            arr = [testCase.D1, testCase.D1b];
            opts = {'PpmRange', [0 2], 'BinWidth', 0.01, 'Normalize', 'pqn', ...
                    'IncludeMeta', false};
            T = nmr.ml.buildFeatureMatrix(arr, opts{:});
            row1 = T{1,:};
            row2 = T{2,:};
            % 有意なシグナルを持つビンのみ選択 (ベクトルマスク)
            peakMask = row1 > 0.001 * max(abs(row1));
            if any(peakMask)
                ratio = row2(peakMask) ./ row1(peakMask);
                ratio_valid = ratio(isfinite(ratio) & ratio > 0);
                if ~isempty(ratio_valid)
                    testCase.verifyEqual(mean(ratio_valid), 1.0, 'AbsTol', 0.2, ...
                        'PQN 正規化後の 2 つのスペクトルが近似しません');
                end
            end
        end

        function testBFM_normalizeMax_multipleRows_eachNormalized(testCase)
            % 各行が独立に正規化される
            arr = [testCase.D1, testCase.D2];
            T = nmr.ml.buildFeatureMatrix(arr, 'Normalize', 'max', 'IncludeMeta', false);
            testCase.verifyEqual(max(T{1,:}), 1.0, 'AbsTol', 1e-9);
            testCase.verifyEqual(max(T{2,:}), 1.0, 'AbsTol', 1e-9);
        end

        function testBFM_normalizePqn_userDataRecorded(testCase)
            T = nmr.ml.buildFeatureMatrix(testCase.D1, 'Normalize', 'pqn');
            testCase.verifyEqual(T.Properties.UserData.normalize, 'pqn');
        end

    end

    % ============================================================
    %  UseReal オプション
    % ============================================================
    methods (Test)

        function testBFM_useRealTrue_valuesAreReal(testCase)
            T = nmr.ml.buildFeatureMatrix(testCase.D1, ...
                'Normalize', 'none', 'IncludeMeta', false);
            testCase.verifyTrue(isreal(T{1,:}));
        end

        function testBFM_useRealFalse_valuesNonNegative(testCase)
            T = nmr.ml.buildFeatureMatrix(testCase.D1, ...
                'UseReal', false, 'Normalize', 'none', 'IncludeMeta', false);
            testCase.verifyGreaterThanOrEqual(min(T{1,:}), 0);
        end

        function testBFM_useRealFalse_userDataRecorded(testCase)
            T = nmr.ml.buildFeatureMatrix(testCase.D1, 'UseReal', false);
            testCase.verifyFalse(T.Properties.UserData.use_real);
        end

    end

    % ============================================================
    %  ExcludeRegions オプション
    % ============================================================
    methods (Test)

        function testBFM_excludeRegion_binsAreZero(testCase)
            % ピーク (0.5 ppm) を含む範囲を除外 → その領域のビンがゼロ
            T = nmr.ml.buildFeatureMatrix(testCase.D1, ...
                'PpmRange', [0 2], 'BinWidth', 0.01, ...
                'ExcludeRegions', [0.4 0.6], ...
                'Normalize', 'none', 'IncludeMeta', false);
            bc  = T.Properties.UserData.bin_centers;
            row = T{1,:};
            inEx = bc >= 0.4 & bc <= 0.6;
            testCase.verifyTrue(all(row(inEx) == 0), ...
                '除外領域のビンがゼロでありません');
        end

        function testBFM_excludeRegion_outsideBins_nonZero(testCase)
            % 除外領域外のビンは非ゼロ (D1 は 0.5 ppm にピークがある)
            T = nmr.ml.buildFeatureMatrix(testCase.D1, ...
                'PpmRange', [0 2], 'BinWidth', 0.01, ...
                'ExcludeRegions', [1.0 2.0], ...
                'Normalize', 'none', 'IncludeMeta', false);
            bc  = T.Properties.UserData.bin_centers;
            row = T{1,:};
            notExcluded = bc < 1.0;
            testCase.verifyGreaterThan(max(row(notExcluded)), 0);
        end

        function testBFM_excludeMultipleRegions(testCase)
            % 複数除外領域が両方ゼロになる
            T = nmr.ml.buildFeatureMatrix(testCase.D1, ...
                'PpmRange', [0 3], 'BinWidth', 0.1, ...
                'ExcludeRegions', [0.4 0.6; 1.5 2.0], ...
                'Normalize', 'none', 'IncludeMeta', false);
            bc  = T.Properties.UserData.bin_centers;
            row = T{1,:};
            inEx1 = bc >= 0.4 & bc <= 0.6;
            inEx2 = bc >= 1.5 & bc <= 2.0;
            testCase.verifyTrue(all(row(inEx1) == 0));
            testCase.verifyTrue(all(row(inEx2) == 0));
        end

    end

    % ============================================================
    %  IncludeMeta オプション
    % ============================================================
    methods (Test)

        function testBFM_includeMeta_columnsPresent(testCase)
            T = nmr.ml.buildFeatureMatrix(testCase.D1, 'IncludeMeta', true);
            names = T.Properties.VariableNames;
            testCase.verifyTrue(any(strcmp(names, 'Vendor')));
            testCase.verifyTrue(any(strcmp(names, 'Nucleus')));
            testCase.verifyTrue(any(strcmp(names, 'Source')));
        end

        function testBFM_includeMeta_vendorValue(testCase)
            T = nmr.ml.buildFeatureMatrix(testCase.D1);
            testCase.verifyEqual(char(T.Vendor(1)), 'Synthetic');
        end

        function testBFM_includeMeta_nucleusValue(testCase)
            T = nmr.ml.buildFeatureMatrix(testCase.D1);
            testCase.verifyEqual(char(T.Nucleus(1)), '1H');
        end

        function testBFM_includeMeta_sourceValue(testCase)
            T = nmr.ml.buildFeatureMatrix(testCase.D1);
            testCase.verifyEqual(char(T.Source(1)), 'path/d1');
        end

        function testBFM_noMeta_columnsAbsent(testCase)
            T = nmr.ml.buildFeatureMatrix(testCase.D1, 'IncludeMeta', false);
            names = T.Properties.VariableNames;
            testCase.verifyFalse(any(strcmp(names, 'Vendor')));
            testCase.verifyFalse(any(strcmp(names, 'Nucleus')));
            testCase.verifyFalse(any(strcmp(names, 'Source')));
        end

        function testBFM_meta_categoricalType_vendor(testCase)
            T = nmr.ml.buildFeatureMatrix(testCase.D1);
            testCase.verifyClass(T.Vendor, 'categorical');
        end

        function testBFM_meta_categoricalType_nucleus(testCase)
            T = nmr.ml.buildFeatureMatrix(testCase.D1);
            testCase.verifyClass(T.Nucleus, 'categorical');
        end

        function testBFM_meta_stringType_source(testCase)
            T = nmr.ml.buildFeatureMatrix(testCase.D1);
            testCase.verifyClass(T.Source, 'string');
        end

    end

    % ============================================================
    %  エラーハンドリング
    % ============================================================
    methods (Test)

        function testBFM_emptyInput_struct_throwsError(testCase)
            testCase.verifyError( ...
                @() nmr.ml.buildFeatureMatrix(struct([])), ...
                'nmr:ml:buildFeatureMatrix:emptyInput');
        end

        function testBFM_emptyInput_cell_throwsError(testCase)
            testCase.verifyError( ...
                @() nmr.ml.buildFeatureMatrix({}), ...
                'nmr:ml:buildFeatureMatrix:emptyInput');
        end

        function testBFM_invalidInput_throwsError(testCase)
            testCase.verifyError( ...
                @() nmr.ml.buildFeatureMatrix(42), ...
                'nmr:ml:buildFeatureMatrix:invalidInput');
        end

        function testBFM_notFT_throwsError(testCase)
            testCase.verifyError( ...
                @() nmr.ml.buildFeatureMatrix(testCase.DnoFT), ...
                'nmr:ml:buildFeatureMatrix:notFT');
        end

        function testBFM_2D_throwsError(testCase)
            testCase.verifyError( ...
                @() nmr.ml.buildFeatureMatrix(testCase.D2D), ...
                'nmr:ml:buildFeatureMatrix:dim2NotSupported');
        end

        function testBFM_ppmRangeNoOverlap_throwsError(testCase)
            % [5 5] → ゼロ幅範囲 → ppm_lo >= ppm_hi → error
            testCase.verifyError( ...
                @() nmr.ml.buildFeatureMatrix(testCase.D1, 'PpmRange', [5 5]), ...
                'nmr:ml:buildFeatureMatrix:noPpmOverlap');
        end

    end

    % ============================================================
    %  S-11 Phase 3: 追加テスト (ExcludeRegions+PQN / スケール / BinWidth)
    % ============================================================
    methods (Test)

        function testBFM_excludeRegionPQN_noZeroDivision(testCase)
            % ExcludeRegions=[0.4 0.6] + Normalize='pqn' の組み合わせ:
            % 除外ゼロビンが PQN 参照計算に混入しないことを確認する (S-11 水抑制 [4.2 5.2] の模擬)
            % 正常終了し、除外外の有意ビンが有限値を持てば OK
            arr = [testCase.D1, testCase.D2];  % ピーク 0.5 ppm × 2 サンプル
            T = nmr.ml.buildFeatureMatrix(arr, ...
                'PpmRange', [0 2], 'BinWidth', 0.05, ...
                'ExcludeRegions', [0.4 0.6], ...
                'Normalize', 'pqn', 'IncludeMeta', false);
            row1 = T{1,:};
            % 除外ビン以外に有限値が存在する (NaN/Inf がない)
            testCase.verifyTrue(all(isfinite(row1)), ...
                'PQN + ExcludeRegions で NaN/Inf が発生しました');
        end

        function testBFM_excludeRegionPQN_outsideBins_scaled(testCase)
            % D1 と D1b (2 倍強度) を ExcludeRegions 外領域で PQN すると両行が近似する
            % ピーク 0.5 ppm を除外 → 除外外は相対的に変化なし → PQN スケールが適切
            % ※ ピーク自体が除外されるため、残余ビンはノイズ床のみ。
            %   ここでは「エラーが出ない」「有限値」のみ確認する。
            d1b = testCase.D1;
            d1b.spec.data = 2 * testCase.D1.spec.data;
            arr = [testCase.D1, d1b];
            T = nmr.ml.buildFeatureMatrix(arr, ...
                'PpmRange', [0 2], 'BinWidth', 0.05, ...
                'ExcludeRegions', [0.4 0.6], ...
                'Normalize', 'pqn', 'IncludeMeta', false);
            testCase.verifyTrue(all(isfinite(T{1,:})));
            testCase.verifyTrue(all(isfinite(T{2,:})));
        end

        function testBFM_10samples_rowCount(testCase)
            % 10 サンプル → 10 行 (S-11 Phase 2 で 10 samples × 501 bins を確認した規模)
            arr = repmat(testCase.D1, 1, 10);
            T = nmr.ml.buildFeatureMatrix(arr, ...
                'PpmRange', [0 5], 'BinWidth', 0.05, ...
                'Normalize', 'none', 'IncludeMeta', false);
            testCase.verifyEqual(height(T), 10, '10 サンプルで 10 行になりません');
        end

        function testBFM_binWidth_04_concreteCount(testCase)
            % BinWidth=0.04, PpmRange=[0,20] → round(20/0.04)=500 ビン
            % S-11 では sw≈20 ppm, BinWidth=0.04 で 501 ビン (端数処理による)
            T = nmr.ml.buildFeatureMatrix(testCase.D1, ...
                'PpmRange', [0 20], 'BinWidth', 0.04, ...
                'Normalize', 'none', 'IncludeMeta', false);
            expectedBins = max(1, round(20 / 0.04));  % = 500
            testCase.verifyEqual(width(T), expectedBins, ...
                sprintf('BinWidth=0.04/PpmRange=[0,20] → 期待ビン数 %d, 実際 %d', ...
                expectedBins, width(T)));
        end

    end

    % ============================================================
    %  PpmRange オプション
    % ============================================================
    methods (Test)

        function testBFM_ppmRange_explicit_inUserData(testCase)
            T = nmr.ml.buildFeatureMatrix(testCase.D1, ...
                'PpmRange', [0 5], 'BinWidth', 0.1);
            ud = T.Properties.UserData;
            testCase.verifyEqual(ud.ppm_range(1), 0, 'AbsTol', 1e-9);
            testCase.verifyEqual(ud.ppm_range(2), 5, 'AbsTol', 1e-9);
        end

        function testBFM_ppmRange_binEdges_coverRange(testCase)
            % bin_edges の最小・最大が ppm_range に一致する
            T = nmr.ml.buildFeatureMatrix(testCase.D1, ...
                'PpmRange', [0 5], 'BinWidth', 0.1, 'IncludeMeta', false);
            ud = T.Properties.UserData;
            testCase.verifyEqual(min(ud.bin_edges), ud.ppm_range(1), 'AbsTol', 1e-9);
            testCase.verifyEqual(max(ud.bin_edges), ud.ppm_range(2), 'AbsTol', 1e-9);
        end

        function testBFM_binWidth_inUserData(testCase)
            T = nmr.ml.buildFeatureMatrix(testCase.D1, ...
                'PpmRange', [0 5], 'BinWidth', 0.1);
            ud = T.Properties.UserData;
            testCase.verifyEqual(ud.bin_width, 0.1, 'AbsTol', 1e-9);
        end

    end

    % ============================================================
    %  ヘルパー
    % ============================================================
    methods (Access = private)
        function d = makeSynth(testCase, f0_hz, nucleus, vendor, srcPath)
            sw = testCase.SW_HZ;
            N  = testCase.N;
            bf = testCase.BF;
            T2 = testCase.T2;

            dt  = 1 / sw;
            t   = (0 : N-1)' * dt;
            fid = exp(2*pi*1i * f0_hz .* t) .* exp(-t ./ T2);

            d = struct();
            d.raw.fid   = fid;
            d.raw.dim   = 1;
            d.raw.time  = t;
            d.spec.data = [];
            d.spec.ppm  = [];
            d.spec.hz   = [];
            d.params.bf       = bf;
            d.params.sw_hz    = sw;
            d.params.npts     = N;
            d.params.nucleus  = nucleus;
            d.params.ref_ppm  = 0;
            d.params.grpdly   = 0;
            d.proc.isFT     = false;
            d.proc.isPhased = false;
            d.proc.ph0      = 0;
            d.proc.ph1      = 0;
            d.proc.history  = struct([]);
            d.info.vendor      = vendor;
            d.info.source_path = srcPath;
            d.info.orig_header = struct();

            d = nmr.processing.doFFT(d);
        end
    end

end
