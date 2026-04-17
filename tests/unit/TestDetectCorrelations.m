classdef TestDetectCorrelations < matlab.unittest.TestCase
% TestDetectCorrelations - Unit tests for nmr.processing.detectCorrelations
%
% Covers:
%   - 事前条件エラー (proc.isFT=false, raw.dim=1, spec.ppm_f1 なし)
%   - 合成 2D データでの基本的なクロスピーク検出 (HSQC/COSY 相当)
%   - 出力フィールドが ADR-023 rev.1 必須仕様を満たすこと
%   - MinHeight オプション: 閾値以下のピーク除外
%   - Type オプション: 実験タイプの明示指定
%   - UseAbs オプション: 絶対値モード
%   - resolveTypeTag_ のマッピング (情報フィールド経由)
%   - 空スペクトルでの安全な空配列返却
%   - proc.history への書き込み
%
% Usage:
%   results = runtests('TestDetectCorrelations');

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
        end
    end

    % ================================================================
    %  事前条件エラー
    % ================================================================
    methods (Test)
        function testErrorNotFT(testCase)
            % proc.isFT=false のときエラー
            d = testCase.make2DData();
            d.proc.isFT = false;
            testCase.verifyError( ...
                @() nmr.processing.detectCorrelations(d), ...
                'nmr:processing:detectCorrelations:notFT');
        end

        function testErrorNot2D(testCase)
            % raw.dim=1 のときエラー
            d = testCase.make2DData();
            d.raw.dim = 1;
            testCase.verifyError( ...
                @() nmr.processing.detectCorrelations(d), ...
                'nmr:processing:detectCorrelations:not2D');
        end

        function testErrorMissingPpmF1(testCase)
            % spec.ppm_f1 がないときエラー
            d = testCase.make2DData();
            d.spec = rmfield(d.spec, 'ppm_f1');
            testCase.verifyError( ...
                @() nmr.processing.detectCorrelations(d), ...
                'nmr:processing:detectCorrelations:missingPpmF1');
        end
    end

    % ================================================================
    %  基本動作: クロスピーク検出
    % ================================================================
    methods (Test)
        function testBasicDetection(testCase)
            % 2 点のクロスピークを含む合成スペクトルで基本検出
            d = testCase.make2DData('nPeaks', 2);
            result = nmr.processing.detectCorrelations(d, 'MinHeight', 0.05);
            testCase.verifyGreaterThanOrEqual(numel(result.correlations), 1, ...
                '少なくとも 1 つのクロスピークが検出されること');
        end

        function testOutputRequiredFields(testCase)
            % ADR-023 rev.1 必須フィールドが全て存在すること
            d = testCase.make2DData('nPeaks', 1);
            result = nmr.processing.detectCorrelations(d);
            required = {'ppm_f2', 'ppm_f1', 'intensity', 'type', 'semantic_tag', 'confidence'};
            for k = 1:numel(required)
                testCase.verifyTrue( ...
                    isfield(result.correlations, required{k}), ...
                    sprintf('required field "%s" missing (ADR-023)', required{k}));
            end
        end

        function testPeakIdxNotPresent(testCase)
            % peak_idx_f2 / peak_idx_f1 は任意なので最小出力に含まれない (ADR-023 rev.1)
            d = testCase.make2DData('nPeaks', 1);
            result = nmr.processing.detectCorrelations(d);
            if ~isempty(result.correlations)
                testCase.verifyFalse(isfield(result.correlations(1), 'peak_idx_f2'), ...
                    'peak_idx_f2 は ADR-023 rev.1 では任意フィールド');
                testCase.verifyFalse(isfield(result.correlations(1), 'peak_idx_f1'), ...
                    'peak_idx_f1 は ADR-023 rev.1 では任意フィールド');
            end
        end

        function testPpmF2InRange(testCase)
            % 検出ピークの ppm_f2 は spec.ppm の範囲内
            d = testCase.make2DData('nPeaks', 1);
            result = nmr.processing.detectCorrelations(d);
            if ~isempty(result.correlations)
                ppmRange = [min(d.spec.ppm), max(d.spec.ppm)];
                for k = 1:numel(result.correlations)
                    testCase.verifyGreaterThanOrEqual(result.correlations(k).ppm_f2, ppmRange(1));
                    testCase.verifyLessThanOrEqual(result.correlations(k).ppm_f2, ppmRange(2));
                end
            end
        end

        function testPpmF1InRange(testCase)
            % 検出ピークの ppm_f1 は spec.ppm_f1 の範囲内
            d = testCase.make2DData('nPeaks', 1);
            result = nmr.processing.detectCorrelations(d);
            if ~isempty(result.correlations)
                ppmRange = [min(d.spec.ppm_f1), max(d.spec.ppm_f1)];
                for k = 1:numel(result.correlations)
                    testCase.verifyGreaterThanOrEqual(result.correlations(k).ppm_f1, ppmRange(1));
                    testCase.verifyLessThanOrEqual(result.correlations(k).ppm_f1, ppmRange(2));
                end
            end
        end

        function testIntensityRange(testCase)
            % intensity は 0-1 の範囲 (正規化強度)
            d = testCase.make2DData('nPeaks', 2);
            result = nmr.processing.detectCorrelations(d);
            for k = 1:numel(result.correlations)
                testCase.verifyGreaterThanOrEqual(result.correlations(k).intensity, 0);
                testCase.verifyLessThanOrEqual(result.correlations(k).intensity, 1.0 + 1e-9);
            end
        end

        function testConfidenceRange(testCase)
            % confidence は 0-1 の範囲
            d = testCase.make2DData('nPeaks', 1);
            result = nmr.processing.detectCorrelations(d);
            for k = 1:numel(result.correlations)
                testCase.verifyGreaterThanOrEqual(result.correlations(k).confidence, 0);
                testCase.verifyLessThanOrEqual(result.correlations(k).confidence, 1.0 + 1e-9);
            end
        end

        function testIsStructArray(testCase)
            % correlations は struct array (numel >= 0)
            d = testCase.make2DData('nPeaks', 3);
            result = nmr.processing.detectCorrelations(d);
            testCase.verifyTrue(isstruct(result.correlations), ...
                'correlations は struct であること');
        end
    end

    % ================================================================
    %  MinHeight オプション
    % ================================================================
    methods (Test)
        function testHighMinHeightFiltersSmallPeaks(testCase)
            % MinHeight を上げると小ピーク (0.1) が除外され検出数が厳密に減る
            % peakAmps=[1.0, 0.1]: MinHeight=0.5 → 0.1/1.0=0.1 < 0.5 → 小ピーク除外
            d = testCase.make2DData('nPeaks', 2, 'peakAmps', [1.0, 0.1]);
            low  = nmr.processing.detectCorrelations(d, 'MinHeight', 0.05);
            high = nmr.processing.detectCorrelations(d, 'MinHeight', 0.5);
            testCase.verifyGreaterThan( ...
                numel(low.correlations), numel(high.correlations), ...
                'MinHeight を上げると検出数が厳密に減る');
        end

        function testMinHeightNearOneKeepsOnlyMaxPeak(testCase)
            % MinHeight=0.99 → 0.8 の小ピークは除外。最大ピーク (1.0) のみ残る
            d = testCase.make2DData('nPeaks', 2, 'peakAmps', [1.0, 0.8]);
            result = nmr.processing.detectCorrelations(d, 'MinHeight', 0.99);
            % 1.0 >= 0.99*1.0=0.99:残る, 0.8 < 0.99:除外 → exactly 1 件
            testCase.verifyEqual(numel(result.correlations), 1, ...
                'MinHeight=0.99 では最大ピークのみが残る');
        end
    end

    % ================================================================
    %  Type オプション: 実験タイプ明示指定
    % ================================================================
    methods (Test)
        function testTypeOverrideHSQC(testCase)
            % Type='HSQC' を明示 → type='HSQC', semantic_tag='H-C_1bond'
            d = testCase.make2DData('nPeaks', 1);
            result = nmr.processing.detectCorrelations(d, 'Type', 'HSQC');
            if ~isempty(result.correlations)
                testCase.verifyEqual(result.correlations(1).type, 'HSQC');
                testCase.verifyEqual(result.correlations(1).semantic_tag, 'H-C_1bond');
            end
        end

        function testTypeOverrideCOSY(testCase)
            % Type='COSY' を明示 → type='COSY', semantic_tag='H-H_bond'
            d = testCase.make2DData('nPeaks', 1);
            result = nmr.processing.detectCorrelations(d, 'Type', 'COSY');
            if ~isempty(result.correlations)
                testCase.verifyEqual(result.correlations(1).type, 'COSY');
                testCase.verifyEqual(result.correlations(1).semantic_tag, 'H-H_bond');
            end
        end

        function testTypeOverrideHMBC(testCase)
            % Type='HMBC' → semantic_tag='H-C_longrange'
            d = testCase.make2DData('nPeaks', 1);
            result = nmr.processing.detectCorrelations(d, 'Type', 'HMBC');
            if ~isempty(result.correlations)
                testCase.verifyEqual(result.correlations(1).semantic_tag, 'H-C_longrange');
            end
        end

        function testTypeOverrideNOESY(testCase)
            % Type='NOESY' → semantic_tag='H-H_spatial'
            d = testCase.make2DData('nPeaks', 1);
            result = nmr.processing.detectCorrelations(d, 'Type', 'NOESY');
            if ~isempty(result.correlations)
                testCase.verifyEqual(result.correlations(1).semantic_tag, 'H-H_spatial');
            end
        end

        function testTypeOverride_NHSQC(testCase)
            % S-08 Phase 3: Type='N-HSQC' (1H-15N) を明示 → type='N-HSQC', semantic_tag='H-N_1bond'
            % 1H-13C HSQC ('H-C_1bond') との区別を保証する。
            d = testCase.make2DData('nPeaks', 1);
            result = nmr.processing.detectCorrelations(d, 'Type', 'N-HSQC');
            if ~isempty(result.correlations)
                testCase.verifyEqual(result.correlations(1).type, 'N-HSQC', ...
                    'Type=N-HSQC: type フィールドは N-HSQC');
                testCase.verifyEqual(result.correlations(1).semantic_tag, 'H-N_1bond', ...
                    'Type=N-HSQC: semantic_tag は H-N_1bond');
            end
        end

        function testAutoTypeFromNucleus15N(testCase)
            % S-08 Phase 3: info.experiment が hsqc を含み nucleus_f1='15N' のとき
            % N-HSQC/H-N_1bond に自動精緻化されること。
            % 動機: Bruker 15N-HSQC の PULPROG (e.g. 'hsqcetf3gpsi') は 'hsqc' を含むが
            %       13C-HSQC と区別するには nucleus_f1 情報が必要。
            d = testCase.make2DData('nPeaks', 1);
            d.info.experiment   = 'hsqcetf3gpsi';  % 実データ PULPROG (S-08)
            d.params.nucleus_f1 = '15N';
            result = nmr.processing.detectCorrelations(d);
            testCase.verifyNotEmpty(result.correlations, 'ピーク検出されること');
            testCase.verifyEqual(result.correlations(1).type, 'N-HSQC', ...
                'nucleus_f1=15N + hsqc パルスプログラム → type=N-HSQC');
            testCase.verifyEqual(result.correlations(1).semantic_tag, 'H-N_1bond', ...
                'nucleus_f1=15N + hsqc パルスプログラム → semantic_tag=H-N_1bond');
        end

        function testAutoTypeHSQC_13CNotAffectedByNucleus15N(testCase)
            % nucleus_f1='15N' の精緻化はType=''（自動）かつ experiment に 'hsqc' を含む場合のみ。
            % Type='HSQC' を明示したときは nucleus_f1 に関係なく HSQC のまま。
            d = testCase.make2DData('nPeaks', 1);
            d.info.experiment   = 'hsqcetgpprsisp2';
            d.params.nucleus_f1 = '15N';
            result = nmr.processing.detectCorrelations(d, 'Type', 'HSQC');
            if ~isempty(result.correlations)
                testCase.verifyEqual(result.correlations(1).type, 'HSQC', ...
                    'Type=HSQC 明示時は nucleus_f1 に関係なく HSQC のまま');
                testCase.verifyEqual(result.correlations(1).semantic_tag, 'H-C_1bond');
            end
        end
    end

    % ================================================================
    %  Smoke test: 実データ 1H-15N HSQC (S-08 Phase 3)
    % ================================================================
    methods (Test)
        function smokeTestBruker15NHSQC_NHBackbonePeaks(testCase)
            % S-08 Phase 3: Bruker 1H-15N HSQC の実データでフルパイプラインを実行し、
            % NH backbone クロスピーク (F2: 6–10 ppm, F1: 100–135 ppm) が
            % 1 件以上検出されることと、type='N-HSQC', semantic_tag='H-N_1bond' を検証する。
            % 参照: Phase 2 実行で 9 件の NH backbone ピーク確認 (2026-04-07)。
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            dataPath = fullfile(root, 'data', 'external', 'bmrb_td_bmr50568', ...
                '600CP-uncleaved_Nhsqc', '600CP-uncleaved_Nhsqc');
            if ~isfolder(dataPath)
                testCase.assumeFail('S-08 smoke data not found: bmrb_td_bmr50568 (skip)');
            end
            d = nmr.io.loadBruker(dataPath);
            d = nmr.processing.applyWindow(d, 'em', 'lb', 0.5);
            d = nmr.processing.zeroFill(d, 'factor', 2);
            d = nmr.processing.doFFT2D(d);
            d = nmr.processing.detectCorrelations(d, 'UseAbs', true, 'MinHeight', 0.05);

            % NH backbone 領域 (F2: 6–10 ppm, F1: 100–135 ppm) にクロスピークがあること
            nhPeaks = 0;
            for k = 1:numel(d.correlations)
                f2ok = d.correlations(k).ppm_f2 >= 6 && d.correlations(k).ppm_f2 <= 10;
                f1ok = d.correlations(k).ppm_f1 >= 100 && d.correlations(k).ppm_f1 <= 135;
                if f2ok && f1ok
                    nhPeaks = nhPeaks + 1;
                end
            end
            testCase.verifyGreaterThanOrEqual(nhPeaks, 1, ...
                sprintf('NH backbone domain (F2:6-10, F1:100-135 ppm) に 1 件以上のピーク必要 (Phase 2: 9 件)。検出数=%d', nhPeaks));

            % 自動タイプ判定が N-HSQC になること (nucleus_f1='15N' + PULPROG='hsqcetf3gpsi')
            if ~isempty(d.correlations)
                testCase.verifyEqual(d.correlations(1).type, 'N-HSQC', ...
                    'Bruker 15N-HSQC の自動タイプ判定は N-HSQC');
                testCase.verifyEqual(d.correlations(1).semantic_tag, 'H-N_1bond', ...
                    'Bruker 15N-HSQC の semantic_tag は H-N_1bond');
            end
        end
    end

    % ================================================================
    %  info.experiment による自動タイプ判定
    % ================================================================
    methods (Test)
        function testAutoTypeFromInfoExperimentHsqc(testCase)
            % info.experiment = 'hsqcetgpprsisp2' → HSQC / H-C_1bond
            d = testCase.make2DData('nPeaks', 1);
            d.info.experiment = 'hsqcetgpprsisp2';
            result = nmr.processing.detectCorrelations(d);
            testCase.verifyNotEmpty(result.correlations, 'ピーク検出されること');
            testCase.verifyEqual(result.correlations(1).type, 'HSQC');
            testCase.verifyEqual(result.correlations(1).semantic_tag, 'H-C_1bond');
        end

        function testAutoTypeFromInfoExperimentCosy(testCase)
            % info.experiment = 'cosygpprqf' → COSY / H-H_bond
            d = testCase.make2DData('nPeaks', 1);
            d.info.experiment = 'cosygpprqf';
            result = nmr.processing.detectCorrelations(d);
            testCase.verifyNotEmpty(result.correlations, 'ピーク検出されること');
            testCase.verifyEqual(result.correlations(1).type, 'COSY');
            testCase.verifyEqual(result.correlations(1).semantic_tag, 'H-H_bond');
        end

        function testAutoTypeFromInfoExperimentHmbc(testCase)
            % info.experiment = 'HMBCgppr' → HMBC (case-insensitive)
            d = testCase.make2DData('nPeaks', 1);
            d.info.experiment = 'HMBCgppr';
            result = nmr.processing.detectCorrelations(d);
            testCase.verifyNotEmpty(result.correlations, 'ピーク検出されること');
            testCase.verifyEqual(result.correlations(1).type, 'HMBC');
            testCase.verifyEqual(result.correlations(1).semantic_tag, 'H-C_longrange');
        end

        function testAutoTypeUnknown(testCase)
            % info.experiment が認識不能 → type='unknown', semantic_tag=''
            d = testCase.make2DData('nPeaks', 1);
            d.info.experiment = 'zg';
            result = nmr.processing.detectCorrelations(d);
            testCase.verifyNotEmpty(result.correlations, 'ピーク検出されること');
            testCase.verifyEqual(result.correlations(1).type, 'unknown');
            testCase.verifyEqual(result.correlations(1).semantic_tag, '');
        end

        function testAutoTypeNoExperimentField(testCase)
            % info.experiment フィールドなし → type='unknown'
            d = testCase.make2DData('nPeaks', 1);
            d.info = rmfield(d.info, 'experiment');
            result = nmr.processing.detectCorrelations(d);
            testCase.verifyNotEmpty(result.correlations, 'ピーク検出されること');
            testCase.verifyEqual(result.correlations(1).type, 'unknown');
        end
    end

    % ================================================================
    %  UseAbs オプション
    % ================================================================
    methods (Test)
        function testUseAbsDetectsNegativePeaks(testCase)
            % UseAbs=true → 絶対値化により負ピークが検出される
            % UseAbs=false (real) で負ピークのみ → 正値なし → 0 件
            % UseAbs=true → abs(-1.0)=1.0 > 0 → 1 件
            d = testCase.make2DData('nPeaks', 1, 'peakAmps', -1.0);
            noAbs   = nmr.processing.detectCorrelations(d, 'UseAbs', false, 'MinHeight', 0.05);
            withAbs = nmr.processing.detectCorrelations(d, 'UseAbs', true,  'MinHeight', 0.05);
            testCase.verifyEqual(numel(noAbs.correlations), 0, ...
                'UseAbs=false では負ピークのみのスペクトルで 0 件');
            testCase.verifyGreaterThanOrEqual(numel(withAbs.correlations), 1, ...
                'UseAbs=true では負ピークも検出される');
        end

        function testQFCosyDispersiveUseAbsRequired(testCase)
            % S-07 Phase 3 (S07-01 解決): QF COSY では F1 に位相情報がないため
            % real(spec.data) には dispersive 成分（負値）が含まれる。
            % UseAbs=true, Type='COSY' の組み合わせが QF COSY クロスピーク検出の必須設定。
            %
            % 検証: 負値優位な "QF COSY 相当" スペクトルで
            %   UseAbs=false → 0 件 (負値を正値として扱えないため)
            %   UseAbs=true, Type='COSY' → 1 件以上、type='COSY', semantic_tag='H-H_bond'
            d = testCase.make2DData('nPeaks', 2, 'peakAmps', [-1.0, -0.8]);

            % UseAbs=false では負値ピークは検出されない (QF real 部が負の場合の動作)
            noAbs = nmr.processing.detectCorrelations(d, ...
                'UseAbs', false, 'MinHeight', 0.05, 'Type', 'COSY');
            testCase.verifyEqual(numel(noAbs.correlations), 0, ...
                'QF COSY 分散型: UseAbs=false では負値ピークが 0 件');

            % UseAbs=true では絶対値化により検出される
            withAbs = nmr.processing.detectCorrelations(d, ...
                'UseAbs', true, 'MinHeight', 0.05, 'Type', 'COSY');
            testCase.verifyGreaterThanOrEqual(numel(withAbs.correlations), 1, ...
                'QF COSY 分散型: UseAbs=true で 1 件以上検出される');

            % 検出ピークのタグが COSY 固有であること
            testCase.verifyEqual(withAbs.correlations(1).type, 'COSY', ...
                'QF COSY: type = COSY');
            testCase.verifyEqual(withAbs.correlations(1).semantic_tag, 'H-H_bond', ...
                'QF COSY: semantic_tag = H-H_bond');
        end
    end

    % ================================================================
    %  エッジケース: 空スペクトル
    % ================================================================
    methods (Test)
        function testAllZeroSpectrumReturnsEmpty(testCase)
            % 全ゼロスペクトル → 空 correlations
            % nmr.util.log.warn は MATLAB warning() ではないため verifyWarning 不使用
            d = testCase.make2DData('nPeaks', 0);
            result = nmr.processing.detectCorrelations(d, 'MinHeight', 0.05);
            testCase.verifyEqual(numel(result.correlations), 0, ...
                '全ゼロスペクトルでは correlations が空');
        end

        function testMaxPeakAlwaysSurvivesMinHeight(testCase)
            % MinHeight は maxVal の比率閾値なので、最大ピーク自身は常に 1 件残る
            % (maxVal/maxVal = 1.0 >= MinHeight < 1)
            d = testCase.make2DData('nPeaks', 1, 'peakAmps', 0.5);
            result = nmr.processing.detectCorrelations(d, 'MinHeight', 0.99);
            testCase.verifyEqual(numel(result.correlations), 1, ...
                '単ピークは MinHeight がいくら高くても最大値として必ず残る');
        end
    end

    % ================================================================
    %  proc.history への書き込み
    % ================================================================
    methods (Test)
        function testHistoryAppended(testCase)
            % detectCorrelations 実行後に proc.history にエントリが追加される
            d = testCase.make2DData('nPeaks', 1);
            result = nmr.processing.detectCorrelations(d);
            testCase.verifyTrue(isfield(result.proc, 'history'), 'proc.history が存在');
            ops = {result.proc.history.operation};
            testCase.verifyTrue(any(strcmp(ops, 'detectCorrelations')), ...
                '"detectCorrelations" エントリが history にある');
        end

        function testHistoryParamsHasNPeaks(testCase)
            % history.params.nPeaks が設定される
            d = testCase.make2DData('nPeaks', 2);
            result = nmr.processing.detectCorrelations(d);
            ops = {result.proc.history.operation};
            idx = find(strcmp(ops, 'detectCorrelations'), 1, 'last');
            testCase.verifyTrue(isfield(result.proc.history(idx).params, 'nPeaks'), ...
                'history.params.nPeaks が存在');
        end

        function testHistoryPreservesExistingEntries(testCase)
            % 既存の history エントリが失われない
            d = testCase.make2DData('nPeaks', 1);
            d.proc.history(1).operation = 'doFFT';
            d.proc.history(1).params    = struct();
            d.proc.history(1).timestamp = '';
            result = nmr.processing.detectCorrelations(d);
            ops = {result.proc.history.operation};
            testCase.verifyTrue(any(strcmp(ops, 'doFFT')), '既存 history が保持される');
            testCase.verifyTrue(any(strcmp(ops, 'detectCorrelations')), ...
                '新エントリも追加される');
        end
    end

    % ================================================================
    %  HalfWin オプション
    % ================================================================
    methods (Test)
        function testLargeHalfWinReducesPeakCount(testCase)
            % HalfWin を大きくすると近接ピークが抑制されて検出数が減るか同数
            d = testCase.make2DData('nPeaks', 4);
            small = nmr.processing.detectCorrelations(d, 'HalfWin', 1);
            large = nmr.processing.detectCorrelations(d, 'HalfWin', 10);
            testCase.verifyGreaterThanOrEqual( ...
                numel(small.correlations), numel(large.correlations), ...
                'HalfWin 大きいほど検出数が減るか同数');
        end
    end

    % ================================================================
    %  追加テスト: 正確なピーク数・位置・TOCSY/NOESY・history 詳細
    % ================================================================
    methods (Test)
        function testExactPeakCount(testCase)
            % nPeaks=2 のとき exactly 2 件のクロスピークが検出される
            d = testCase.make2DData('nPeaks', 2);
            result = nmr.processing.detectCorrelations(d, 'MinHeight', 0.05);
            testCase.verifyEqual(numel(result.correlations), 2, ...
                '既知 2 ピーク → 2 件検出');
        end

        function testDetectedPpmF2NearInsertionPoint(testCase)
            % 検出 ppm_f2 が合成データ挿入位置の ppm に近い (許容誤差 1 ppm)
            % make2DData: nPeaks=1 のとき rowPos = round(linspace(nF2*0.2, nF2*0.8, 1))
            %   = round(nF2*0.8) (linspace(a,b,1)=b)
            nF2 = 64;
            d   = testCase.make2DData('nPeaks', 1, 'nF2', nF2);
            ppmF2    = linspace(10, 0, nF2)';
            rowPos   = round(linspace(round(nF2*0.2), round(nF2*0.8), 1));
            expectedPpm = ppmF2(rowPos);
            result = nmr.processing.detectCorrelations(d, 'MinHeight', 0.05);
            testCase.verifyNotEmpty(result.correlations, 'ピーク検出される');
            testCase.verifyLessThanOrEqual( ...
                abs(result.correlations(1).ppm_f2 - expectedPpm), 1.0, ...
                '検出 ppm_f2 が挿入点 ppm から ±1 ppm 以内');
        end

        function testAllZeroSpectrumHistoryAppended(testCase)
            % 全ゼロスペクトルでも proc.history に detectCorrelations エントリが追加される
            % (バグ回帰: maxVal<=0 ブランチで appendHistory_ 戻り値を使わなかった)
            d = testCase.make2DData('nPeaks', 0);
            result = nmr.processing.detectCorrelations(d);
            testCase.verifyTrue(isfield(result.proc, 'history'), 'proc.history が存在');
            ops = {result.proc.history.operation};
            testCase.verifyTrue(any(strcmp(ops, 'detectCorrelations')), ...
                '全ゼロスペクトルでも detectCorrelations エントリが history に追加される');
        end

        function testTypeOverrideTOCSY(testCase)
            % Type='TOCSY' → type='TOCSY', semantic_tag='H-H_bond'
            d = testCase.make2DData('nPeaks', 1);
            result = nmr.processing.detectCorrelations(d, 'Type', 'TOCSY');
            testCase.verifyNotEmpty(result.correlations, 'ピーク検出される');
            testCase.verifyEqual(result.correlations(1).type, 'TOCSY');
            testCase.verifyEqual(result.correlations(1).semantic_tag, 'H-H_bond');
        end

        function testAutoTypeFromInfoExperimentNoesy(testCase)
            % info.experiment = 'noesyph' → NOESY / H-H_spatial
            d = testCase.make2DData('nPeaks', 1);
            d.info.experiment = 'noesyph';
            result = nmr.processing.detectCorrelations(d);
            testCase.verifyNotEmpty(result.correlations, 'ピーク検出される');
            testCase.verifyEqual(result.correlations(1).type, 'NOESY');
            testCase.verifyEqual(result.correlations(1).semantic_tag, 'H-H_spatial');
        end

        function testAutoTypeFromInfoExperimentHmqc(testCase)
            % info.experiment = 'hmqcgpqf' → resolveTypeTag_ は HSQC にマップ
            d = testCase.make2DData('nPeaks', 1);
            d.info.experiment = 'hmqcgpqf';
            result = nmr.processing.detectCorrelations(d);
            testCase.verifyNotEmpty(result.correlations, 'ピーク検出される');
            testCase.verifyEqual(result.correlations(1).type, 'HSQC', ...
                'HMQC は HSQC にマップされる (resolveTypeTag_ ADR-023)');
            testCase.verifyEqual(result.correlations(1).semantic_tag, 'H-C_1bond');
        end

        function testHistoryParamsMinHeightAndType(testCase)
            % history.params に minHeight と type が記録される
            d = testCase.make2DData('nPeaks', 1);
            result = nmr.processing.detectCorrelations(d, 'MinHeight', 0.1, 'Type', 'COSY');
            ops = {result.proc.history.operation};
            idx = find(strcmp(ops, 'detectCorrelations'), 1, 'last');
            p   = result.proc.history(idx).params;
            testCase.verifyTrue(isfield(p, 'minHeight'), 'history.params.minHeight が存在');
            testCase.verifyEqual(p.minHeight, 0.1, 'minHeight が正確に記録される');
            testCase.verifyTrue(isfield(p, 'type'), 'history.params.type が存在');
            testCase.verifyEqual(p.type, 'COSY', 'type が正確に記録される');
        end

        function testIntensityEqualsNormalizedPeakHeight(testCase)
            % intensity = peakAmp / maxVal (正規化強度)
            % 最強ピーク (1.0) の intensity は 1.0 になるはず
            d = testCase.make2DData('nPeaks', 1, 'peakAmps', 1.0);
            result = nmr.processing.detectCorrelations(d, 'MinHeight', 0.05);
            testCase.verifyNotEmpty(result.correlations, 'ピーク検出される');
            testCase.verifyEqual(result.correlations(1).intensity, 1.0, ...
                'AbsTol', 1e-9, '最強ピークの intensity = 1.0');
        end

        function testComplexSpecDataUsesRealPart(testCase)
            % UseAbs=false (default) の場合 real(spec.data) を使う
            % 虚部にのみピークを置いた場合 → real() ではゼロ → 未検出
            d = testCase.make2DData('nPeaks', 0);
            d.spec.data = complex(zeros(64, 48), ones(64, 48));  % 虚部に一様強度
            result = nmr.processing.detectCorrelations(d, 'UseAbs', false, 'MinHeight', 0.05);
            testCase.verifyEqual(numel(result.correlations), 0, ...
                '虚部だけのスペクトルは UseAbs=false で未検出');
        end
    end

% ========================================================================
%  Helper methods (private)
% ========================================================================
    methods (Access = private)
    function d = make2DData(~, varargin)
    % 最小限の 2D nmrData (合成クロスピーク付き) を作成する
    %
    % Options:
    %   'nPeaks'   (default 1) - 挿入クロスピーク数
    %   'peakAmps' (default 1.0) - 各ピーク振幅 (スカラーまたは nPeaks 長ベクトル)
    %   'nF2'      (default 64)
    %   'nF1'      (default 48)
        p = inputParser;
        addParameter(p, 'nPeaks',   1,   @(x) isnumeric(x) && x >= 0);
        addParameter(p, 'peakAmps', 1.0, @isnumeric);
        addParameter(p, 'nF2',      64,  @(x) isnumeric(x) && x > 1);
        addParameter(p, 'nF1',      48,  @(x) isnumeric(x) && x > 1);
        parse(p, varargin{:});
        nPeaks   = p.Results.nPeaks;
        peakAmps = p.Results.peakAmps(:);
        nF2      = p.Results.nF2;
        nF1      = p.Results.nF1;

        if numel(peakAmps) == 1
            peakAmps = repmat(peakAmps, nPeaks, 1);
        end

        % 2D スペクトル (実部に Gaussian クロスピーク挿入)
        spec2d = zeros(nF2, nF1);
        if nPeaks > 0
            % ピーク位置を境界から離して等間隔に配置
            rowPos = round(linspace(round(nF2*0.2), round(nF2*0.8), nPeaks));
            colPos = round(linspace(round(nF1*0.2), round(nF1*0.8), nPeaks));
            for k = 1:nPeaks
                spec2d(rowPos(k), colPos(k)) = peakAmps(k);
            end
        end

        % spec.ppm (F2, descending 10→0 ppm)
        ppmF2 = linspace(10, 0, nF2)';
        % spec.ppm_f1 (F1, descending 200→0 ppm)
        ppmF1 = linspace(200, 0, nF1)';

        d.raw.fid              = zeros(nF2, nF1);   % not used by detectCorrelations
        d.raw.dim              = 2;
        d.raw.time             = [];
        d.params.bf            = 600.0;
        d.params.sw_hz         = 6000.0;
        d.params.npts          = nF2;
        d.params.nucleus       = '1H';
        d.params.ref_ppm       = 0;
        d.params.bf_f1         = 150.9;
        d.params.sw_hz_f1      = 30000.0;
        d.params.npts_f1       = nF1;
        d.params.nucleus_f1    = '13C';
        d.params.ref_ppm_f1    = 0;
        d.proc.isFT            = true;
        d.proc.isPhased        = true;
        d.info.vendor          = 'Bruker';
        d.info.source_path     = '/synthetic/test';
        d.info.experiment      = 'hsqcetgpprsisp2';
        d.spec.data            = complex(spec2d);
        d.spec.ppm             = ppmF2;
        d.spec.hz              = (ppmF2 - 0) .* 600.0;
        d.spec.ppm_f1          = ppmF1;
        d.spec.hz_f1           = (ppmF1 - 0) .* 150.9;
    end
end

end
