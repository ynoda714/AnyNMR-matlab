classdef TestEstimateT2starFid < matlab.unittest.TestCase
% TestEstimateT2starFid — Unit tests for nmr.processing.estimateT2starFid (Phase E-3a)
%
% Tests FID time-domain T2* estimation using synthetic nmrData from TestHelpers.
% Validates accuracy within specified tolerances and edge-case robustness.
%
% Coverage:
%   - Basic T2* recovery from single-peak FID (various T2* values)
%   - Accuracy tolerance (±30% for typical T2* range)
%   - peakPpm option (explicit demodulation frequency)
%   - Multi-peak FID (dominant peak recovery)
%   - Edge cases: zero FID, very few points, insufficient SNR
%   - noiseFrac and snrThreshold options
%   - Returns NaN gracefully for invalid inputs

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
            addpath(fullfile(root, 'tests', 'util'));
        end
    end

    methods (Test)
        %% ── 基本精度テスト ──────────────────────────────────────────

        function testSinglePeak_T2_100ms(tc)
            % T2* = 100 ms, 1H, 400 MHz, single Lorentzian
            % FID は純粋な指数減衰 → log-linear fit で高精度に復元できる
            T2true = 0.100;  % s
            d = TestHelpers.makeSyntheticSpectrum('T2', T2true, 'freq_hz', 200);
            t2est = nmr.processing.estimateT2starFid(d);
            tc.verifyTrue(isfinite(t2est), 'T2* should be finite for clean FID');
            tc.verifyGreaterThan(t2est, 0, 'T2* must be positive');
            % Clean synthetic FID → ±20% tolerance
            tc.verifyGreaterThan(t2est, 0.80 * T2true, ...
                'T2* should be at least 80% of true value');    % AbsTol 相当 ±20%: 合成クリーンFID
            tc.verifyLessThan(t2est, 1.20 * T2true, ...
                'T2* should be at most 120% of true value');
        end

        function testSinglePeak_T2_50ms(tc)
            % T2* = 50 ms (short, wider line FWHM ≈ 6.4 Hz)
            T2true = 0.050;
            d = TestHelpers.makeSyntheticSpectrum('T2', T2true, 'freq_hz', 300, ...
                'sw', 8000, 'N', 2048);
            t2est = nmr.processing.estimateT2starFid(d);
            tc.verifyTrue(isfinite(t2est));
            tc.verifyGreaterThan(t2est, 0.80 * T2true);   % ±20% for clean FID
            tc.verifyLessThan(t2est, 1.20 * T2true);
        end

        function testSinglePeak_T2_500ms(tc)
            % T2* = 500 ms (long, narrow line ~0.64 Hz)
            % N=4096 で AQ=1s → 十分な減衰を観測できる
            T2true = 0.500;
            d = TestHelpers.makeSyntheticSpectrum('T2', T2true, 'freq_hz', 100, ...
                'sw', 4000, 'N', 4096);
            t2est = nmr.processing.estimateT2starFid(d);
            tc.verifyTrue(isfinite(t2est));
            % Long T2*: AQ=1s, fitting region may truncate → ±50% acceptable
            tc.verifyGreaterThan(t2est, 0.50 * T2true, ...
                'T2* long case: lower bound 50%');     % AQ制限で精度低下を許容
            tc.verifyLessThan(t2est, 2.00 * T2true, ...
                'T2* long case: upper bound 200%');
        end

        function testSinglePeak_T2_20ms(tc)
            % T2* = 20 ms (very short, very broad line ~16 Hz)
            % 高SW・多点でサンプリング
            T2true = 0.020;
            d = TestHelpers.makeSyntheticSpectrum('T2', T2true, 'freq_hz', 500, ...
                'sw', 10000, 'N', 2048);
            t2est = nmr.processing.estimateT2starFid(d);
            tc.verifyTrue(isfinite(t2est));
            tc.verifyGreaterThan(t2est, 0.70 * T2true);   % ±30%
            tc.verifyLessThan(t2est, 1.30 * T2true);
        end

        %% ── peakPpm オプション ──────────────────────────────────────

        function testPeakPpmOption_singlePeak(tc)
            % ユーザー指定の peakPpm で同等の結果が得られること
            T2true = 0.080;
            bf     = 400;
            freq   = 400;            % 1.0 ppm at 400 MHz
            peakPpm_correct = freq / bf;   % = 1.0 ppm (ref_ppm=0)
            d = TestHelpers.makeSyntheticSpectrum('T2', T2true, 'freq_hz', freq, 'bf', bf);

            t2_auto = nmr.processing.estimateT2starFid(d);
            t2_ppm  = nmr.processing.estimateT2starFid(d, 'peakPpm', peakPpm_correct);

            tc.verifyTrue(isfinite(t2_auto), 'auto-detect should work');
            tc.verifyTrue(isfinite(t2_ppm),  'peakPpm option should work');
            % Both methods should agree within 30% on a clean FID
            tc.verifyLessThan(abs(t2_auto - t2_ppm) / T2true, 0.30, ...
                'auto and peakPpm results should agree within 30%');   % ピーク指定 vs 自動検出の一致性
        end

        %% ── 多ピーク FID ────────────────────────────────────────────

        function testMultiPeak_dominantPeakRecovered(tc)
            % 支配的ピーク (振幅10倍) の T2* を正しく推定できること
            % 小ピークによるビート成分が abs(fid_demod) に混入するが
            % 支配的ピーク由来の指数包絡が主成分となる
            T2dominant = 0.100;
            T2minor    = 0.030;
            d = TestHelpers.makeSyntheticSpectrum( ...
                'freq_hz',   [200, 800], ...
                'T2',        [T2dominant, T2minor], ...
                'amplitude', [10.0, 1.0], ...
                'sw', 4000, 'N', 2048);
            t2est = nmr.processing.estimateT2starFid(d);
            tc.verifyTrue(isfinite(t2est));
            % 支配的ピーク T2* の ±50% 以内を期待 (ビート成分の影響を許容)
            tc.verifyGreaterThan(t2est, 0.50 * T2dominant, ...
                'dominant peak T2* lower bound');    % ビート成分混入を許容した緩い下限
            tc.verifyLessThan(t2est, 2.00 * T2dominant, ...
                'dominant peak T2* upper bound');
        end

        %% ── エッジケース ────────────────────────────────────────────

        function testZeroFID_returnsNaN(tc)
            % 全ゼロ FID → NaN を返すこと
            d = TestHelpers.makeSyntheticSpectrum();
            d.raw.fid(:) = 0;
            t2est = nmr.processing.estimateT2starFid(d);
            tc.verifyFalse(isfinite(t2est), 'Zero FID should return NaN');
        end

        function testTooFewPoints_returnsNaN(tc)
            % 点数が少なすぎる FID (N=8) → NaN を返すこと
            d = TestHelpers.makeSyntheticSpectrum('N', 8, 'T2', 0.1);
            t2est = nmr.processing.estimateT2starFid(d);
            tc.verifyFalse(isfinite(t2est), 'N=8 FID should return NaN (too few points)');
        end

        function testFIDLongerThanTime_noError(tc)
            % raw.time の長さが raw.fid と異なる場合も正常動作すること
            T2true = 0.1;
            d = TestHelpers.makeSyntheticSpectrum('T2', T2true);
            % raw.time を切り詰めて不整合を引き起こす
            d.raw.time = d.raw.time(1:end-10);
            t2est = nmr.processing.estimateT2starFid(d);
            % エラーなく結果が返ること (NaN or 有限値、いずれも許容)
            tc.verifyTrue(isscalar(t2est), 'should return a scalar without error');
        end

        function testNoiseFracOption(tc)
            % noiseFrac オプションが有効に機能すること
            T2true = 0.100;
            d = TestHelpers.makeSyntheticSpectrum('T2', T2true);
            t2_default  = nmr.processing.estimateT2starFid(d);
            t2_noiseFrac = nmr.processing.estimateT2starFid(d, 'noiseFrac', 0.2);
            % 両者ともに有限値を返し、大きく乖離しないこと
            tc.verifyTrue(isfinite(t2_default));
            tc.verifyTrue(isfinite(t2_noiseFrac));
            tc.verifyLessThan(abs(t2_default - t2_noiseFrac) / T2true, 0.30, ...
                'noiseFrac change should not drastically alter result');   % オプション堅牢性チェック
        end
    end
end
