classdef TestToTable < matlab.unittest.TestCase
% TestToTable — Unit tests for nmr.ml.toTable (ADR-016)
%
% 合成 Lorentzian スペクトル (1H, 400 MHz) を用いて toTable の各機能を検証する。

    properties (Constant)
        SW_HZ = 4000;     % Hz
        N     = 2048;     % データ点数
        BF    = 400;      % MHz
        F0    = 200;      % Hz (0.5 ppm)
        T2    = 0.05;     % s
    end

    properties
        D1   % 合成 nmrData #1 (Vendor='Synthetic', Nucleus='1H')
        D2   % 合成 nmrData #2 (Vendor='Bruker',    Nucleus='1H')  同一スペクトル
        D3   % 合成 nmrData #3 (Vendor='Varian',    Nucleus='13C') 異なるピーク位置
        D2D  % 2D フラグの nmrData (エラー確認用)
        DnoFT % FFT 未実行の nmrData
    end

    methods (TestClassSetup)
        function setupPaths(~) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
        end
    end

    methods (TestMethodSetup)
        function buildData(testCase)
            testCase.D1   = testCase.makeSynth(testCase.F0, '1H', 'Synthetic', 'path/to/d1');
            testCase.D2   = testCase.makeSynth(testCase.F0, '1H', 'Bruker',    'path/to/d2');
            testCase.D3   = testCase.makeSynth(400,         '13C','Varian',    'path/to/d3');  % 1 ppm

            % 2D フラグだけ立てたダミー
            testCase.D2D         = testCase.D1;
            testCase.D2D.raw.dim = 2;

            % FFT 未実行ダミー
            testCase.DnoFT            = testCase.D1;
            testCase.DnoFT.proc.isFT  = false;
            testCase.DnoFT.spec.data  = [];
            testCase.DnoFT.spec.ppm   = [];
        end
    end

    % ============================================================
    %  基本変換
    % ============================================================
    methods (Test)

        function testToTable_singleSpectrum_returnsTable(testCase)
            % 1 件 → 1 行 table が返る
            T = nmr.ml.toTable(testCase.D1);
            testCase.verifyClass(T, 'table');
            testCase.verifyEqual(height(T), 1);
        end

        function testToTable_featureCount_defaultNPts(testCase)
            % デフォルト NPts=1024 → 1024 特徴量列 (+ メタデータ列)
            T = nmr.ml.toTable(testCase.D1);
            metaCols = 3;  % Vendor, Nucleus, Source
            testCase.verifyEqual(width(T), 1024 + metaCols);
        end

        function testToTable_customNPts(testCase)
            % NPts=256 指定
            T = nmr.ml.toTable(testCase.D1, 'NPts', 256, 'IncludeMeta', false);
            testCase.verifyEqual(width(T), 256);
        end

        function testToTable_columnNameFormat(testCase)
            % 列名が f0001 形式
            T = nmr.ml.toTable(testCase.D1, 'NPts', 10, 'IncludeMeta', false);
            names = T.Properties.VariableNames;
            testCase.verifyEqual(names{1},  'f0001');
            testCase.verifyEqual(names{10}, 'f0010');
        end

        function testToTable_variableDescriptions_containPpm(testCase)
            % VariableDescriptions に 'ppm=' が含まれる
            T = nmr.ml.toTable(testCase.D1, 'NPts', 5, 'IncludeMeta', false);
            descs = T.Properties.VariableDescriptions;
            testCase.verifyEqual(numel(descs), 5);
            for k = 1:5
                testCase.verifyTrue(contains(descs{k}, 'ppm='));
            end
        end

        function testToTable_ppmGrid_descending(testCase)
            % ppm グリッドは降順 (高 ppm → 低 ppm, ADR-006)
            T = nmr.ml.toTable(testCase.D1, 'NPts', 64, 'IncludeMeta', false);
            pg = T.Properties.UserData.ppm_grid;
            testCase.verifyTrue(pg(1) > pg(end), ...
                'ppm グリッドが降順になっていません');
        end

        function testToTable_userDataFields(testCase)
            % UserData に必須フィールドが存在する
            T = nmr.ml.toTable(testCase.D1);
            ud = T.Properties.UserData;
            testCase.verifyTrue(isfield(ud, 'ppm_grid'));
            testCase.verifyTrue(isfield(ud, 'ppm_range'));
            testCase.verifyTrue(isfield(ud, 'normalize'));
            testCase.verifyTrue(isfield(ud, 'use_real'));
        end

        function testToTable_userDataPpmRange_matchesGrid(testCase)
            % UserData.ppm_range と ppm_grid の端点が一致する
            T = nmr.ml.toTable(testCase.D1, 'NPts', 128, 'IncludeMeta', false);
            ud = T.Properties.UserData;
            pg = ud.ppm_grid;
            testCase.verifyEqual(ud.ppm_range(2), pg(1),   'AbsTol', 1e-9);  % ppm_hi
            testCase.verifyEqual(ud.ppm_range(1), pg(end), 'AbsTol', 1e-9);  % ppm_lo
        end

    end

    % ============================================================
    %  複数サンプル
    % ============================================================
    methods (Test)

        function testToTable_multipleSpectra_rowCount(testCase)
            % struct array 3 件 → 3 行
            arr = [testCase.D1, testCase.D2, testCase.D2];
            T = nmr.ml.toTable(arr);
            testCase.verifyEqual(height(T), 3);
        end

        function testToTable_cellArrayInput(testCase)
            % cell array でも受け付ける
            T = nmr.ml.toTable({testCase.D1, testCase.D2});
            testCase.verifyEqual(height(T), 2);
        end

        function testToTable_sameSpectrum_identicalRows(testCase)
            % 同一データを 2 件入れると 2 行が同一になる
            arr = [testCase.D1, testCase.D1];
            T = nmr.ml.toTable(arr, 'IncludeMeta', false);
            testCase.verifyEqual(T{1,:}, T{2,:}, 'AbsTol', 1e-12);
        end

    end

    % ============================================================
    %  ppm 範囲オプション
    % ============================================================
    methods (Test)

        function testToTable_ppmRange_explicit(testCase)
            % 明示的 PpmRange の端点が UserData に記録される
            T = nmr.ml.toTable(testCase.D1, 'PpmRange', [0 5], 'NPts', 64);
            ud = T.Properties.UserData;
            testCase.verifyEqual(ud.ppm_range(1), 0, 'AbsTol', 1e-9);
            testCase.verifyEqual(ud.ppm_range(2), 5, 'AbsTol', 1e-9);
        end

        function testToTable_ppmRange_autoIntersection(testCase)
            % PpmRange 未指定 → 共通範囲 (交差) が自動計算される
            % D1 と D2 は同一 ppm 範囲なので問題なく動作するはず
            T = nmr.ml.toTable([testCase.D1, testCase.D2]);
            ud = T.Properties.UserData;
            % 範囲が合理的 (ゼロ幅でない)
            testCase.verifyGreaterThan(ud.ppm_range(2) - ud.ppm_range(1), 0);
        end

        function testToTable_ppmRange_peakPresent(testCase)
            % PpmRange がピーク (0.5 ppm) を含む → 最大値が正
            T = nmr.ml.toTable(testCase.D1, 'PpmRange', [0 2], 'NPts', 256, 'IncludeMeta', false);
            testCase.verifyGreaterThan(max(T{1,:}), 0);
        end

        function testToTable_ppmRange_excludePeak_nearZero(testCase)
            % PpmRange がピークを外れた領域 → 強度がほぼ 0
            T = nmr.ml.toTable(testCase.D1, 'PpmRange', [3 5], 'NPts', 128, 'IncludeMeta', false);
            maxVal = max(abs(T{1,:}));
            peakVal = max(abs(real(testCase.D1.spec.data)));
            testCase.verifyLessThan(maxVal / peakVal, 0.10, ...
                'ピーク領域外なのに強度が高すぎます');
        end

    end

    % ============================================================
    %  UseReal オプション
    % ============================================================
    methods (Test)

        function testToTable_useRealTrue_valuesAreReal(testCase)
            % UseReal=true (デフォルト) → 全値が実数
            T = nmr.ml.toTable(testCase.D1, 'IncludeMeta', false);
            testCase.verifyTrue(isreal(T{1,:}));
        end

        function testToTable_useRealFalse_valuesNonNegative(testCase)
            % UseReal=false → 絶対値なので全値 ≥ 0
            T = nmr.ml.toTable(testCase.D1, 'UseReal', false, 'IncludeMeta', false);
            testCase.verifyGreaterThanOrEqual(min(T{1,:}), 0);
        end

        function testToTable_useRealFalse_userDataRecorded(testCase)
            T = nmr.ml.toTable(testCase.D1, 'UseReal', false);
            testCase.verifyFalse(T.Properties.UserData.use_real);
        end

    end

    % ============================================================
    %  Normalize オプション
    % ============================================================
    methods (Test)

        function testToTable_normalizeNone_userDataRecorded(testCase)
            T = nmr.ml.toTable(testCase.D1, 'Normalize', 'none');
            testCase.verifyEqual(T.Properties.UserData.normalize, 'none');
        end

        function testToTable_normalizeMax_maxIsOne(testCase)
            % Normalize='max' → max|行| == 1
            T = nmr.ml.toTable(testCase.D1, 'Normalize', 'max', 'IncludeMeta', false);
            testCase.verifyEqual(max(abs(T{1,:})), 1.0, 'AbsTol', 1e-9);
        end

        function testToTable_normalizeArea_positive(testCase)
            % Normalize='area' → 面積正規化後の最大値は 0 以上
            T = nmr.ml.toTable(testCase.D1, 'Normalize', 'area', 'IncludeMeta', false);
            testCase.verifyGreaterThan(max(T{1,:}), 0);
        end

        function testToTable_normalizeMax_multipleRows_eachNormalized(testCase)
            % 複数行それぞれが独立に正規化される
            arr = [testCase.D1, testCase.D2];
            T = nmr.ml.toTable(arr, 'Normalize', 'max', 'IncludeMeta', false);
            testCase.verifyEqual(max(abs(T{1,:})), 1.0, 'AbsTol', 1e-9);
            testCase.verifyEqual(max(abs(T{2,:})), 1.0, 'AbsTol', 1e-9);
        end

    end

    % ============================================================
    %  IncludeMeta オプション
    % ============================================================
    methods (Test)

        function testToTable_includeMeta_columnsPresent(testCase)
            T = nmr.ml.toTable(testCase.D1, 'IncludeMeta', true);
            names = T.Properties.VariableNames;
            testCase.verifyTrue(any(strcmp(names, 'Vendor')));
            testCase.verifyTrue(any(strcmp(names, 'Nucleus')));
            testCase.verifyTrue(any(strcmp(names, 'Source')));
        end

        function testToTable_includeMeta_vendorValue(testCase)
            T = nmr.ml.toTable(testCase.D1);
            testCase.verifyEqual(char(T.Vendor(1)), 'Synthetic');
        end

        function testToTable_includeMeta_nucleusValue(testCase)
            T = nmr.ml.toTable(testCase.D1);
            testCase.verifyEqual(char(T.Nucleus(1)), '1H');
        end

        function testToTable_includeMeta_sourceValue(testCase)
            T = nmr.ml.toTable(testCase.D1);
            testCase.verifyEqual(char(T.Source(1)), 'path/to/d1');
        end

        function testToTable_includeMeta_multipleVendors(testCase)
            % 2つの異なる Vendor が categorical として格納される
            arr = [testCase.D1, testCase.D2];
            T = nmr.ml.toTable(arr);
            testCase.verifyEqual(char(T.Vendor(1)), 'Synthetic');
            testCase.verifyEqual(char(T.Vendor(2)), 'Bruker');
        end

        function testToTable_noMeta_columnsAbsent(testCase)
            T = nmr.ml.toTable(testCase.D1, 'IncludeMeta', false);
            names = T.Properties.VariableNames;
            testCase.verifyFalse(any(strcmp(names, 'Vendor')));
            testCase.verifyFalse(any(strcmp(names, 'Nucleus')));
            testCase.verifyFalse(any(strcmp(names, 'Source')));
        end

        function testToTable_includeMeta_vendorType_categorical(testCase)
            T = nmr.ml.toTable(testCase.D1);
            testCase.verifyClass(T.Vendor, 'categorical');
        end

        function testToTable_includeMeta_sourceType_string(testCase)
            T = nmr.ml.toTable(testCase.D1);
            testCase.verifyClass(T.Source, 'string');
        end

    end

    % ============================================================
    %  エラー処理
    % ============================================================
    methods (Test)

        function testToTable_notFT_throwsError(testCase)
            testCase.verifyError( ...
                @() nmr.ml.toTable(testCase.DnoFT), ...
                'nmr:ml:toTable:notFT');
        end

        function testToTable_2D_throwsError(testCase)
            testCase.verifyError( ...
                @() nmr.ml.toTable(testCase.D2D), ...
                'nmr:ml:toTable:dim2NotSupported');
        end

        function testToTable_emptyArray_throwsError(testCase)
            testCase.verifyError( ...
                @() nmr.ml.toTable(struct([])), ...
                'nmr:ml:toTable:emptyInput');
        end

        function testToTable_invalidNPts_throwsError(testCase)
            testCase.verifyError( ...
                @() nmr.ml.toTable(testCase.D1, 'NPts', 1), ...
                'MATLAB:InputParser:ArgumentFailedValidation');
        end

        function testToTable_invalidNormalize_throwsError(testCase)
            testCase.verifyError( ...
                @() nmr.ml.toTable(testCase.D1, 'Normalize', 'rms'), ...
                'MATLAB:InputParser:ArgumentFailedValidation');
        end

        function testToTable_ppmRangeNoOverlap_throwsError(testCase)
            % PpmRange に同一値 (幅ゼロ) を渡すと invalidPpmRange エラーが出るはず
            % ([5 3] は min/max により ppm_lo=3, ppm_hi=5 として処理され有効範囲になる)
            testCase.verifyError( ...
                @() nmr.ml.toTable(testCase.D1, 'PpmRange', [5 5]), ... % 幅ゼロ → error
                'nmr:ml:toTable:invalidPpmRange');
        end

    end

    % ============================================================
    %  ppm グリッドとの整合性
    % ============================================================
    methods (Test)

        function testToTable_spectrumPeak_nearCorrectPpm(testCase)
            % ピークが 0.5 ppm 付近にある → f0001...fN の中で 0.5 ppm 近傍が最大値
            T = nmr.ml.toTable(testCase.D1, ...
                'PpmRange', [0 2], 'NPts', 256, 'IncludeMeta', false);
            pg      = T.Properties.UserData.ppm_grid;
            row     = T{1,:};
            [~, imax] = max(row);
            peakPpm = pg(imax);
            testCase.verifyEqual(peakPpm, 0.5, 'AbsTol', 0.05, ...
                sprintf('ピーク ppm = %.3f が 0.5 ppm から ±0.05 以内にありません', peakPpm));
        end

        function testToTable_getNPts_fromUserData(testCase)
            % UserData.ppm_grid の length が NPts と一致
            npts = 128;
            T = nmr.ml.toTable(testCase.D1, 'NPts', npts, 'IncludeMeta', false);
            testCase.verifyEqual(numel(T.Properties.UserData.ppm_grid), npts);
        end

    end

    % ============================================================
    %  ヘルパー
    % ============================================================
    methods (Access = private)
        function d = makeSynth(testCase, f0_hz, nucleus, vendor, srcPath)
            % 合成 Lorentzian FID を生成して doFFT まで適用する
            sw  = testCase.SW_HZ;
            N   = testCase.N;
            bf  = testCase.BF;
            T2  = testCase.T2;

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
