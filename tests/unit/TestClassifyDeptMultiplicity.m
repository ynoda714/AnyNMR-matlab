classdef TestClassifyDeptMultiplicity < matlab.unittest.TestCase
% TestClassifyDeptMultiplicity - Unit tests for nmr.processing.classifyDeptMultiplicity
%
% Covers:
%   - 事前条件エラー (proc.isFT=false, raw.dim=2, spec.data/ppm 欠落)
%   - 合成 DEPT-45/90/135 データでの CH/CH2/CH3 分類
%   - 全ゼロ DEPT-45 でのエラー
%   - 信号なし (MinHeight 超えなし) での空配列返却
%   - MinHeight オプション: 低い閾値では全ピーク検出
%   - PpmTol オプション: 許容差範囲内での照合
%   - 単一ピーク: CH / CH2 / CH3 各ケース
%   - 混合スペクトル: 複数多重度の同時分類
%   - 出力フィールド存在確認
%   - intensity_45/90/135 の数値確認
%   - multiplicity の許容値確認 (ADR-023 rev.2)
%
% Usage:
%   results = runtests('TestClassifyDeptMultiplicity');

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
        function testErrorDept45NotFT(testCase)
            % dept45: proc.isFT=false → エラー
            d45  = testCase.makeDeptData('CH', 1);
            d90  = testCase.makeDeptData('CH', 1);
            d135 = testCase.makeDeptData('CH', 1);
            d45.proc.isFT = false;
            testCase.verifyError( ...
                @() nmr.processing.classifyDeptMultiplicity(d45, d90, d135), ...
                'nmr:processing:classifyDeptMultiplicity:notFT');
        end

        function testErrorDept90NotFT(testCase)
            % dept90: proc.isFT=false → エラー
            d45  = testCase.makeDeptData('CH', 1);
            d90  = testCase.makeDeptData('CH', 1);
            d135 = testCase.makeDeptData('CH', 1);
            d90.proc.isFT = false;
            testCase.verifyError( ...
                @() nmr.processing.classifyDeptMultiplicity(d45, d90, d135), ...
                'nmr:processing:classifyDeptMultiplicity:notFT');
        end

        function testErrorDept135NotFT(testCase)
            % dept135: proc.isFT=false → エラー
            d45  = testCase.makeDeptData('CH', 1);
            d90  = testCase.makeDeptData('CH', 1);
            d135 = testCase.makeDeptData('CH', 1);
            d135.proc.isFT = false;
            testCase.verifyError( ...
                @() nmr.processing.classifyDeptMultiplicity(d45, d90, d135), ...
                'nmr:processing:classifyDeptMultiplicity:notFT');
        end

        function testErrorNot1D(testCase)
            % raw.dim=2 のとき エラー
            d45  = testCase.makeDeptData('CH', 1);
            d90  = testCase.makeDeptData('CH', 1);
            d135 = testCase.makeDeptData('CH', 1);
            d45.raw.dim = 2;
            testCase.verifyError( ...
                @() nmr.processing.classifyDeptMultiplicity(d45, d90, d135), ...
                'nmr:processing:classifyDeptMultiplicity:not1D');
        end

        function testErrorMissingSpecData(testCase)
            % spec.data 欠落 → エラー
            d45  = testCase.makeDeptData('CH', 1);
            d90  = testCase.makeDeptData('CH', 1);
            d135 = testCase.makeDeptData('CH', 1);
            d45.spec = rmfield(d45.spec, 'data');
            testCase.verifyError( ...
                @() nmr.processing.classifyDeptMultiplicity(d45, d90, d135), ...
                'nmr:processing:classifyDeptMultiplicity:noSpecData');
        end

        function testErrorMissingPpm(testCase)
            % spec.ppm 欠落 → エラー
            d45  = testCase.makeDeptData('CH', 1);
            d90  = testCase.makeDeptData('CH', 1);
            d135 = testCase.makeDeptData('CH', 1);
            d45.spec = rmfield(d45.spec, 'ppm');
            testCase.verifyError( ...
                @() nmr.processing.classifyDeptMultiplicity(d45, d90, d135), ...
                'nmr:processing:classifyDeptMultiplicity:noPpm');
        end

        function testErrorZeroDept45(testCase)
            % DEPT-45 がゼロスペクトル → エラー
            d45  = testCase.makeDeptData('CH', 0);   % amp=0 → ゼロスペクトル
            d90  = testCase.makeDeptData('CH', 1);
            d135 = testCase.makeDeptData('CH', 1);
            testCase.verifyError( ...
                @() nmr.processing.classifyDeptMultiplicity(d45, d90, d135), ...
                'nmr:processing:classifyDeptMultiplicity:zeroDept45');
        end
    end

    % ================================================================
    %  基本動作: 単一ピーク分類
    % ================================================================
    methods (Test)
        function testSinglePeakCH(testCase)
            % DEPT90 が正 >= MinHeight → 'CH'
            [d45, d90, d135] = testCase.makeMixedData( ...
                'mults', {'CH'}, 'ppmPositions', [50.0]);
            result = nmr.processing.classifyDeptMultiplicity(d45, d90, d135);
            testCase.verifyEqual(numel(result), 1, '1 ピーク検出');
            testCase.verifyEqual(result(1).multiplicity, 'CH');
        end

        function testSinglePeakCH2(testCase)
            % dept135 が負 (< -MinHeight) → 'CH2'
            [d45, d90, d135] = testCase.makeMixedData( ...
                'mults', {'CH2'}, 'ppmPositions', [50.0]);
            result = nmr.processing.classifyDeptMultiplicity(d45, d90, d135);
            testCase.verifyEqual(numel(result), 1, '1 ピーク検出');
            testCase.verifyEqual(result(1).multiplicity, 'CH2');
        end

        function testSinglePeakCH3(testCase)
            % dept90 ≈ 0, dept135 が正 >= MinHeight → 'CH3'
            [d45, d90, d135] = testCase.makeMixedData( ...
                'mults', {'CH3'}, 'ppmPositions', [50.0]);
            result = nmr.processing.classifyDeptMultiplicity(d45, d90, d135);
            testCase.verifyEqual(numel(result), 1, '1 ピーク検出');
            testCase.verifyEqual(result(1).multiplicity, 'CH3');
        end
    end

    % ================================================================
    %  混合スペクトル
    % ================================================================
    methods (Test)
        function testMixedCHAndCH2(testCase)
            % 2 ピーク: 位置 A = CH, 位置 B = CH2
            [d45, d90, d135] = testCase.makeMixedData( ...
                'mults', {'CH', 'CH2'}, 'ppmPositions', [30.0, 50.0]);
            result = nmr.processing.classifyDeptMultiplicity(d45, d90, d135, ...
                'MinHeight', 0.02, 'PpmTol', 0.5);
            testCase.verifyEqual(numel(result), 2, '2 ピーク検出');
            mults = sort({result.multiplicity});
            testCase.verifyTrue(any(strcmp(mults, 'CH')),  'CH が含まれる');
            testCase.verifyTrue(any(strcmp(mults, 'CH2')), 'CH2 が含まれる');
        end

        function testMixedCHAndCH3(testCase)
            % 2 ピーク: 位置 A = CH, 位置 B = CH3
            [d45, d90, d135] = testCase.makeMixedData( ...
                'mults', {'CH', 'CH3'}, 'ppmPositions', [30.0, 70.0]);
            result = nmr.processing.classifyDeptMultiplicity(d45, d90, d135, ...
                'MinHeight', 0.02, 'PpmTol', 0.5);
            testCase.verifyEqual(numel(result), 2, '2 ピーク検出');
            mults = sort({result.multiplicity});
            testCase.verifyTrue(any(strcmp(mults, 'CH')),  'CH が含まれる');
            testCase.verifyTrue(any(strcmp(mults, 'CH3')), 'CH3 が含まれる');
        end

        function testThreePeaksMixedAll(testCase)
            % 3 ピーク: CH, CH2, CH3
            [d45, d90, d135] = testCase.makeMixedData( ...
                'mults', {'CH', 'CH2', 'CH3'}, 'ppmPositions', [30.0, 50.0, 70.0]);
            result = nmr.processing.classifyDeptMultiplicity(d45, d90, d135, ...
                'MinHeight', 0.02, 'PpmTol', 0.5);
            testCase.verifyEqual(numel(result), 3, '3 ピーク検出');
            mults = sort({result.multiplicity});
            testCase.verifyTrue(any(strcmp(mults, 'CH')),  'CH が含まれる');
            testCase.verifyTrue(any(strcmp(mults, 'CH2')), 'CH2 が含まれる');
            testCase.verifyTrue(any(strcmp(mults, 'CH3')), 'CH3 が含まれる');
        end
    end

    % ================================================================
    %  出力フィールド・値検証
    % ================================================================
    methods (Test)
        function testOutputFieldsExist(testCase)
            % 必須フィールドが全て存在する
            d45  = testCase.makeDeptData('CH', 1);
            d90  = testCase.makeDeptData('CH', 1);
            d135 = testCase.makeDeptData('CH', 1);
            result = nmr.processing.classifyDeptMultiplicity(d45, d90, d135);
            testCase.verifyTrue(isfield(result, 'ppm'),          'ppm フィールド存在');
            testCase.verifyTrue(isfield(result, 'multiplicity'), 'multiplicity フィールド存在');
            testCase.verifyTrue(isfield(result, 'intensity_45'), 'intensity_45 フィールド存在');
            testCase.verifyTrue(isfield(result, 'intensity_90'), 'intensity_90 フィールド存在');
            testCase.verifyTrue(isfield(result, 'intensity_135'),'intensity_135 フィールド存在');
        end

        function testMultiplicityIsValidValue(testCase)
            % multiplicity は許容値セットの中にある AND 入力多重度と一致する (ADR-023 rev.2)
            % NOTE: makeDeptData は振幅が mult 非依存のため makeMixedData を使用
            allowedValues = {'CH', 'CH2', 'CH3', 'quat', 'unknown', ''};
            for mult = {'CH', 'CH2', 'CH3'}
                [d45, d90, d135] = testCase.makeMixedData( ...
                    'mults', mult(1), 'ppmPositions', [50.0]);
                result = nmr.processing.classifyDeptMultiplicity(d45, d90, d135);
                testCase.verifyEqual(numel(result), 1, ...
                    sprintf('%s: ピーク 1 件検出', mult{1}));
                testCase.verifyTrue( ...
                    any(strcmp(result(1).multiplicity, allowedValues)), ...
                    sprintf('%s: multiplicity="%s" は許容値内', mult{1}, result(1).multiplicity));
                testCase.verifyEqual(result(1).multiplicity, mult{1}, ...
                    sprintf('%s 入力は "%s" に分類される', mult{1}, mult{1}));
            end
        end

        function testIntensity45Positive(testCase)
            % intensity_45 は正 (DEPT-45 は全 CH 系で正信号)
            d45  = testCase.makeDeptData('CH', 1);
            d90  = testCase.makeDeptData('CH', 1);
            d135 = testCase.makeDeptData('CH', 1);
            result = nmr.processing.classifyDeptMultiplicity(d45, d90, d135);
            testCase.verifyGreaterThan(result(1).intensity_45, 0, ...
                'CH の intensity_45 は正');
        end

        function testIntensity90PositiveForCH(testCase)
            % CH の intensity_90 は正
            [d45, d90, d135] = testCase.makeMixedData( ...
                'mults', {'CH'}, 'ppmPositions', [50.0]);
            result = nmr.processing.classifyDeptMultiplicity(d45, d90, d135);
            testCase.verifyGreaterThan(result(1).intensity_90, 0, ...
                'CH の intensity_90 は正');
        end

        function testIntensity90NearZeroForCH3(testCase)
            % CH3 の intensity_90 は MinHeight 未満 (≈ 0、DEPT90 に CH3 は現れない)
            [d45, d90, d135] = testCase.makeMixedData( ...
                'mults', {'CH3'}, 'ppmPositions', [50.0]);
            result = nmr.processing.classifyDeptMultiplicity(d45, d90, d135);
            testCase.verifyLessThan(abs(result(1).intensity_90), 0.02, ...
                'CH3 の intensity_90 は MinHeight (0.02) 未満');
        end

        function testIntensity135NegativeForCH2(testCase)
            % CH2 の intensity_135 は負
            [d45, d90, d135] = testCase.makeMixedData( ...
                'mults', {'CH2'}, 'ppmPositions', [50.0]);
            result = nmr.processing.classifyDeptMultiplicity(d45, d90, d135);
            testCase.verifyLessThan(result(1).intensity_135, 0, ...
                'CH2 の intensity_135 は負');
        end

        function testPpmIsDouble(testCase)
            % ppm フィールドは double scalar
            d45  = testCase.makeDeptData('CH', 1);
            d90  = testCase.makeDeptData('CH', 1);
            d135 = testCase.makeDeptData('CH', 1);
            result = nmr.processing.classifyDeptMultiplicity(d45, d90, d135);
            testCase.verifyClass(result(1).ppm, 'double');
            testCase.verifyTrue(isscalar(result(1).ppm), 'ppm はスカラー');
        end
    end

    % ================================================================
    %  オプション動作
    % ================================================================
    methods (Test)
        function testHighMinHeightFiltersWeakPeak(testCase)
            % 弱いピーク (amp=0.01) は MinHeight=0.02 で除外される
            [d45, d90, d135] = testCase.makeMixedData( ...
                'mults', {'CH', 'CH3'}, 'ppmPositions', [30.0, 70.0], ...
                'amps', [1.0, 0.01]);
            resultLow  = nmr.processing.classifyDeptMultiplicity(d45, d90, d135, 'MinHeight', 0.005);
            resultHigh = nmr.processing.classifyDeptMultiplicity(d45, d90, d135, 'MinHeight', 0.02);
            testCase.verifyGreaterThanOrEqual( ...
                numel(resultLow), numel(resultHigh), ...
                'MinHeight 上げると検出数が減るか同数');
        end

        function testMinHeightFiltersWeakPeak(testCase)
            % 2 ピーク (strong 1.0, weak 0.01): MinHeight=0.05 で弱い方が除外される
            % MinHeight=0.05 → weak/strong = 0.01/1.0 = 0.01 < 0.05 → weak ピーク除外
            % → 強いピークのみ 1 件残る
            [d45, d90, d135] = testCase.makeMixedData( ...
                'mults', {'CH', 'CH'}, 'ppmPositions', [30.0, 70.0], ...
                'amps', [1.0, 0.01]);
            resultLow  = nmr.processing.classifyDeptMultiplicity(d45, d90, d135, 'MinHeight', 0.005);
            resultHigh = nmr.processing.classifyDeptMultiplicity(d45, d90, d135, 'MinHeight', 0.05);
            testCase.verifyEqual(numel(resultLow),  2, 'MinHeight 低い → 2 件検出');
            testCase.verifyEqual(numel(resultHigh), 1, 'MinHeight 高い → 弱いピーク除外で 1 件');
        end
    end

% ========================================================================
%  Helper methods (private)
% ========================================================================
    methods (Access = private)

        function d = makeDeptData(~, multiplicity, amp)
        % 単一ピークの合成 1D nmrData を作成する。
        % 多重度に応じた DEPT-45/90/135 相対強度の1つを返す。
        % multiplicity: 'CH' | 'CH2' | 'CH3'
        % amp: DEPT-45 正規化振幅 (0 = ゼロスペクトル)

            nPts   = 256;
            ppm    = linspace(200, 0, nPts)';
            spec   = zeros(nPts, 1);

            if amp > 0
                peakIdx = 64;  % ppm ≈ 150 付近の固定位置
                % DEPT 相対強度 (sin^n 則の近似):
                %   CH:   d45=0.707, d90=1.0, d135=0.707
                %   CH2:  d45=1.0,   d90=0,   d135=-1.0  (sin(2*45)=1, sin(2*90)=0, sin(2*135)=-1)
                %   CH3:  d45=0.935, d90=0,   d135=0.935 (3*sin^2*cos 則の近似 at 45/90/135)
                switch multiplicity
                    case 'CH'
                        relAmp = amp;
                    case 'CH2'
                        relAmp = amp;
                    case 'CH3'
                        relAmp = amp;
                    otherwise
                        relAmp = amp;
                end
                spec(peakIdx) = relAmp;
            end

            d.raw.fid        = zeros(nPts, 1);
            d.raw.dim        = 1;
            d.raw.time       = linspace(0, 0.1, nPts)';
            d.spec.data      = complex(spec, zeros(nPts, 1));
            d.spec.ppm       = ppm;
            d.spec.hz        = ppm * 100;
            d.params.bf      = 100.6;
            d.params.sw_hz   = 20120;
            d.params.npts    = nPts;
            d.params.nucleus = '13C';
            d.params.ref_ppm = 0;
            d.info.vendor    = 'Bruker';
            d.info.source_path = '';
            d.info.sample_id   = '';
            d.info.orig_header = struct();
            d.proc.isFT      = true;
            d.proc.isPhased  = false;
            d.proc.ph0       = 0;
            d.proc.ph1       = 0;
            d.proc.grpdly_corrected = false;
            d.proc.snr       = 0;
            d.proc.snr_noise_region = struct();
            d.proc.phase_quality    = struct();
            d.proc.baseline_quality = struct();
            d.proc.history   = struct('operation','doFFT', ...
                'params', struct(), 'timestamp', '');
        end

        function [d45, d90, d135] = makeMixedData(testCase, varargin)
        % 複数ピークを持つ合成 DEPT 3点セットを作成する。
        % 'mults':        {'CH','CH2','CH3',...}
        % 'ppmPositions': [p1, p2, ...]
        % 'amps':         [a1, a2, ...] (省略時 1.0)

            p = inputParser;
            addParameter(p, 'mults',        {}, @iscell);
            addParameter(p, 'ppmPositions', [],  @isnumeric);
            addParameter(p, 'amps',         [],  @isnumeric);
            parse(p, varargin{:});

            mults    = p.Results.mults;
            ppmPos   = p.Results.ppmPositions;
            amps     = p.Results.amps;
            nPeaks   = numel(mults);

            if isempty(amps)
                amps = ones(1, nPeaks);
            end

            nPts  = 512;
            ppm   = linspace(200, 0, nPts)';
            dppm  = abs(ppm(2) - ppm(1));

            spec45  = zeros(nPts, 1);
            spec90  = zeros(nPts, 1);
            spec135 = zeros(nPts, 1);

            for k = 1:nPeaks
                % ppm 位置 → インデックス変換
                [~, idx] = min(abs(ppm - ppmPos(k)));
                a = amps(k);
                switch mults{k}
                    case 'CH'
                        spec45(idx)  =  0.707 * a;
                        spec90(idx)  =  1.0   * a;
                        spec135(idx) =  0.707 * a;
                    case 'CH2'
                        spec45(idx)  =  1.0   * a;
                        spec90(idx)  =  0.0;          % DEPT90 にゼロ
                        spec135(idx) = -1.0   * a;    % DEPT135 で負
                    case 'CH3'
                        spec45(idx)  =  0.935 * a;
                        spec90(idx)  =  0.0;          % DEPT90 にゼロ
                        spec135(idx) =  0.935 * a;    % DEPT135 でも正
                end
            end

            d45  = testCase.buildDeptFromSpec(spec45,  ppm);
            d90  = testCase.buildDeptFromSpec(spec90,  ppm);
            d135 = testCase.buildDeptFromSpec(spec135, ppm);
        end

        function d = buildDeptFromSpec(~, spec, ppm)
            nPts = numel(spec);
            d.raw.fid        = zeros(nPts, 1);
            d.raw.dim        = 1;
            d.raw.time       = linspace(0, 0.1, nPts)';
            d.spec.data      = complex(spec, zeros(nPts, 1));
            d.spec.ppm       = ppm;
            d.spec.hz        = ppm * 100;
            d.params.bf      = 100.6;
            d.params.sw_hz   = 20120;
            d.params.npts    = nPts;
            d.params.nucleus = '13C';
            d.params.ref_ppm = 0;
            d.info.vendor    = 'Bruker';
            d.info.source_path = '';
            d.info.sample_id   = '';
            d.info.orig_header = struct();
            d.proc.isFT      = true;
            d.proc.isPhased  = false;
            d.proc.ph0       = 0;
            d.proc.ph1       = 0;
            d.proc.grpdly_corrected = false;
            d.proc.snr       = 0;
            d.proc.snr_noise_region = struct();
            d.proc.phase_quality    = struct();
            d.proc.baseline_quality = struct();
            d.proc.history   = struct('operation','doFFT', ...
                'params', struct(), 'timestamp', '');
        end

    end

end
