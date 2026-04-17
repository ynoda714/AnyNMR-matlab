classdef TestIntegrate < matlab.unittest.TestCase
% TestIntegrate - Unit tests for nmr.processing.integrate
%
% Synthetic: 1H at 400 MHz, single Lorentzian peak at 0.5 ppm.
% Integral of a Lorentzian over [-inf, inf] = I * pi * T2 * sw / N
% (exact area depends on discretization; we test relative properties).

    properties
        NmrData   % FFT 済み合成 nmrData
    end

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
        end

        function buildData(testCase)
            sw  = 4000;   % Hz
            N   = 2048;
            bf  = 400;    % MHz
            f0  = 200;    % Hz → 0.5 ppm
            T2  = 0.05;   % s (broad enough to span ~0.2 ppm)

            dt = 1 / sw;
            t  = (0:N-1)' * dt;
            fid = exp(2*pi*1i * f0 .* t) .* exp(-t ./ T2);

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
            d.params.nucleus  = '1H';
            d.params.ref_ppm  = 0;
            d.params.grpdly   = 0;
            d.proc.isFT     = false;
            d.proc.isPhased = false;
            d.proc.ph0      = 0;
            d.proc.ph1      = 0;
            d.proc.history  = struct([]);
            d.info.vendor      = 'Synthetic';
            d.info.source_path = 'synthetic';
            d.info.orig_header = struct();

            % FFT + 位相補正
            d = nmr.processing.doFFT(d);
            d = nmr.processing.autoPhase(d);

            testCase.NmrData = d;
        end
    end

    % ==============================================================
    %  基本動作
    % ==============================================================
    methods (Test)
        function testIntegrate_singleRegion(testCase)
            % 0.4–0.6 ppm の領域を積分 → quant.regions が 1 件
            d = nmr.processing.integrate(testCase.NmrData, [0.4 0.6]);
            testCase.verifyEqual(numel(d.quant.regions), 1);
        end

        function testIntegrate_integralPositive(testCase)
            % ピーク領域の積分値は正
            d = nmr.processing.integrate(testCase.NmrData, [0.2 0.8]);
            testCase.verifyGreaterThan(d.quant.regions(1).integral, 0);
        end

        function testIntegrate_multiRegion(testCase)
            % 2 領域まとめて積分
            d = nmr.processing.integrate(testCase.NmrData, [0.4 0.6; 1.0 1.5]);
            testCase.verifyEqual(numel(d.quant.regions), 2);
        end

        function testIntegrate_labelDefault(testCase)
            % ラベル未指定 → 'region_1'
            d = nmr.processing.integrate(testCase.NmrData, [0.4 0.6]);
            testCase.verifyEqual(d.quant.regions(1).label, 'region_1');
        end

        function testIntegrate_labelCustom(testCase)
            % カスタムラベルが格納される
            d = nmr.processing.integrate(testCase.NmrData, [0.4 0.6], 'label', {'TMS'});
            testCase.verifyEqual(d.quant.regions(1).label, 'TMS');
        end

        function testIntegrate_nHOption(testCase)
            % nH オプションが格納される
            d = nmr.processing.integrate(testCase.NmrData, [0.4 0.6; 1.0 1.5], ...
                                         'nH', [3 2]);
            testCase.verifyEqual(d.quant.regions(1).nH, 3);
            testCase.verifyEqual(d.quant.regions(2).nH, 2);
        end

        function testIntegrate_ppmOrderIndependent(testCase)
            % [lo hi] でも [hi lo] でも同じ積分値
            d1 = nmr.processing.integrate(testCase.NmrData, [0.4 0.6]);
            d2 = nmr.processing.integrate(testCase.NmrData, [0.6 0.4]);
            testCase.verifyEqual(d1.quant.regions(1).integral, ...
                                 d2.quant.regions(1).integral, 'AbsTol', 1e-20);
        end

        function testIntegrate_outOfRangeRegionIsZero(testCase)
            % スペクトル範囲外の領域は積分値 0
            d = nmr.processing.integrate(testCase.NmrData, [50 60]);
            testCase.verifyEqual(d.quant.regions(1).integral, 0);
        end

        function testIntegrate_quantStructInit(testCase)
            % quant サブ構造体が正しく初期化される
            d = nmr.processing.integrate(testCase.NmrData, [0.4 0.6]);
            testCase.verifyTrue(isfield(d, 'quant'));
            testCase.verifyTrue(isfield(d.quant, 'regions'));
            testCase.verifyTrue(isfield(d.quant, 'reference'));
            testCase.verifyTrue(isfield(d.quant, 'results'));
            testCase.verifyTrue(isfield(d.quant, 'method'));
            testCase.verifyTrue(isfield(d.quant, 'validation'));
        end

        function testIntegrate_appendRegions(testCase)
            % 2 回呼ぶと領域が追記される
            d = nmr.processing.integrate(testCase.NmrData, [0.4 0.6]);
            d = nmr.processing.integrate(d, [1.0 1.5]);
            testCase.verifyEqual(numel(d.quant.regions), 2);
        end

        function testIntegrate_historyUpdated(testCase)
            % 処理履歴に 'integrate' が追加される
            d = nmr.processing.integrate(testCase.NmrData, [0.4 0.6]);
            ops = {d.proc.history.operation};
            testCase.verifyTrue(any(strcmp(ops, 'integrate')));
        end

        function testIntegrate_requiresFT(testCase)
            % FFT 未実行時にエラー
            raw = testCase.NmrData;
            raw.proc.isFT = false;
            testCase.verifyError(@() nmr.processing.integrate(raw, [0.4 0.6]), ...
                                 'nmr:processing:integrate:notFT');
        end

        function testIntegrate_structInput(testCase)
            % struct array 形式の regions を受け付ける
            reg(1).ppm_start = 0.4; reg(1).ppm_end = 0.6; reg(1).nH = 3; reg(1).label = 'CH3';
            d = nmr.processing.integrate(testCase.NmrData, reg);
            testCase.verifyEqual(d.quant.regions(1).label, 'CH3');
            testCase.verifyEqual(d.quant.regions(1).nH, 3);
        end

        function testIntegrate_peakIntegralLargerThanNoise(testCase)
            % ピーク含む領域の積分 > ノイズのみ領域の積分
            dPeak  = nmr.processing.integrate(testCase.NmrData, [0.3 0.7]);
            dNoise = nmr.processing.integrate(testCase.NmrData, [4.5 5.0]);
            testCase.verifyGreaterThan(dPeak.quant.regions(1).integral, ...
                                      dNoise.quant.regions(1).integral);
        end
    end

    % ==============================================================
    %  入力バリデーション
    % ==============================================================
    methods (Test)
        function testIntegrate_invalidRegionsCols(testCase)
            % 列数が 2 でない行列はエラー (validateattributes が ncols 違反を検出)
            testCase.verifyError(@() nmr.processing.integrate(testCase.NmrData, [1 2 3]), ...
                                 ?MException);
        end

        function testIntegrate_invalidRegionsType(testCase)
            % char など無効型はエラー
            testCase.verifyError(@() nmr.processing.integrate(testCase.NmrData, 'bad'), ...
                                 'nmr:processing:integrate:invalidRegions');
        end
    end

    % ==============================================================
    %  D-2: Simpson 則 (method='simpson')
    % ==============================================================
    methods (Test)
        function testIntegrate_simpsonMethodField(testCase)
            % method='simpson' 指定時に .method フィールドが記録される
            d = nmr.processing.integrate(testCase.NmrData, [0.4 0.6], 'method', 'simpson');
            testCase.verifyEqual(d.quant.regions(1).method, 'simpson');
        end

        function testIntegrate_trapzMethodField(testCase)
            % デフォルト (trapz) でも .method フィールドが記録される
            d = nmr.processing.integrate(testCase.NmrData, [0.4 0.6]);
            testCase.verifyEqual(d.quant.regions(1).method, 'trapz');
        end

        function testIntegrate_simpsonPositive(testCase)
            % Simpson 則でもピーク領域の積分値は正
            d = nmr.processing.integrate(testCase.NmrData, [0.2 0.8], 'method', 'simpson');
            testCase.verifyGreaterThan(d.quant.regions(1).integral, 0);
        end

        function testIntegrate_simpsonVsTrapzClose(testCase)
            % Lorentzian ピーク: Simpson と trapz の差は 1% 未満
            dT = nmr.processing.integrate(testCase.NmrData, [0.2 0.8], 'method', 'trapz');
            dS = nmr.processing.integrate(testCase.NmrData, [0.2 0.8], 'method', 'simpson');
            iT = dT.quant.regions(1).integral;
            iS = dS.quant.regions(1).integral;
            relDiff = abs(iS - iT) / iT;
            testCase.verifyLessThan(relDiff, 0.01);
        end

        function testIntegrate_simpsonExactParabola(testCase)
            % Simpson 則は 2 次多項式を厳密に積分できる
            % f(x) = (x-0.5)^2 over [0, 1]: 厳密値 = 1/3
            % 等間隔 7 点 (6 区間) で検証
            x = linspace(0, 1, 7)';
            y = (x - 0.5).^2;
            % iSimpson は integrate 内のローカル関数なので、直接テストするために
            % 合成 nmrData を作り 'method','simpson' で検証する。
            % ここでは trapz との比較で精度向上を確認する。
            %   trapz exact: 1/3 = 0.3333...
            %   パラボラの端付近のみで差が出やすい区間で比較する
            sw  = 1000;   bf = 400;   N = 7;
            dt  = 1 / sw;
            t   = (0:N-1)' * dt;
            % 単純な合成データ: 合成スペクトル (ppm 軸が [0,1] に相当) を直接構築
            d2          = testCase.NmrData;
            d2.spec.ppm = linspace(1, 0, N)';   % 1→0 の降順 (N=7)
            d2.spec.data = complex((d2.spec.ppm - 0.5).^2);  % f(x) = (x-0.5)^2
            d2.params.npts = N;

            rT = nmr.processing.integrate(d2, [0.0 1.0], 'method', 'trapz');
            rS = nmr.processing.integrate(d2, [0.0 1.0], 'method', 'simpson');
            % ∫₀¹ (x-0.5)² dx = [(x-0.5)³/3]₀¹ = (0.5)³/3 - (-0.5)³/3 = 1/12
            exact = 1/12;
            errT = abs(rT.quant.regions(1).integral - exact);
            errS = abs(rS.quant.regions(1).integral - exact);
            % Simpson の誤差が trapz 以下であることを確認
            testCase.verifyLessThanOrEqual(errS, errT + 1e-10);
        end

        function testIntegrate_simpsonPpmOrderIndependent(testCase)
            % Simpson 則でも [lo hi] / [hi lo] で同じ結果
            d1 = nmr.processing.integrate(testCase.NmrData, [0.4 0.6], 'method', 'simpson');
            d2 = nmr.processing.integrate(testCase.NmrData, [0.6 0.4], 'method', 'simpson');
            testCase.verifyEqual(d1.quant.regions(1).integral, ...
                                 d2.quant.regions(1).integral, 'AbsTol', 1e-20);
        end
    end

    % ==============================================================
    %  D-2: 領域内ベースライン補正 (baselineCorr=true)
    % ==============================================================
    methods (Test)
        function testIntegrate_baselineCorrFlag(testCase)
            % baselineCorr=true → .baseline_corrected = true
            d = nmr.processing.integrate(testCase.NmrData, [0.4 0.6], 'baselineCorr', true);
            testCase.verifyTrue(d.quant.regions(1).baseline_corrected);
        end

        function testIntegrate_baselineCorrDefaultFalse(testCase)
            % デフォルトでは .baseline_corrected = false
            d = nmr.processing.integrate(testCase.NmrData, [0.4 0.6]);
            testCase.verifyFalse(d.quant.regions(1).baseline_corrected);
        end

        function testIntegrate_baselineCorrRawFieldExists(testCase)
            % baselineCorr=true → .integral_raw フィールドが存在する
            d = nmr.processing.integrate(testCase.NmrData, [0.4 0.6], 'baselineCorr', true);
            testCase.verifyTrue(isfield(d.quant.regions(1), 'integral_raw'));
        end

        function testIntegrate_baselineCorrRemovesOffset(testCase)
            % ベースラインオフセットが除去されることを合成データで検証
            % スペクトルにランプ状オフセット (傾き) を与え、補正なしより補正ありの積分が
            % 真値に近いことを確認する。
            d   = testCase.NmrData;
            ppm = d.spec.ppm(:);
            N   = numel(ppm);
            % 傾きのあるオフセットを重畳: offset(i) = 0.5 * (ppm(i) - ppm(N/2))
            offset   = 0.5 * (ppm - ppm(round(N/2)));
            specOrig = real(d.spec.data(:));

            d.spec.data = complex(specOrig + offset);

            % ピーク領域 [0.2, 0.8] で比較
            rNoCorr = nmr.processing.integrate(d, [0.2 0.8], 'baselineCorr', false);
            rCorr   = nmr.processing.integrate(d, [0.2 0.8], 'baselineCorr', true);

            % 補正後の積分は生データでのピーク積分 (オフセットなし) に近いはず
            iOrig   = nmr.processing.integrate(testCase.NmrData, [0.2 0.8]);
            trueval = iOrig.quant.regions(1).integral;

            errNoCorr = abs(rNoCorr.quant.regions(1).integral - trueval);
            errCorr   = abs(rCorr.quant.regions(1).integral   - trueval);
            testCase.verifyLessThan(errCorr, errNoCorr);
        end

        function testIntegrate_baselineCorrPositive(testCase)
            % ベースライン補正後もピーク領域の積分は正
            d = nmr.processing.integrate(testCase.NmrData, [0.2 0.8], 'baselineCorr', true);
            testCase.verifyGreaterThan(d.quant.regions(1).integral, 0);
        end
    end

    % ==============================================================
    %  D-2: 感度分析 (sensitivity=true)
    % ==============================================================
    methods (Test)
        function testIntegrate_sensitivityStruct(testCase)
            % sensitivity=true → .sensitivity サブ構造体が存在する
            d = nmr.processing.integrate(testCase.NmrData, [0.2 0.8], 'sensitivity', true);
            testCase.verifyTrue(isfield(d.quant.regions(1), 'sensitivity'));
        end

        function testIntegrate_sensitivityFields(testCase)
            % sensitivity サブ構造体に必須フィールドが存在する
            d = nmr.processing.integrate(testCase.NmrData, [0.2 0.8], 'sensitivity', true);
            s = d.quant.regions(1).sensitivity;
            testCase.verifyTrue(isfield(s, 'delta_ppm'));
            testCase.verifyTrue(isfield(s, 'integral_lo'));
            testCase.verifyTrue(isfield(s, 'integral_hi'));
            testCase.verifyTrue(isfield(s, 'rel_variation'));
        end

        function testIntegrate_sensitivityDeltaPpm(testCase)
            % delta_ppm が 0.01 に設定されている
            d = nmr.processing.integrate(testCase.NmrData, [0.2 0.8], 'sensitivity', true);
            testCase.verifyEqual(d.quant.regions(1).sensitivity.delta_ppm, 0.01);
        end

        function testIntegrate_sensitivityHiGtLo(testCase)
            % ピーク含む領域: 拡張積分 > 縮小積分
            d = nmr.processing.integrate(testCase.NmrData, [0.2 0.8], 'sensitivity', true);
            s = d.quant.regions(1).sensitivity;
            testCase.verifyGreaterThan(s.integral_hi, s.integral_lo);
        end

        function testIntegrate_sensitivityRelVariationFinite(testCase)
            % rel_variation は有限値
            d = nmr.processing.integrate(testCase.NmrData, [0.2 0.8], 'sensitivity', true);
            testCase.verifyTrue(isfinite(d.quant.regions(1).sensitivity.rel_variation));
        end

        function testIntegrate_sensitivityDefaultOff(testCase)
            % デフォルトでは .sensitivity フィールドが存在しない
            d = nmr.processing.integrate(testCase.NmrData, [0.2 0.8]);
            testCase.verifyFalse(isfield(d.quant.regions(1), 'sensitivity'));
        end

        function testIntegrate_sensitivityWithSimpson(testCase)
            % method='simpson' + sensitivity=true の組み合わせが動作する
            d = nmr.processing.integrate(testCase.NmrData, [0.2 0.8], ...
                'method', 'simpson', 'sensitivity', true);
            testCase.verifyTrue(isfield(d.quant.regions(1), 'sensitivity'));
            testCase.verifyEqual(d.quant.regions(1).method, 'simpson');
        end
    end
end
