classdef TestQuantify < matlab.unittest.TestCase
% TestQuantify - Unit tests for nmr.processing.quantify and validateQuant
%
% 既知の積分比からの純度計算と validateQuant の信号機ロジックを検証する。
% 合成データ: 2 ピーク (0.5 ppm / 2.5 ppm) を使い積分 → 定量。
%
% 純度計算の検証は「恒等ケース」を用いる:
%   ref と target が同一物質 (M, m, nH 同じ, purity=1.0) の場合
%   P_x = (I_x / I_std) × 1 × 1 × 1 × 1.0 = I_x / I_std = ~1.0 (同幅ピーク)

    properties
        NmrDataTwo  % 2 ピーク合成 nmrData (FFT 済み)
    end

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
        end

        function buildTwoPeakData(testCase)
            sw   = 4000;
            N    = 4096;
            bf   = 400;
            T2   = 0.05;

            dt = 1 / sw;
            t  = (0:N-1)' * dt;

            % 2 本のピーク: 0.5 ppm(200 Hz) と 2.5 ppm(1000 Hz)
            % 振幅を 1:2 にする (intensity ratio = 2)
            fid = 1.0 * exp(2*pi*1i * 200  .* t) .* exp(-t ./ T2) + ...
                  2.0 * exp(2*pi*1i * 1000 .* t) .* exp(-t ./ T2);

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

            d = nmr.processing.doFFT(d);
            d = nmr.processing.autoPhase(d);

            % 2 領域を積分: idx1=peak@0.5ppm, idx2=peak@2.5ppm
            d = nmr.processing.integrate(d, [0.3 0.7; 2.3 2.7], ...
                                          'nH', [1, 1], ...
                                          'label', {'ref_peak', 'tgt_peak'});

            testCase.NmrDataTwo = d;
        end
    end

    % ==============================================================
    %  quantify — 恒等ケース
    % ==============================================================
    methods (Test)
        function testQuantify_identityCase(testCase)
            % ref=peak1, target=peak1 (同じ) → purity = ref.purity = 1.0
            ref.name       = 'RefPeak';
            ref.region_idx = 1;
            ref.nH         = 1;
            ref.mw         = 100.0;
            ref.purity     = 1.0;
            ref.mass_mg    = 10.0;

            tgt.name       = 'TgtPeak';
            tgt.region_idx = 1;  % 同じ領域
            tgt.nH         = 1;
            tgt.mw         = 100.0;
            tgt.mass_mg    = 10.0;

            d = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt);
            testCase.verifyEqual(d.quant.results(1).purity, 1.0, 'AbsTol', 1e-10);
        end

        function testQuantify_integralRatioCorrect(testCase)
            % peak2 は peak1 の 2 倍振幅 → integral_ratio ≈ 2
            ref.name       = 'Peak1';
            ref.region_idx = 1;
            ref.nH         = 1;
            ref.mw         = 100.0;
            ref.purity     = 1.0;
            ref.mass_mg    = 10.0;

            tgt.name       = 'Peak2';
            tgt.region_idx = 2;
            tgt.nH         = 1;
            tgt.mw         = 100.0;
            tgt.mass_mg    = 10.0;

            d = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt);
            % 振幅比 2:1 → 積分比 ≈ 2.0 (FID 打ち切り効果を含め RelTol 10%)
            testCase.verifyEqual(d.quant.results(1).integral_ratio, 2.0, 'RelTol', 0.10);
        end

        function testQuantify_purityScaledByNH(testCase)
            % nH を 2 倍にすると purity が半分
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgt1.name='T1'; tgt1.region_idx=1; tgt1.nH=1; tgt1.mw=100; tgt1.mass_mg=10;
            tgt2.name='T2'; tgt2.region_idx=1; tgt2.nH=2; tgt2.mw=100; tgt2.mass_mg=10;

            d1 = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt1);
            d2 = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt2);

            testCase.verifyEqual(d1.quant.results(1).purity, ...
                                 d2.quant.results(1).purity * 2, 'AbsTol', 1e-10);
        end

        function testQuantify_purityPctIsTimesHundred(testCase)
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=0.99; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            d = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt);
            testCase.verifyEqual(d.quant.results(1).purity_pct, ...
                                 d.quant.results(1).purity * 100, 'AbsTol', 1e-10);
        end

        function testQuantify_multipleTargets(testCase)
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgts(1).name='T1'; tgts(1).region_idx=1; tgts(1).nH=1; tgts(1).mw=100; tgts(1).mass_mg=10;
            tgts(2).name='T2'; tgts(2).region_idx=2; tgts(2).nH=1; tgts(2).mw=100; tgts(2).mass_mg=10;
            d = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgts);
            testCase.verifyEqual(numel(d.quant.results), 2);
        end

        function testQuantify_referenceStored(testCase)
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            d = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt);
            testCase.verifyEqual(d.quant.reference.name, 'R');
        end

        function testQuantify_methodIsInternalStandard(testCase)
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            d = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt);
            testCase.verifyEqual(d.quant.method, 'internal_standard');
        end

        function testQuantify_historyUpdated(testCase)
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            d = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt);
            ops = {d.proc.history.operation};
            testCase.verifyTrue(any(strcmp(ops, 'quantify')));
        end
    end

    % ==============================================================
    %  quantify — エラーケース
    % ==============================================================
    methods (Test)
        function testQuantify_noRegionsError(testCase)
            % integrate 未実行時にエラー
            raw = testCase.NmrDataTwo;
            raw.quant = struct();
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            testCase.verifyError(@() nmr.processing.quantify(raw, ref, tgt), ...
                                 'nmr:processing:quantify:noRegions');
        end

        function testQuantify_invalidRefPurity(testCase)
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.5; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            testCase.verifyError(@() nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt), ...
                                 'nmr:processing:quantify:invalidPurity');
        end

        function testQuantify_outOfRangeRefIdx(testCase)
            ref.name='R'; ref.region_idx=99; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            testCase.verifyError(@() nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt), ...
                                 'nmr:processing:quantify:invalidRefIdx');
        end

        function testQuantify_missingRefField(testCase)
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100;  % purity なし
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            testCase.verifyError(@() nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt), ...
                                 'nmr:processing:quantify:missingRefField');
        end
    end

    % ==============================================================
    %  validateQuant — ステータスロジック
    % ==============================================================
    methods (Test)
        function testValidateQuant_safeStatus(testCase)
            % d1 >= 7*T1 かつ S/N >= 200 → safe
            d = nmr.processing.validateQuant(testCase.NmrDataTwo, ...
                                             'd1', 7.0, 't1max', 0.9, 'snr', 250);
            testCase.verifyEqual(d.quant.validation.status, 'safe');
        end

        function testValidateQuant_warningD1(testCase)
            % 5*T1 <= d1 < 7*T1 → warning
            d = nmr.processing.validateQuant(testCase.NmrDataTwo, ...
                                             'd1', 5.0, 't1max', 0.9, 'snr', 250);
            testCase.verifyEqual(d.quant.validation.status, 'warning');
        end

        function testValidateQuant_criticalD1(testCase)
            % d1 < 5*T1 → critical
            d = nmr.processing.validateQuant(testCase.NmrDataTwo, ...
                                             'd1', 2.0, 't1max', 0.9, 'snr', 250);
            testCase.verifyEqual(d.quant.validation.status, 'critical');
        end

        function testValidateQuant_warningSNR(testCase)
            % S/N < 200 → warning (d1 は safe でも昇格)
            d = nmr.processing.validateQuant(testCase.NmrDataTwo, ...
                                             'd1', 7.0, 't1max', 0.9, 'snr', 100);
            testCase.verifyNotEqual(d.quant.validation.status, 'safe');
        end

        function testValidateQuant_criticalSNR(testCase)
            % S/N < 50 → critical
            d = nmr.processing.validateQuant(testCase.NmrDataTwo, ...
                                             'd1', 7.0, 't1max', 0.9, 'snr', 30);
            testCase.verifyEqual(d.quant.validation.status, 'critical');
        end

        function testValidateQuant_uncheckedNanD1(testCase)
            % d1 も t1max も不明 → unchecked
            d = nmr.processing.validateQuant(testCase.NmrDataTwo, 'snr', NaN);
            testCase.verifyEqual(d.quant.validation.status, 'unchecked');
        end

        function testValidateQuant_messagesNonEmpty(testCase)
            % メッセージが 1 件以上生成される
            d = nmr.processing.validateQuant(testCase.NmrDataTwo, ...
                                             'd1', 7.0, 't1max', 0.9, 'snr', 250);
            testCase.verifyGreaterThan(numel(d.quant.validation.messages), 0);
        end

        function testValidateQuant_criticalMsgContainsT1Label_S09P2O1(testCase)
            % S09-P2-01 回帰テスト: d1 < 5*T1 の CRITICAL メッセージに
            % 'T1 = x.xx s' 書式が含まれることを確認する。
            % 修正前: sprintf('d1 = %.2f s (%.2f s)', d1, t1) → T1ラベルなし
            % 修正後: sprintf('d1 = %.2f s < 5xT1 (T1 = %.2f s): ...', d1, t1)
            %
            % S-09 実パラメータ: d1=1.5 s, T1max=0.8 s → 1.5 < 5*0.8=4.0 → CRITICAL
            d = nmr.processing.validateQuant(testCase.NmrDataTwo, ...
                                             'd1', 1.5, 't1max', 0.8, 'snr', 250);
            testCase.verifyEqual(d.quant.validation.status, 'critical', ...
                'S-09: d1=1.5s < 5*T1(0.8s)=4.0s must yield CRITICAL status');
            msgs = strjoin(d.quant.validation.messages, ' ');
            testCase.verifyTrue(contains(msgs, 'T1 ='), ...
                'CRITICAL d1 message must contain "T1 =" label (S09-P2-01 regression)');
            testCase.verifyTrue(contains(msgs, '1.50'), ...
                'CRITICAL message must display d1=1.50 s');
            testCase.verifyTrue(contains(msgs, '0.80'), ...
                'CRITICAL message must display T1=0.80 s');
        end

        function testValidateQuant_storedParams(testCase)
            % 入力パラメータが validation に保存される
            d = nmr.processing.validateQuant(testCase.NmrDataTwo, ...
                                             'd1', 5.5, 't1max', 1.0, 'snr', 180);
            testCase.verifyEqual(d.quant.validation.d1,    5.5, 'AbsTol', 1e-10);
            testCase.verifyEqual(d.quant.validation.t1max, 1.0, 'AbsTol', 1e-10);
            testCase.verifyEqual(d.quant.validation.snr,   180, 'AbsTol', 1e-10);
        end

        function testValidateQuant_criticalOverridesWarning(testCase)
            % critical + warning → critical が勝つ
            d = nmr.processing.validateQuant(testCase.NmrDataTwo, ...
                                             'd1', 1.0, 't1max', 1.0, 'snr', 100);
            testCase.verifyEqual(d.quant.validation.status, 'critical');
        end

        function testValidateQuant_brukerD1FromOrigHeaderD2(testCase)
            % Bruker orig_header.D(2) = D[1] = d1 が自動取得される (D-3 Phase 0 バグ修正検証)
            % D[0]=D(1) は d0 (≈3µs), D[1]=D(2) が繰り返し待ち時間 d1
            d = testCase.NmrDataTwo;
            d.info.orig_header = struct();
            D = zeros(1, 32);
            D(1) = 3e-6;   % D[0] = d0 (≈3µs, d1 ではない)
            D(2) = 7.0;    % D[1] = d1 = 7.0 s
            d.info.orig_header.D = D;
            result = nmr.processing.validateQuant(d, 't1max', 0.9, 'snr', 250);
            % d1 = 7.0 s, T1 = 0.9 s → ratio = 7.78 >= 7 → safe
            testCase.verifyEqual(result.quant.validation.d1, 7.0, 'AbsTol', 1e-10);
            testCase.verifyEqual(result.quant.validation.status, 'safe');
        end

        function testValidateQuant_brukerD1NotD0(testCase)
            % D(1) = D[0] (≈3µs) を d1 と誤認しないことを確認 (D-3 Phase 0 回帰)
            % D[1]=D(2) が存在しない 1 要素配列では unchecked になる
            d = testCase.NmrDataTwo;
            d.info.orig_header = struct();
            d.info.orig_header.D = 3e-6;  % 要素数 1: D(2) にアクセス不可 → d1 取得不可
            result = nmr.processing.validateQuant(d, 'snr', 250);
            % d1 が取得できないので unchecked
            testCase.verifyEqual(result.quant.validation.status, 'unchecked');
        end

        function testValidateQuant_varianD1FromOrigHeader(testCase)
            % Varian orig_header.d1 が自動取得される
            d = testCase.NmrDataTwo;
            d.info.orig_header = struct();
            d.info.orig_header.d1 = 5.5;  % s
            result = nmr.processing.validateQuant(d, 't1max', 0.9, 'snr', 250);
            % d1 = 5.5 s, T1 = 0.9 s → ratio = 6.1 → 5*T1 <= d1 < 7*T1 → warning
            testCase.verifyEqual(result.quant.validation.d1, 5.5, 'AbsTol', 1e-10);
            testCase.verifyEqual(result.quant.validation.status, 'warning');
        end

        % --- D-3 Phase 1: パルス角チェックテスト ---

        function testValidateQuant_flipAngleSafe(testCase)
            % params.flip_angle = 90° → safe (Varian フリップ角チェック)
            d = testCase.NmrDataTwo;
            d.params.flip_angle = 90.0;
            result = nmr.processing.validateQuant(d, 'd1', 7.0, 't1max', 0.9, 'snr', 250);
            testCase.verifyEqual(result.quant.validation.flip_angle, 90.0, 'AbsTol', 1e-10);
            % safe チェックが含まれていること（チェック全体が safe であること）
            testCase.verifyEqual(result.quant.validation.status, 'safe');
        end

        function testValidateQuant_flipAngleOutOfRange(testCase)
            % params.flip_angle = 80° → warning (85° 未満)
            d = testCase.NmrDataTwo;
            d.params.flip_angle = 80.0;
            result = nmr.processing.validateQuant(d, 'd1', 7.0, 't1max', 0.9, 'snr', 250);
            testCase.verifyEqual(result.quant.validation.status, 'warning');
            % メッセージにフリップ角が含まれること
            msgs = strjoin(result.quant.validation.messages, ' ');
            testCase.verifyTrue(contains(msgs, '80.0'));
        end

        function testValidateQuant_pwHeuristicSafe(testCase)
            % params.pw = 10 µs, flip_angle なし → Bruker heuristic で safe
            d = testCase.NmrDataTwo;
            d.params.pw = 10.0;  % µs 合理範囲内
            result = nmr.processing.validateQuant(d, 'd1', 7.0, 't1max', 0.9, 'snr', 250);
            testCase.verifyEqual(result.quant.validation.pw, 10.0, 'AbsTol', 1e-10);
            testCase.verifyEqual(result.quant.validation.status, 'safe');
        end

        function testValidateQuant_pwHeuristicWarning(testCase)
            % params.pw = 50 µs → 30 µs 超過で warning
            d = testCase.NmrDataTwo;
            d.params.pw = 50.0;  % µs 範囲外
            result = nmr.processing.validateQuant(d, 'd1', 7.0, 't1max', 0.9, 'snr', 250);
            testCase.verifyEqual(result.quant.validation.status, 'warning');
        end

        function testValidateQuant_noPulseParams_doesNotAffectStatus(testCase)
            % flip_angle も pw もない (JEOL 等) → パルスチェックはステータスに影響しない
            d = testCase.NmrDataTwo;
            % params に flip_angle/pw なし、d1/t1max/snr が safe → 総合 safe
            result = nmr.processing.validateQuant(d, 'd1', 7.0, 't1max', 0.9, 'snr', 250);
            % パルス取得不可はステータスから除外されるので safe になる
            testCase.verifyEqual(result.quant.validation.status, 'safe');
            % ただしメッセージには「取得できなかった」旨が含まれる
            msgs = strjoin(result.quant.validation.messages, ' ');
            testCase.verifyTrue(contains(msgs, '不明') || contains(msgs, 'unchecked'));
        end

        function testValidateQuant_pulseParamsStoredInValidation(testCase)
            % flip_angle・pw が quant.validation に記録されること
            d = testCase.NmrDataTwo;
            d.params.flip_angle = 91.5;
            d.params.pw = 12.0;
            result = nmr.processing.validateQuant(d, 'd1', 7.0, 't1max', 0.9, 'snr', 250);
            testCase.verifyEqual(result.quant.validation.flip_angle, 91.5, 'AbsTol', 1e-10);
            testCase.verifyEqual(result.quant.validation.pw, 12.0, 'AbsTol', 1e-10);
        end

        function testValidateQuant_flipAnglePrecedesOver_pw(testCase)
            % flip_angle と pw が両方ある場合は flip_angle チェックが優先される
            d = testCase.NmrDataTwo;
            d.params.flip_angle = 90.0;   % safe
            d.params.pw = 50.0;           % warning (heuristic) のはずだが flip_angle が優先
            result = nmr.processing.validateQuant(d, 'd1', 7.0, 't1max', 0.9, 'snr', 250);
            % flip_angle=90° が safe → pw の heuristic は実行されない
            testCase.verifyEqual(result.quant.validation.status, 'safe');
        end

        % --- D-3 Phase 1: NOE/デカップリング警告テスト ---

        function testValidateQuant_13C_deptWarn(testCase)
            % 13C + dept シーケンス → NOE 非一様 warning
            d = testCase.NmrDataTwo;
            d.params.nucleus = '13C';
            d.info.experiment = 'dept135';
            d.params.flip_angle = 90.0;
            result = nmr.processing.validateQuant(d, 'd1', 7.0, 't1max', 0.9, 'snr', 250);
            testCase.verifyEqual(result.quant.validation.status, 'warning');
            msgs = strjoin(result.quant.validation.messages, ' ');
            testCase.verifyTrue(contains(msgs, 'NOE') || contains(msgs, 'dept'));
        end

        function testValidateQuant_13C_zgNoWarn(testCase)
            % 13C + zg (NOE 抑制) → NOE 警告なし
            d = testCase.NmrDataTwo;
            d.params.nucleus = '13C';
            d.info.experiment = 'zgig';
            d.params.flip_angle = 90.0;
            result = nmr.processing.validateQuant(d, 'd1', 7.0, 't1max', 0.9, 'snr', 250);
            % NOE 非一様ではないので warning にならない
            msgs = strjoin(result.quant.validation.messages, ' ');
            testCase.verifyFalse(contains(msgs, 'NOE非一様') || contains(msgs, 'dept'));
        end

        function testValidateQuant_1H_deptNoWarn(testCase)
            % 1H + dept → 13C ではないので NOE 警告なし
            d = testCase.NmrDataTwo;
            d.params.nucleus = '1H';
            d.info.experiment = 'dept135';
            d.params.flip_angle = 90.0;
            result = nmr.processing.validateQuant(d, 'd1', 7.0, 't1max', 0.9, 'snr', 250);
            msgs = strjoin(result.quant.validation.messages, ' ');
            testCase.verifyFalse(contains(msgs, 'NOE') && contains(msgs, 'dept'));
        end

        % --- D-3 Phase 1: params.d1 自動取得（パーサー拡張後の検証）---

        function testValidateQuant_d1FromParamsDirect(testCase)
            % params.d1 が直接格納されている場合（Bruker/Varian パーサー拡張後）
            d = testCase.NmrDataTwo;
            d.params.d1 = 6.0;  % s (loadBruker/loadVarian が格納)
            d.params.flip_angle = 90.0;
            result = nmr.processing.validateQuant(d, 't1max', 0.9, 'snr', 250);
            testCase.verifyEqual(result.quant.validation.d1, 6.0, 'AbsTol', 1e-10);
            % 6.0 / 0.9 = 6.67 → 5*T1 <= d1 < 7*T1 → warning
            testCase.verifyEqual(result.quant.validation.status, 'warning');
        end
    end

    % ==============================================================
    %  validateQuant — D-3 Phase 2: 繰り返し積分 RSD チェック
    % ==============================================================
    methods (Test)
        function testValidateQuant_rsd_notProvided(testCase)
            % Integrals 未指定 → RSD チェックなし、ステータスに影響しない
            d = nmr.processing.validateQuant(testCase.NmrDataTwo, ...
                                             'd1', 7.0, 't1max', 0.9, 'snr', 250);
            % integrals_rsd は空
            testCase.verifyEmpty(d.quant.validation.integrals_rsd);
            % Integrals 未指定でも safe は維持される
            testCase.verifyEqual(d.quant.validation.status, 'safe');
        end

        function testValidateQuant_rsd_safe(testCase)
            % RSD < 1% → safe  (±0.2% 変動)
            intMat = [1.000 2.000; 1.002 2.002; 0.998 1.998];  % RSD ≈ 0.2%
            d = nmr.processing.validateQuant(testCase.NmrDataTwo, ...
                                             'd1', 7.0, 't1max', 0.9, 'snr', 250, ...
                                             'Integrals', intMat);
            testCase.verifyEqual(d.quant.validation.status, 'safe');
            testCase.verifyEqual(numel(d.quant.validation.integrals_rsd), 2);
            testCase.verifyLessThan(max(d.quant.validation.integrals_rsd), 1.0);
        end

        function testValidateQuant_rsd_warning(testCase)
            % 1% <= max RSD < 5% → warning
            intMat = [1.00 2.00; 1.03 2.01; 0.97 1.99];  % RSD ≈ 3%
            d = nmr.processing.validateQuant(testCase.NmrDataTwo, ...
                                             'd1', 7.0, 't1max', 0.9, 'snr', 250, ...
                                             'Integrals', intMat);
            testCase.verifyEqual(d.quant.validation.status, 'warning');
        end

        function testValidateQuant_rsd_critical(testCase)
            % max RSD >= 5% → critical
            intMat = [1.00 2.00; 1.10 2.01; 0.90 1.99];  % RSD ≈ 10%
            d = nmr.processing.validateQuant(testCase.NmrDataTwo, ...
                                             'd1', 7.0, 't1max', 0.9, 'snr', 250, ...
                                             'Integrals', intMat);
            testCase.verifyEqual(d.quant.validation.status, 'critical');
        end

        function testValidateQuant_rsd_singleRow(testCase)
            % n = 1 → RSD チェック不可 (unchecked)
            intMat = [1.00 2.00];  % 1行
            d = nmr.processing.validateQuant(testCase.NmrDataTwo, ...
                                             'd1', 7.0, 't1max', 0.9, 'snr', 250, ...
                                             'Integrals', intMat);
            % n < 2 なので RSD チェックはステータスに影響しない → safe のまま
            testCase.verifyEqual(d.quant.validation.status, 'safe');
        end

        function testValidateQuant_rsd_storedCorrectly(testCase)
            % integrals_rsd が各領域の RSD (%) として格納される
            intMat = [1.00 2.00; 1.005 2.005; 0.995 1.995];
            d = nmr.processing.validateQuant(testCase.NmrDataTwo, ...
                                             'd1', 7.0, 't1max', 0.9, 'snr', 250, ...
                                             'Integrals', intMat);
            rsd = d.quant.validation.integrals_rsd;
            testCase.verifyEqual(numel(rsd), 2);
            % std([1.00, 1.005, 0.995]) / mean = 0.005/1.000 * 100 = 0.5%
            testCase.verifyEqual(rsd(1), std(intMat(:,1)) / mean(intMat(:,1)) * 100, 'AbsTol', 1e-10);
            testCase.verifyEqual(rsd(2), std(intMat(:,2)) / mean(intMat(:,2)) * 100, 'AbsTol', 1e-10);
        end

        function testValidateQuant_rsd_overridesOtherStatus(testCase)
            % d1/snr が safe でも RSD critical → 総合は critical
            intMat = [1.00; 1.20; 0.80];  % 1 領域, RSD ≈ 20%
            d = nmr.processing.validateQuant(testCase.NmrDataTwo, ...
                                             'd1', 7.0, 't1max', 0.9, 'snr', 250, ...
                                             'Integrals', intMat);
            testCase.verifyEqual(d.quant.validation.status, 'critical');
        end
    end

    % ==============================================================
    %  validateQuant — D-3 Phase 2: 温度チェック
    % ==============================================================
    methods (Test)
        function testValidateQuant_temp_inRange(testCase)
            % 298 K (室温) → safe
            d = nmr.processing.validateQuant(testCase.NmrDataTwo, ...
                                             'd1', 7.0, 't1max', 0.9, 'snr', 250, ...
                                             'temp', 298.0);
            testCase.verifyEqual(d.quant.validation.status, 'safe');
            testCase.verifyEqual(d.quant.validation.temp, 298.0, 'AbsTol', 1e-10);
        end

        function testValidateQuant_temp_lowBoundary(testCase)
            % 200 K (下限) → safe
            d = nmr.processing.validateQuant(testCase.NmrDataTwo, ...
                                             'd1', 7.0, 't1max', 0.9, 'snr', 250, ...
                                             'temp', 200.0);
            testCase.verifyEqual(d.quant.validation.status, 'safe');
        end

        function testValidateQuant_temp_highBoundary(testCase)
            % 360 K (上限) → safe
            d = nmr.processing.validateQuant(testCase.NmrDataTwo, ...
                                             'd1', 7.0, 't1max', 0.9, 'snr', 250, ...
                                             'temp', 360.0);
            testCase.verifyEqual(d.quant.validation.status, 'safe');
        end

        function testValidateQuant_temp_tooLow(testCase)
            % 150 K → warning
            d = nmr.processing.validateQuant(testCase.NmrDataTwo, ...
                                             'd1', 7.0, 't1max', 0.9, 'snr', 250, ...
                                             'temp', 150.0);
            testCase.verifyEqual(d.quant.validation.status, 'warning');
            msgs = strjoin(d.quant.validation.messages, ' ');
            testCase.verifyTrue(contains(msgs, '150.0'));
        end

        function testValidateQuant_temp_tooHigh(testCase)
            % 400 K → warning
            d = nmr.processing.validateQuant(testCase.NmrDataTwo, ...
                                             'd1', 7.0, 't1max', 0.9, 'snr', 250, ...
                                             'temp', 400.0);
            testCase.verifyEqual(d.quant.validation.status, 'warning');
        end

        function testValidateQuant_temp_notAvailable(testCase)
            % temp 未指定、params.temp なし → unchecked (ステータスに影響しない)
            d = testCase.NmrDataTwo;
            % params に temp なし (合成データはデフォルト)
            result = nmr.processing.validateQuant(d, 'd1', 7.0, 't1max', 0.9, 'snr', 250);
            testCase.verifyEqual(result.quant.validation.status, 'safe');
            testCase.verifyTrue(isnan(result.quant.validation.temp));
        end

        function testValidateQuant_temp_autoFromParams(testCase)
            % params.temp が設定されていれば自動取得される (Bruker TE / Varian temp)
            d = testCase.NmrDataTwo;
            d.params.temp = 310.0;  % K
            result = nmr.processing.validateQuant(d, 'd1', 7.0, 't1max', 0.9, 'snr', 250);
            testCase.verifyEqual(result.quant.validation.temp, 310.0, 'AbsTol', 1e-10);
            testCase.verifyEqual(result.quant.validation.status, 'safe');
        end

        function testValidateQuant_temp_argOverridesParams(testCase)
            % 引数 'temp' は params.temp より優先される
            d = testCase.NmrDataTwo;
            d.params.temp = 310.0;  % K (合理範囲内)
            % 引数で 400 K (範囲外) を渡す → warning
            result = nmr.processing.validateQuant(d, 'd1', 7.0, 't1max', 0.9, 'snr', 250, ...
                                                  'temp', 400.0);
            testCase.verifyEqual(result.quant.validation.temp, 400.0, 'AbsTol', 1e-10);
            testCase.verifyEqual(result.quant.validation.status, 'warning');
        end
    end

    % ==============================================================
    %  quantify — D-1: 測定不確かさの伝播 (GUM 2008)
    % ==============================================================
    methods (Test)
        function testUncertainty_fieldExists(testCase)
            % uncertainty 構造体が results に存在すること
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            d = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt);
            testCase.verifyTrue(isfield(d.quant.results(1), 'uncertainty'));
        end

        function testUncertainty_requiredSubfields(testCase)
            % u_c, u_c_rel, U, U_rel, k, contributions が存在すること
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            d = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt);
            unc = d.quant.results(1).uncertainty;
            testCase.verifyTrue(isfield(unc, 'u_c'));
            testCase.verifyTrue(isfield(unc, 'u_c_rel'));
            testCase.verifyTrue(isfield(unc, 'U'));
            testCase.verifyTrue(isfield(unc, 'U_rel'));
            testCase.verifyTrue(isfield(unc, 'k'));
        end

        function testUncertainty_contributions_subfields(testCase)
            % contributions に 7 成分すべてが存在すること
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            d = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt);
            ct = d.quant.results(1).uncertainty.contributions;
            testCase.verifyTrue(isfield(ct, 'u_I_x_rel'));
            testCase.verifyTrue(isfield(ct, 'u_I_ref_rel'));
            testCase.verifyTrue(isfield(ct, 'u_m_x_rel'));
            testCase.verifyTrue(isfield(ct, 'u_m_ref_rel'));
            testCase.verifyTrue(isfield(ct, 'u_mw_x_rel'));
            testCase.verifyTrue(isfield(ct, 'u_mw_ref_rel'));
            testCase.verifyTrue(isfield(ct, 'u_purity_ref_rel'));
        end

        function testUncertainty_U_equals_k_times_uc(testCase)
            % U = k × u_c が成立すること
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            d = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt, 'k_coverage', 2.0);
            unc = d.quant.results(1).uncertainty;
            testCase.verifyEqual(unc.U, unc.k * unc.u_c, 'AbsTol', 1e-14);
        end

        function testUncertainty_k_override(testCase)
            % k_coverage=3 を指定すると U = 3×u_c になること
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            d = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt, 'k_coverage', 3.0);
            unc = d.quant.results(1).uncertainty;
            testCase.verifyEqual(unc.k, 3.0, 'AbsTol', 1e-14);
            testCase.verifyEqual(unc.U, 3.0 * unc.u_c, 'AbsTol', 1e-14);
        end

        function testUncertainty_numericalFormula(testCase)
            % 既知入力で GUM 伝播式の数値を直接検証
            % ref=tgt (恒等ケース): purity=1, mass=10mg, mw=100
            % u_mass_mg=0.1, u_integral_rel=0.01, u_mw=0, u_purity_ref=0.001
            % u_rel_I_x = u_rel_I_ref = 0.01
            % u_rel_m_x = u_rel_m_ref = 0.1/10 = 0.01
            % u_rel_P_ref = 0.001/1.0 = 0.001
            % u_c_rel = sqrt(4*0.01^2 + 0.001^2) = sqrt(0.000401)
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            d = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt, ...
                'u_mass_mg', 0.1, 'u_integral_rel', 0.01, 'u_purity_ref', 0.001, ...
                'u_mw_ref_rel', 0.0, 'u_mw_x_rel', 0.0, 'k_coverage', 2.0);
            unc = d.quant.results(1).uncertainty;
            expected_u_c_rel = sqrt(4 * 0.01^2 + 0.001^2);  % ≈ 0.020025
            expected_u_c     = d.quant.results(1).purity * expected_u_c_rel;
            expected_U       = 2.0 * expected_u_c;
            testCase.verifyEqual(unc.u_c_rel, expected_u_c_rel * 100, 'AbsTol', 1e-10);
            testCase.verifyEqual(unc.u_c,     expected_u_c,           'AbsTol', 1e-10);
            testCase.verifyEqual(unc.U,       expected_U,             'AbsTol', 1e-10);
        end

        function testUncertainty_snrBasedIntegral(testCase)
            % proc.snr = 200 のとき積分相対不確かさ = 1/200 = 0.005 で計算されること
            d = testCase.NmrDataTwo;
            d.proc.snr = 200.0;
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            d = nmr.processing.quantify(d, ref, tgt, ...
                'u_mass_mg', 0.1, 'u_purity_ref', 0.001, ...
                'u_mw_ref_rel', 0.0, 'u_mw_x_rel', 0.0, 'k_coverage', 2.0);
            unc = d.quant.results(1).uncertainty;
            % u_int = 1/200 = 0.005
            % u_c_rel = sqrt(2*0.005^2 + 2*0.01^2 + 0.001^2)
            %         = sqrt(0.000050 + 0.000200 + 0.000001) = sqrt(0.000251)
            u_int = 1/200;
            expected_u_c_rel = sqrt(2*u_int^2 + 2*(0.1/10)^2 + (0.001/1.0)^2);
            testCase.verifyEqual(unc.u_c_rel, expected_u_c_rel * 100, 'AbsTol', 1e-10);
        end

        function testUncertainty_defaultIntegral_noSNR(testCase)
            % proc.snr が未設定のとき積分不確かさ = デフォルト 2% = 0.02
            % NmrDataTwo は autoPhase/doFFT 後でも proc.snr を持たない合成データ
            d = testCase.NmrDataTwo;
            testCase.assumeFalse(isfield(d.proc, 'snr') && ~isnan(d.proc.snr), ...
                'NmrDataTwo に proc.snr が存在します — 合成データ構築を確認してください');
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            d = nmr.processing.quantify(d, ref, tgt, ...
                'u_purity_ref', 0.001, 'u_mw_ref_rel', 0.0, 'u_mw_x_rel', 0.0);
            unc = d.quant.results(1).uncertainty;
            ct = unc.contributions;
            % u_integral_rel = 0.02 → u_I_x_rel = 2.0 (%)
            testCase.verifyEqual(ct.u_I_x_rel, 2.0, 'AbsTol', 1e-10);
        end

        function testUncertainty_uIntegralOverride(testCase)
            % u_integral_rel を明示指定すると SNR より優先されること
            d = testCase.NmrDataTwo;
            d.proc.snr = 200.0;  % 1/200 = 0.5% になるはずだが
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            d = nmr.processing.quantify(d, ref, tgt, 'u_integral_rel', 0.03);  % 3% 強制指定
            unc = d.quant.results(1).uncertainty;
            ct = unc.contributions;
            testCase.verifyEqual(ct.u_I_x_rel, 3.0, 'AbsTol', 1e-10);  % 3% が使われた
        end

        function testUncertainty_uMassRefMgOverride(testCase)
            % u_mass_ref_mg を個別設定すると u_m_ref_rel に反映されること
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            d = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt, ...
                'u_mass_mg', 0.1, 'u_mass_ref_mg', 0.2, 'u_integral_rel', 0.0, ...
                'u_purity_ref', 0.0, 'u_mw_ref_rel', 0.0, 'u_mw_x_rel', 0.0);
            ct = d.quant.results(1).uncertainty.contributions;
            % u_mass_ref_mg=0.2, ref.mass=10 → u_m_ref_rel = 0.2/10 = 2.0%
            % u_mass_mg=0.1, tgt.mass=10 → u_m_x_rel = 0.1/10 = 1.0%
            testCase.verifyEqual(ct.u_m_ref_rel, 2.0, 'AbsTol', 1e-10);
            testCase.verifyEqual(ct.u_m_x_rel,   1.0, 'AbsTol', 1e-10);
        end

        function testUncertainty_mwContributions(testCase)
            % u_mw_ref_rel=0.005, u_mw_x_rel=0.003 が contributions に正しく反映される
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            d = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt, ...
                'u_mw_ref_rel', 0.005, 'u_mw_x_rel', 0.003, 'u_integral_rel', 0.0, ...
                'u_mass_mg', 0.0, 'u_purity_ref', 0.0);
            ct = d.quant.results(1).uncertainty.contributions;
            testCase.verifyEqual(ct.u_mw_ref_rel, 0.5, 'AbsTol', 1e-10);  % 0.005 × 100
            testCase.verifyEqual(ct.u_mw_x_rel,   0.3, 'AbsTol', 1e-10);  % 0.003 × 100
        end

        function testUncertainty_purityRefContribution(testCase)
            % u_purity_ref 指定値が u_purity_ref_rel (%) として格納される
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            d = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt, ...
                'u_purity_ref', 0.002, 'u_integral_rel', 0.0, ...
                'u_mass_mg', 0.0, 'u_mw_ref_rel', 0.0, 'u_mw_x_rel', 0.0);
            ct = d.quant.results(1).uncertainty.contributions;
            % u_rel_P_ref = 0.002/1.0 = 0.002 → 0.2%
            testCase.verifyEqual(ct.u_purity_ref_rel, 0.2, 'AbsTol', 1e-10);
        end

        function testUncertainty_defaultPurityRef(testCase)
            % u_purity_ref 未指定時は reference.purity × 0.001 が使用される
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=0.999; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            d = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt, ...
                'u_integral_rel', 0.0, 'u_mass_mg', 0.0, ...
                'u_mw_ref_rel', 0.0, 'u_mw_x_rel', 0.0);
            ct = d.quant.results(1).uncertainty.contributions;
            % auto: 0.999 × 0.001 = 0.000999; u_rel_P = 0.000999/0.999 = 0.001 → 0.1%
            testCase.verifyEqual(ct.u_purity_ref_rel, 0.1, 'AbsTol', 1e-10);
        end

        function testUncertainty_zeroInputsGiveZeroUncertainty(testCase)
            % 全不確かさ源を 0 にすると u_c = 0 になること
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            d = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt, ...
                'u_mass_mg', 0.0, 'u_purity_ref', 0.0, 'u_integral_rel', 0.0, ...
                'u_mw_ref_rel', 0.0, 'u_mw_x_rel', 0.0);
            unc = d.quant.results(1).uncertainty;
            testCase.verifyEqual(unc.u_c,   0.0, 'AbsTol', 1e-14);
            testCase.verifyEqual(unc.U,     0.0, 'AbsTol', 1e-14);
        end

        function testUncertainty_multipleTargetsEachHasUncertainty(testCase)
            % 複数ターゲット全員に uncertainty が付与されること
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgts(1).name='T1'; tgts(1).region_idx=1; tgts(1).nH=1; tgts(1).mw=100; tgts(1).mass_mg=10;
            tgts(2).name='T2'; tgts(2).region_idx=2; tgts(2).nH=2; tgts(2).mw=200; tgts(2).mass_mg=5;
            d = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgts);
            testCase.verifyTrue(isfield(d.quant.results(1), 'uncertainty'));
            testCase.verifyTrue(isfield(d.quant.results(2), 'uncertainty'));
        end

        function testUncertainty_Urel_equals_k_times_ucrel(testCase)
            % U_rel = k × u_c_rel (%) が成立すること
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            d = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt, 'k_coverage', 2.0);
            unc = d.quant.results(1).uncertainty;
            testCase.verifyEqual(unc.U_rel, unc.k * unc.u_c_rel, 'AbsTol', 1e-12);
        end

        function testUncertainty_historyContainsKCoverage(testCase)
            % 処理履歴に k_coverage が記録されること
            ref.name='R'; ref.region_idx=1; ref.nH=1; ref.mw=100; ref.purity=1.0; ref.mass_mg=10;
            tgt.name='T'; tgt.region_idx=1; tgt.nH=1; tgt.mw=100; tgt.mass_mg=10;
            d = nmr.processing.quantify(testCase.NmrDataTwo, ref, tgt, 'k_coverage', 3.0);
            ops = {d.proc.history.operation};
            idx = find(strcmp(ops, 'quantify'), 1, 'last');
            testCase.verifyEqual(d.proc.history(idx).params.k_coverage, 3.0, 'AbsTol', 1e-14);
        end
    end
end
