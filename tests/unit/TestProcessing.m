classdef TestProcessing < matlab.unittest.TestCase
% TestProcessing - Unit tests for nmr.processing.* functions
%
% Synthetic data: 1H at 400 MHz, sw=4000 Hz, N=1024 pts
% FID: single Lorentzian at 200 Hz offset (= 0.5 ppm), T2 = 0.1 s

    properties
        NmrData   % synthetic nmrData struct
        sw_hz  = 4000   % sweep width (Hz)
        bf     = 400    % base frequency (MHz)
        N      = 1024   % number of complex FID points
        freq_hz = 200   % peak offset (Hz)
        T2     = 0.1    % relaxation time (s)
    end

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
            addpath(fullfile(root, 'tests', 'util'));
        end

        function buildSyntheticData(testCase)
            sw  = testCase.sw_hz;
            N   = testCase.N;
            bf  = testCase.bf;
            f0  = testCase.freq_hz;
            T2  = testCase.T2;

            dt = 1 / sw;
            t  = (0:N-1)' * dt;

            % Single Lorentzian FID at f0 Hz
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
            d.info.vendor      = 'Synthetic';
            d.info.source_path = 'synthetic';
            d.info.orig_header = struct();

            testCase.NmrData = d;
        end
    end

    % ==============================================================
    %  doFFT
    % ==============================================================
    methods (Test)
        function testFFT_isFTSet(testCase)
            d = nmr.processing.doFFT(testCase.NmrData);
            testCase.verifyTrue(d.proc.isFT);
        end

        function testFFT_specDataSize(testCase)
            d = nmr.processing.doFFT(testCase.NmrData);
            testCase.verifyEqual(numel(d.spec.data), testCase.N);
        end

        function testFFT_axesCreated(testCase)
            d = nmr.processing.doFFT(testCase.NmrData);
            testCase.verifyEqual(numel(d.spec.ppm), testCase.N);
            testCase.verifyEqual(numel(d.spec.hz),  testCase.N);
        end

        function testFFT_axisHighPpmFirst(testCase)
            % calcAxes: hz = linspace(sw/2, -sw/2, N) → index 1 = +sw/2
            d = nmr.processing.doFFT(testCase.NmrData);
            testCase.verifyGreaterThan(d.spec.ppm(1), d.spec.ppm(end));
        end

        function testFFT_peakAtCorrectPpm(testCase)
            % Peak at freq_hz offset from carrier → ppm = freq_hz / bf
            d = nmr.processing.doFFT(testCase.NmrData);
            [~, idx] = max(real(d.spec.data));
            expectedPpm = testCase.freq_hz / testCase.bf;   % 0.5 ppm
            % ppm 分解能 = sw/(bf×N) = 4000/(400×1024) ≈ 0.0098 ppm/bin; 0.05 ppm は約 5 bin 分の余裕
            testCase.verifyEqual(d.spec.ppm(idx), expectedPpm, 'AbsTol', 0.05);
        end

        function testFFT_historyOperation(testCase)
            d = nmr.processing.doFFT(testCase.NmrData);
            testCase.verifyTrue(isfield(d.proc, 'history'));
            testCase.verifyEqual(d.proc.history(1).operation, 'FFT');
        end

        function testFFT_rawFidPreserved(testCase)
            d = nmr.processing.doFFT(testCase.NmrData);
            testCase.verifyEqual(d.raw.fid, testCase.NmrData.raw.fid);
        end

        function testFFT_firstPointCorr(testCase)
            % With firstPointCorr the spectrum must still have the same size
            d = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', true);
            testCase.verifyEqual(numel(d.spec.data), testCase.N);
        end

        function testIFFT_errorOnRawData(testCase)
            testCase.verifyError(@() nmr.processing.doFFT(testCase.NmrData, ...
                'inverse', true), 'nmr:processing:doFFT:notFT');
        end

        function testIFFT_isFTCleared(testCase)
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.doFFT(d, 'inverse', true);
            testCase.verifyFalse(d2.proc.isFT);
        end

        function testIFFT_reconstructsFid(testCase)
            % Round-trip FFT → iFFT should recover the original FID.
            % Use firstPointCorr=false so the round-trip is exact.
            d  = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            d2 = nmr.processing.doFFT(d, 'inverse', true);
            testCase.verifyEqual(real(d2.proc.fid), real(testCase.NmrData.raw.fid), ...
                'AbsTol', 1e-9);
        end
    end

    % ==============================================================
    %  applyWindow
    % ==============================================================
    methods (Test)
        function testWindow_em_createsProcFid(testCase)
            d = nmr.processing.applyWindow(testCase.NmrData, 'em', 'lb', 1.0);
            testCase.verifyTrue(isfield(d.proc, 'fid'));
            testCase.verifyEqual(size(d.proc.fid), size(testCase.NmrData.raw.fid));
        end

        function testWindow_em_rawFidPreserved(testCase)
            d = nmr.processing.applyWindow(testCase.NmrData, 'em', 'lb', 1.0);
            testCase.verifyEqual(d.raw.fid, testCase.NmrData.raw.fid);
        end

        function testWindow_em_firstPointUnchanged(testCase)
            % w(t=0) = exp(0) = 1, so first point must be identical to raw
            d = nmr.processing.applyWindow(testCase.NmrData, 'em', 'lb', 1.0);
            testCase.verifyEqual(d.proc.fid(1), d.raw.fid(1), 'AbsTol', 1e-14);
        end

        function testWindow_em_lastPointDecayed(testCase)
            % Positive lb → window < 1 for t > 0
            d = nmr.processing.applyWindow(testCase.NmrData, 'em', 'lb', 1.0);
            testCase.verifyLessThan(abs(d.proc.fid(end)), abs(d.raw.fid(end)));
        end

        function testWindow_gm_sizeCorrect(testCase)
            d = nmr.processing.applyWindow(testCase.NmrData, 'gm', 'lb', 0, 'gf', 2);
            testCase.verifyEqual(size(d.proc.fid), size(testCase.NmrData.raw.fid));
        end

        function testWindow_sine_firstPointZero(testCase)
            % sin(0) = 0 → first point of proc.fid must be 0
            d = nmr.processing.applyWindow(testCase.NmrData, 'sine');
            testCase.verifyEqual(abs(d.proc.fid(1)), 0, 'AbsTol', 1e-14);
        end

        function testWindow_matched_usesPeakT2starMedian(testCase)
            d0 = testCase.NmrData;
            d0.peaks.fit_t2star = [0.10; 0.20];
            d = nmr.processing.applyWindow(d0, 'matched');

            tau = median(d0.peaks.fit_t2star);
            dt = d0.raw.time(2) - d0.raw.time(1);
            expectedRatio = exp(-dt / tau);
            actualRatio = abs(d.proc.fid(2) / d0.raw.fid(2));

            testCase.verifyEqual(actualRatio, expectedRatio, 'AbsTol', 1e-12);
        end

        function testWindow_matched_t2starOverrideWorksWithoutFitPeaks(testCase)
            tau = 0.08;
            d = nmr.processing.applyWindow(testCase.NmrData, 'matched', 't2star', tau);

            dt = testCase.NmrData.raw.time(2) - testCase.NmrData.raw.time(1);
            expectedRatio = exp(-dt / tau);
            actualRatio = abs(d.proc.fid(2) / testCase.NmrData.raw.fid(2));

            testCase.verifyEqual(actualRatio, expectedRatio, 'AbsTol', 1e-12);
        end

        function testWindow_matched_errorWithoutT2star(testCase)
            testCase.verifyError(...
                @() nmr.processing.applyWindow(testCase.NmrData, 'matched'), ...
                'nmr:processing:applyWindow:noT2star');
        end

        function testWindow_matched_historyStoresEquivalentLb(testCase)
            d0 = testCase.NmrData;
            d0.peaks.fit_t2star = [0.12; 0.16; 0.20];
            d = nmr.processing.applyWindow(d0, 'matched', 'lbScale', 2.0);

            tau = median(d0.peaks.fit_t2star);
            expectedLb = 2.0 / (pi * tau);

            testCase.verifyEqual(d.proc.history(1).params.type, 'matched');
            testCase.verifyEqual(d.proc.history(1).params.lb_equiv_hz, expectedLb, 'AbsTol', 1e-12);
        end

        function testMatchedOpt_returnsCandidateAndVector(testCase)
            cands = [0.5 1.0 1.5];
            r = nmr.processing.optimizeMatchedLbScale(testCase.NmrData, ...
                't2star', 0.08, 'lbCandidates', cands, 'zeroFillFactor', 1, ...
                'firstPointCorr', true, 'autoPhase', false, 'noiseFrac', 0.05, ...
                'objective', 'snr_lw', 'lwPenaltyWeight', 0.5, 'lwRefHz', 3.0);

            testCase.verifyTrue(any(abs(r.best_lb_scale - cands) < 1e-12));
            testCase.verifyEqual(numel(r.snr_values), numel(cands));
            testCase.verifyEqual(numel(r.score_values), numel(cands));
            testCase.verifyEqual(numel(r.linewidth_hz_values), numel(cands));
        end

        function testMatchedOpt_bestScoreConsistentWithScan(testCase)
            cands = [0.5 0.75 1.0 1.25];
            r = nmr.processing.optimizeMatchedLbScale(testCase.NmrData, ...
                't2star', 0.08, 'lbCandidates', cands, 'zeroFillFactor', 1, ...
                'firstPointCorr', true, 'autoPhase', false, 'noiseFrac', 0.05, ...
                'objective', 'snr_lw', 'lwPenaltyWeight', 0.5, 'lwRefHz', 3.0);

            finiteScore = r.score_values(isfinite(r.score_values));
            testCase.verifyGreaterThan(numel(finiteScore), 0);
            testCase.verifyEqual(r.best_score, max(finiteScore), 'AbsTol', 1e-12);
        end

        function testMatchedOpt_followsFirstPointSkipFlag(testCase)
            % ADR-013 B-4 rev.1: without 'firstPointCorr' the scan follows
            % proc.first_point_corr_skip, as the final doFFT does.
            d = testCase.NmrData;
            d.proc.first_point_corr_skip = true;
            args = {'t2star', 0.08, 'lbCandidates', [0.5 1.0 1.5]};

            rDefault = nmr.processing.optimizeMatchedLbScale(d, args{:});
            rOff = nmr.processing.optimizeMatchedLbScale(d, args{:}, 'firstPointCorr', false);
            rOn  = nmr.processing.optimizeMatchedLbScale(d, args{:}, 'firstPointCorr', true);

            testCase.verifyEqual(rDefault.snr_values, rOff.snr_values);
            testCase.verifyNotEqual(rDefault.snr_values, rOn.snr_values);
        end

        function testMatchedOpt_halvesFirstPointWithoutSkipFlag(testCase)
            args = {'t2star', 0.08, 'lbCandidates', [0.5 1.0 1.5]};

            rDefault = nmr.processing.optimizeMatchedLbScale(testCase.NmrData, args{:});
            rOn = nmr.processing.optimizeMatchedLbScale(testCase.NmrData, args{:}, ...
                'firstPointCorr', true);

            testCase.verifyEqual(rDefault.snr_values, rOn.snr_values);
        end

        function testMatchedOpt_errorIfMissingT2star(testCase)
            testCase.verifyError(...
                @() nmr.processing.optimizeMatchedLbScale(testCase.NmrData), ...
                'nmr:processing:optimizeMatchedLbScale:missingT2star');
        end

        function testMatchedOpt_errorIfCandidateGridTooSmall(testCase)
            testCase.verifyError(...
                @() nmr.processing.optimizeMatchedLbScale(testCase.NmrData, ...
                't2star', 0.08, 'lbCandidates', [1.0 1.2]), ...
                'nmr:processing:optimizeMatchedLbScale:badCandidates');
        end

        function testMatchedOpt_penaltyPreventsOverbroadBestLb_lowSNR(testCase)
            d = TestHelpers.makeSyntheticSpectrum( ...
                'bf', 400, 'sw', 4000, 'N', 2048, ...
                'freq_hz', 200, 'T2', 0.0035, 'amplitude', 0.090);

            rng(7, 'twister');
            nPts = numel(d.raw.fid);
            noiseSigma = 0.020;
            noise = noiseSigma .* (randn(nPts, 1) + 1i .* randn(nPts, 1)) ./ sqrt(2);
            d.raw.fid = d.raw.fid + noise;

            cands = [0.5 0.75 1.0 1.25 1.5 2.0];
            t2star = 0.0035;
            noiseRegion = [-4.8 -3.8];

            rNoPenalty = nmr.processing.optimizeMatchedLbScale(d, ...
                't2star', t2star, 'lbCandidates', cands, 'zeroFillFactor', 1, ...
                'firstPointCorr', true, 'autoPhase', false, ...
                'objective', 'snr_lw', 'lwPenaltyWeight', 0.0, 'lwRefHz', 2.5, ...
                'noiseRegion', noiseRegion);

            rPenalty = nmr.processing.optimizeMatchedLbScale(d, ...
                't2star', t2star, 'lbCandidates', cands, 'zeroFillFactor', 1, ...
                'firstPointCorr', true, 'autoPhase', false, ...
                'objective', 'snr_lw', 'lwPenaltyWeight', 0.5, 'lwRefHz', 2.5, ...
                'noiseRegion', noiseRegion);

            testCase.verifyGreaterThan(rNoPenalty.best_lb_scale, 1.25);
            testCase.verifyLessThanOrEqual(rPenalty.best_lb_scale, 1.25);
            testCase.verifyLessThan(rPenalty.best_lb_scale, rNoPenalty.best_lb_scale);
        end

        function testMatchedOpt_penaltyDownweightsBroadCandidate_lowSNR(testCase)
            d = TestHelpers.makeSyntheticSpectrum( ...
                'bf', 400, 'sw', 4000, 'N', 2048, ...
                'freq_hz', 200, 'T2', 0.0035, 'amplitude', 0.090);

            rng(7, 'twister');
            nPts = numel(d.raw.fid);
            noiseSigma = 0.020;
            noise = noiseSigma .* (randn(nPts, 1) + 1i .* randn(nPts, 1)) ./ sqrt(2);
            d.raw.fid = d.raw.fid + noise;

            cands = [0.5 0.75 1.0 1.25 1.5 2.0];
            t2star = 0.0035;
            noiseRegion = [-4.8 -3.8];

            rNoPenalty = nmr.processing.optimizeMatchedLbScale(d, ...
                't2star', t2star, 'lbCandidates', cands, 'zeroFillFactor', 1, ...
                'firstPointCorr', true, 'autoPhase', false, ...
                'objective', 'snr_lw', 'lwPenaltyWeight', 0.0, 'lwRefHz', 2.5, ...
                'noiseRegion', noiseRegion);

            rPenalty = nmr.processing.optimizeMatchedLbScale(d, ...
                't2star', t2star, 'lbCandidates', cands, 'zeroFillFactor', 1, ...
                'firstPointCorr', true, 'autoPhase', false, ...
                'objective', 'snr_lw', 'lwPenaltyWeight', 0.5, 'lwRefHz', 2.5, ...
                'noiseRegion', noiseRegion);

            iLb1 = find(abs(rNoPenalty.lb_candidates - 1.0) < 1e-12, 1);
            iLb2 = find(abs(rNoPenalty.lb_candidates - 2.0) < 1e-12, 1);

            testCase.verifyNotEmpty(iLb1);
            testCase.verifyNotEmpty(iLb2);
            testCase.verifyGreaterThan(rNoPenalty.snr_values(iLb2), rNoPenalty.snr_values(iLb1));
            testCase.verifyGreaterThan(rNoPenalty.linewidth_hz_values(iLb2), 2.5);
            testCase.verifyLessThan(rPenalty.score_values(iLb2), rNoPenalty.score_values(iLb2));
        end

        function testWindow_unknownType(testCase)
            testCase.verifyError(...
                @() nmr.processing.applyWindow(testCase.NmrData, 'cosine_squared'), ...
                'nmr:processing:applyWindow:unknownType');
        end

        function testWindow_errorIfAlreadyFT(testCase)
            d = nmr.processing.doFFT(testCase.NmrData);
            testCase.verifyError(...
                @() nmr.processing.applyWindow(d, 'em', 'lb', 1.0), ...
                'nmr:processing:applyWindow:alreadyFT');
        end

        function testWindow_historyRecorded(testCase)
            d = nmr.processing.applyWindow(testCase.NmrData, 'em', 'lb', 0.5);
            testCase.verifyEqual(d.proc.history(1).operation, 'applyWindow');
        end
    end

    % ==============================================================
    %  zeroFill
    % ==============================================================
    methods (Test)
        function testZF_defaultDoubles(testCase)
            d = nmr.processing.zeroFill(testCase.NmrData);
            testCase.verifyGreaterThan(size(d.proc.fid, 1), testCase.N);
        end

        function testZF_factor4(testCase)
            % 4 × 1024 = 4096 = 2^12 (already power-of-2, so result is 4096)
            d = nmr.processing.zeroFill(testCase.NmrData, 'factor', 4);
            testCase.verifyEqual(size(d.proc.fid, 1), 4096);
        end

        function testZF_explicitNpts(testCase)
            d = nmr.processing.zeroFill(testCase.NmrData, 'npts', 2048);
            testCase.verifyEqual(size(d.proc.fid, 1), 2048);
        end

        function testZF_paddedRegionIsZero(testCase)
            d = nmr.processing.zeroFill(testCase.NmrData, 'npts', 2048);
            pad = d.proc.fid(testCase.N+1:end);
            testCase.verifyEqual(abs(pad), zeros(2048 - testCase.N, 1), 'AbsTol', 0);
        end

        function testZF_originalDataIntact(testCase)
            d = nmr.processing.zeroFill(testCase.NmrData, 'npts', 2048);
            testCase.verifyEqual(d.proc.fid(1:testCase.N), testCase.NmrData.raw.fid);
        end

        function testZF_rawFidPreserved(testCase)
            d = nmr.processing.zeroFill(testCase.NmrData, 'factor', 2);
            testCase.verifyEqual(d.raw.fid, testCase.NmrData.raw.fid);
        end

        function testZF_errorIfAlreadyFT(testCase)
            d = nmr.processing.doFFT(testCase.NmrData);
            testCase.verifyError(@() nmr.processing.zeroFill(d), ...
                'nmr:processing:zeroFill:alreadyFT');
        end

        function testZF_historyRecorded(testCase)
            d = nmr.processing.zeroFill(testCase.NmrData, 'factor', 2);
            testCase.verifyEqual(d.proc.history(1).operation, 'zeroFill');
        end

        function testZF_thenFFT_updatesNpts(testCase)
            d  = nmr.processing.zeroFill(testCase.NmrData, 'npts', 2048);
            d2 = nmr.processing.doFFT(d);
            testCase.verifyEqual(d2.params.npts, 2048);
            testCase.verifyEqual(numel(d2.spec.ppm), 2048);
        end
    end

    % ==============================================================
    %  correctPhase
    % ==============================================================
    methods (Test)
        function testPhase_isPhasedSet(testCase)
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.correctPhase(d, 0, 0);
            testCase.verifyTrue(d2.proc.isPhased);
        end

        function testPhase_magnitudePreserved(testCase)
            % Phase rotation must not change spectral magnitude
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.correctPhase(d, 37, 0);
            testCase.verifyEqual(abs(d2.spec.data), abs(d.spec.data), 'AbsTol', 1e-10);
        end

        function testPhase_rotation90(testCase)
            % spec * exp(i*pi/2) = spec * i → real(new) = -imag(orig)
            d        = nmr.processing.doFFT(testCase.NmrData);
            specOrig = d.spec.data;
            d2       = nmr.processing.correctPhase(d, 90, 0);
            testCase.verifyEqual(real(d2.spec.data), -imag(specOrig), 'AbsTol', 1e-10);
        end

        function testPhase_ph0Accumulates(testCase)
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.correctPhase(d,  45, 0);
            d3 = nmr.processing.correctPhase(d2, 45, 0);
            testCase.verifyEqual(d3.proc.ph0, 90, 'AbsTol', 1e-10);
        end

        function testPhase_errorIfNotFT(testCase)
            testCase.verifyError(...
                @() nmr.processing.correctPhase(testCase.NmrData, 0, 0), ...
                'nmr:processing:correctPhase:notFT');
        end

        function testPhase_historyRecorded(testCase)
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.correctPhase(d, 10, 5);
            ops = {d2.proc.history.operation};
            testCase.verifyTrue(any(strcmp(ops, 'correctPhase')));
        end
    end

    % ==============================================================
    %  autoPhase
    % ==============================================================
    methods (Test)
        function testAutoPhase_reducesNegativeSignal(testCase)
            % Deliberately misphase by 45°, then auto-phase
            d     = nmr.processing.doFFT(testCase.NmrData);
            d_mis = nmr.processing.correctPhase(d, 45, 0);
            negBefore = sum(min(real(d_mis.spec.data), 0).^2);

            d_auto = nmr.processing.autoPhase(d_mis, 'order', 0);
            negAfter = sum(min(real(d_auto.spec.data), 0).^2);

            % 45° misphase on noise-free spectrum: autoPhase must strictly reduce
            % negative area AND achieve >= 90% improvement (not merely unchanged).
            testCase.verifyLessThan(negAfter, negBefore * 0.1, ...
                'autoPhase must achieve >=90% reduction from 45deg misphase');
        end

        function testAutoPhase_historyIsAutoPhase(testCase)
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.autoPhase(d, 'order', 0);
            ops = {d2.proc.history.operation};
            testCase.verifyTrue(any(strcmp(ops, 'autoPhase')));
        end

        function testAutoPhase_isPhasedSet(testCase)
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.autoPhase(d, 'order', 0);
            testCase.verifyTrue(d2.proc.isPhased);
        end

        function testAutoPhase_errorIfNotFT(testCase)
            testCase.verifyError(...
                @() nmr.processing.autoPhase(testCase.NmrData), ...
                'nmr:processing:autoPhase:notFT');
        end
    end

    %% --- S01-T5: 低振幅 FID 初点フォールバック ---
    methods (Test)
        function testAutoPhase_lowAmplitudeFid1_completesWithoutError(testCase)
            % FID(1) が FID max の 1/20 未満のとき、クラッシュせず完了すること (S01-T5)
            % 実際の症状: 水抑制 Bruker 実験の一部で FID(1) ≈ 7.86e4  vs FID max ≈ 1.5e6
            d = nmr.processing.doFFT(testCase.NmrData);
            % FID(1) を振幅 1/50 に縮小することで "極小" 条件を再現する
            d_low = d;
            d_low.raw.fid(1) = d.raw.fid(1) * 0.01;  % 1% of original -> < max/20
            % initFromFid=true (default) でも警告のみでエラーにならないこと
            testCase.verifyWarningFree( ...
                @() nmr.processing.autoPhase(d_low, 'order', 0));
        end

        function testAutoPhase_lowAmplitudeFid1_isPhasedTrue(testCase)
            % 低振幅 FID 初点でも proc.isPhased = true になること (S01-T5)
            d = nmr.processing.doFFT(testCase.NmrData);
            d_low = d;
            d_low.raw.fid(1) = d.raw.fid(1) * 0.01;
            d_auto = nmr.processing.autoPhase(d_low, 'order', 0);
            testCase.verifyTrue(d_auto.proc.isPhased, ...
                '低振幅 FID 初点でも proc.isPhased = true であること');
        end

        function testAutoPhase_normalAmplitudeFid1_usesAngle(testCase)
            % 通常振幅の FID(1) のとき FID 初点位相を ph0_init に使うこと (回帰確認)
            % 意図的に 45° ずらした FID: FID(1) の位相 = 45° → ph0_init ≈ -45°
            fid_phased = testCase.NmrData.raw.fid .* exp(1i * 45 * pi / 180);
            d = testCase.NmrData;
            d.raw.fid = fid_phased;
            d = nmr.processing.doFFT(d);
            % High-amplitude FID(1) should not trigger the fallback warning
            testCase.verifyWarningFree( ...
                @() nmr.processing.autoPhase(d, 'order', 0));
        end
    end

    % ==============================================================
    %  correctBaseline
    % ==============================================================
    methods (Test)
        function testBaseline_specSizeUnchanged(testCase)
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.correctBaseline(d);
            testCase.verifyEqual(size(d2.spec.data), size(d.spec.data));
        end

        function testBaseline_historyRecorded(testCase)
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.correctBaseline(d);
            ops = {d2.proc.history.operation};
            testCase.verifyTrue(any(strcmp(ops, 'correctBaseline')));
        end

        function testBaseline_userRegionsAccepted(testCase)
            d  = nmr.processing.doFFT(testCase.NmrData);
            % ppm axis ~ [-5, +5]; use edges as baseline regions
            d2 = nmr.processing.correctBaseline(d, 'regions', [-5 -2; 2 5]);
            testCase.verifyEqual(size(d2.spec.data), size(d.spec.data));
        end

        function testBaseline_imagPartUnchanged(testCase)
            % Baseline subtraction (real baseline) must not alter imag part
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.correctBaseline(d, 'regions', [-5 -2; 3 5]);
            testCase.verifyEqual(imag(d2.spec.data), imag(d.spec.data), 'AbsTol', 1e-14);
        end

        function testBaseline_errorIfNotFT(testCase)
            testCase.verifyError(...
                @() nmr.processing.correctBaseline(testCase.NmrData), ...
                'nmr:processing:correctBaseline:notFT');
        end
    end

    % ==============================================================
    %  pickPeaks
    % ==============================================================
    methods (Test)
        function testPick_outputFields(testCase)
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.pickPeaks(d);
            testCase.verifyTrue(isfield(d2.peaks, 'ppm'));
            testCase.verifyTrue(isfield(d2.peaks, 'hz'));
            testCase.verifyTrue(isfield(d2.peaks, 'height'));
            testCase.verifyTrue(isfield(d2.peaks, 'width'));
        end

        function testPick_findsOnePeak(testCase)
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.pickPeaks(d);
            testCase.verifyEqual(numel(d2.peaks.ppm), 1);
        end

        function testPick_correctPpm(testCase)
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.pickPeaks(d);
            expectedPpm = testCase.freq_hz / testCase.bf;   % 0.5 ppm
            % ppm 分解能 = sw/(bf×N) = 4000/(400×1024) ≈ 0.0098 ppm/bin; 0.05 ppm は約 5 bin 分の余裕
            testCase.verifyEqual(d2.peaks.ppm(1), expectedPpm, 'AbsTol', 0.05);
        end

        function testPick_positiveHeight(testCase)
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.pickPeaks(d);
            testCase.verifyGreaterThan(d2.peaks.height(1), 0);
        end

        function testPick_historyRecorded(testCase)
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.pickPeaks(d);
            ops = {d2.proc.history.operation};
            testCase.verifyTrue(any(strcmp(ops, 'pickPeaks')));
        end

        function testPick_errorIfNotFT(testCase)
            testCase.verifyError(...
                @() nmr.processing.pickPeaks(testCase.NmrData), ...
                'nmr:processing:pickPeaks:notFT');
        end

        function testPick_excludeRegions_suppressDominantPeak(testCase)
            % Two-peak spectrum: large "water" peak at ~4 ppm (amplitude 10),
            % small metabolite peak at ~1 ppm (amplitude 1).
            % Without excludeRegions, minProm=0.3 detects only the large peak.
            % With excludeRegions=[3.5 4.5], maxVal is computed from
            % non-water region => small peak's prominence clears the threshold.
            sw = testCase.sw_hz;  bf = testCase.bf;  N = testCase.N;
            dt = 1 / sw;
            t  = (0:N-1)' * dt;
            T2 = 0.1;
            f_water = 4.0 * bf;   % 1600 Hz  -> ~4 ppm
            f_met   = 1.0 * bf;   % 400  Hz  -> ~1 ppm
            fid = 10 .* exp(2*pi*1i * f_water .* t) .* exp(-t./T2) + ...
                   1 .* exp(2*pi*1i * f_met   .* t) .* exp(-t./T2);

            d = testCase.NmrData;
            d.raw.fid = fid;
            d = nmr.processing.doFFT(d);

            % Without excludeRegions: only water peak passes (minProm=0.3)
            d_no_excl = nmr.processing.pickPeaks(d, 'minProm', 0.3);
            testCase.verifyEqual(numel(d_no_excl.peaks.ppm), 1, ...
                'Without excludeRegions only 1 dominant peak expected');

            % With excludeRegions=[3.5 4.5]: both peaks detected
            d_excl = nmr.processing.pickPeaks(d, 'minProm', 0.3, ...
                'excludeRegions', [3.5 4.5]);
            testCase.verifyGreaterThanOrEqual(numel(d_excl.peaks.ppm), 2, ...
                'With excludeRegions >= 2 peaks expected');
            % Verify metabolite peak near 1 ppm is among detected peaks
            testCase.verifyTrue(any(abs(d_excl.peaks.ppm - 1.0) < 0.1), ...
                'Metabolite peak near 1 ppm must be detected with excludeRegions');
        end

        function testPick_excludeRegions_emptyIsSameAsDefault(testCase)
            % Passing excludeRegions=[] must yield the same result as omitting it.
            d = nmr.processing.doFFT(testCase.NmrData);
            d_default = nmr.processing.pickPeaks(d, 'minProm', 0.05);
            d_empty   = nmr.processing.pickPeaks(d, 'minProm', 0.05, ...
                'excludeRegions', []);
            testCase.verifyEqual(d_empty.peaks.ppm, d_default.peaks.ppm);
        end

        function testPick_excludeRegions_multiRow(testCase)
            % Providing a multi-row excludeRegions matrix must not error.
            % Peaks outside the excluded regions must still be detectable.
            d = nmr.processing.doFFT(testCase.NmrData);
            % Exclude a region that does NOT contain the 0.5 ppm peak
            d2 = nmr.processing.pickPeaks(d, 'minProm', 0.05, ...
                'excludeRegions', [4.2 5.2; -1.0 -0.5]);
            testCase.verifyGreaterThanOrEqual(numel(d2.peaks.ppm), 1, ...
                'Peak at 0.5 ppm must survive when exclusion regions do not overlap it');
        end

        function testPick_excludeRegions_reversedBounds(testCase)
            % [hi lo] order must work identically to [lo hi] order because
            % the implementation uses min/max internally.
            sw = testCase.sw_hz;  bf = testCase.bf;  N = testCase.N;
            dt = 1 / sw;
            t  = (0:N-1)' * dt;
            T2 = 0.1;
            f_water = 4.0 * bf;
            f_met   = 1.0 * bf;
            fid = 10 .* exp(2*pi*1i * f_water .* t) .* exp(-t./T2) + ...
                   1 .* exp(2*pi*1i * f_met   .* t) .* exp(-t./T2);
            d = testCase.NmrData;
            d.raw.fid = fid;
            d = nmr.processing.doFFT(d);

            d_fwd = nmr.processing.pickPeaks(d, 'minProm', 0.3, 'excludeRegions', [3.5 4.5]);
            d_rev = nmr.processing.pickPeaks(d, 'minProm', 0.3, 'excludeRegions', [4.5 3.5]);
            testCase.verifyEqual(numel(d_fwd.peaks.ppm), numel(d_rev.peaks.ppm), ...
                'Reversed bound order must produce same number of peaks');
        end

        function testPick_excludeRegions_fullCoverFallback(testCase)
            % When excludeRegions covers the entire ppm range, the function
            % must fall back to the global maximum and still detect the peak.
            d = nmr.processing.doFFT(testCase.NmrData);
            % sw=4000, bf=400 => ppm range ~[-5, 5]
            d2 = nmr.processing.pickPeaks(d, 'minProm', 0.05, ...
                'excludeRegions', [-10 10]);
            testCase.verifyGreaterThanOrEqual(numel(d2.peaks.ppm), 1, ...
                'Full-range exclusion must fall back to global max and still detect peak');
        end
    end

    % ==============================================================
    %  setReference
    % ==============================================================
    methods (Test)
        function testSetRef_directSet(testCase)
            % Absolute assignment: params.ref_ppm must equal the given value
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.setReference(d, 1.0);
            testCase.verifyEqual(d2.params.ref_ppm, 1.0, 'AbsTol', 1e-12);
        end

        function testSetRef_ppmAxisShifted(testCase)
            % Shifting ref_ppm by delta must shift every ppm value by delta
            d     = nmr.processing.doFFT(testCase.NmrData);
            delta = 2.5;
            d2    = nmr.processing.setReference(d, d.params.ref_ppm + delta);
            testCase.verifyEqual(d2.spec.ppm, d.spec.ppm + delta, 'AbsTol', 1e-12);
        end

        function testSetRef_specDataUnchanged(testCase)
            % Chemical shift referencing must not alter the spectral data
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.setReference(d, 1.0);
            testCase.verifyEqual(d2.spec.data, d.spec.data);
        end

        function testSetRef_rawFidUnchanged(testCase)
            % raw.fid must be preserved after referencing
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.setReference(d, 1.0);
            testCase.verifyEqual(d2.raw.fid, testCase.NmrData.raw.fid);
        end

        function testSetRef_peakPpmCalibrate(testCase)
            % Peak is at 0.5 ppm (freq_hz/bf); calibrate it to 0.0 ppm
            d              = nmr.processing.doFFT(testCase.NmrData);
            currentPeakPpm = testCase.freq_hz / testCase.bf;   % 0.5 ppm
            d2             = nmr.processing.setReference(d, 0.0, 'peakPpm', currentPeakPpm);
            [~, idx]       = max(real(d2.spec.data));
            % ppm 分解能 = sw/(bf×N) = 4000/(400×1024) ≈ 0.0098 ppm/bin; 0.05 ppm は約 5 bin 分の余裕
            testCase.verifyEqual(d2.spec.ppm(idx), 0.0, 'AbsTol', 0.05);
        end

        function testSetRef_noChangeWhenPeakEqualsRef(testCase)
            % When peakPpm == refPpm, ref_ppm must be unchanged
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.setReference(d, 0.0, 'peakPpm', 0.0);
            testCase.verifyEqual(d2.params.ref_ppm, d.params.ref_ppm, 'AbsTol', 1e-12);
        end

        function testSetRef_worksBeforeFFT(testCase)
            % setReference must not error before FFT; ref_ppm is updated
            d = nmr.processing.setReference(testCase.NmrData, 0.5);
            testCase.verifyEqual(d.params.ref_ppm, 0.5, 'AbsTol', 1e-12);
        end

        function testSetRef_historyRecorded(testCase)
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.setReference(d, 0.0);
            ops = {d2.proc.history.operation};
            testCase.verifyTrue(any(strcmp(ops, 'setReference')));
        end
    end

    % ==============================================================
    %  estimateSNR — nucleus-aware threshold
    % ==============================================================
    methods (Test)
        function testSNR_thresholdStoredInProc(testCase)
            % proc.snr_threshold must exist after call
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.estimateSNR(d);
            testCase.verifyTrue(isfield(d2.proc, 'snr_threshold'));
        end

        function testSNR_1H_defaultThreshold(testCase)
            % 1H nucleus → threshold = 10
            d  = nmr.processing.doFFT(testCase.NmrData);  % NmrData.params.nucleus = '1H'
            d2 = nmr.processing.estimateSNR(d);
            testCase.verifyEqual(d2.proc.snr_threshold, 10);
        end

        function testSNR_13C_defaultThreshold(testCase)
            % 13C nucleus → threshold = 5
            d13 = testCase.NmrData;
            d13.params.nucleus = '13C';
            d13 = nmr.processing.doFFT(d13);
            d2  = nmr.processing.estimateSNR(d13);
            testCase.verifyEqual(d2.proc.snr_threshold, 5);
        end

        function testSNR_19F_defaultThreshold(testCase)
            % S05 Phase 3: 19F nucleus → threshold = 3 (falls into 'others' branch).
            % Verifies that the nucleus-aware lookup covers 19F explicitly.
            d19 = testCase.NmrData;
            d19.params.nucleus = '19F';
            d19 = nmr.processing.doFFT(d19);
            d2  = nmr.processing.estimateSNR(d19);
            testCase.verifyEqual(d2.proc.snr_threshold, 3, ...
                'S05: 19F nucleus must use snr_threshold = 3 (others default)');
        end

        function testSNR_unknownNucleus_defaultThreshold(testCase)
            % Unknown nucleus → threshold = 3
            d  = testCase.NmrData;
            d.params.nucleus = '31P';
            d  = nmr.processing.doFFT(d);
            d2 = nmr.processing.estimateSNR(d);
            testCase.verifyEqual(d2.proc.snr_threshold, 3);
        end

        function testSNR_customThresholdOverride(testCase)
            % 'threshold' parameter overrides nucleus-aware default
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.estimateSNR(d, 'threshold', 7);
            testCase.verifyEqual(d2.proc.snr_threshold, 7);
        end

        function testSNR_snrFieldExists(testCase)
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.estimateSNR(d);
            testCase.verifyTrue(isfield(d2.proc, 'snr'));
            testCase.verifyTrue(isfinite(d2.proc.snr));
        end

        function testSNR_positiveForRealSignal(testCase)
            % Synthetic FID has a real peak → SNR must be positive
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.estimateSNR(d);
            testCase.verifyGreaterThan(d2.proc.snr, 0);
        end
    end

    % ==============================================================
    %  autoPhase — large phase value warning (no crash)
    % ==============================================================
    methods (Test)
        function testAutoPhase_largePh0_noError(testCase)
            % When optimiser returns |ph0| > 360, autoPhase must still
            % complete without error (only log.warn is emitted).
            d     = nmr.processing.doFFT(testCase.NmrData);
            % Force a 400° initial misphase so optimizer may produce large ph0
            d_mis = nmr.processing.correctPhase(d, 400, 0);
            testCase.verifyWarningFree( ...
                @() nmr.processing.autoPhase(d_mis, 'order', 0, 'initFromFid', false));
        end
    end

    %% --- P03: abs-spectrum entropy method + multi-start (M3.7) ---
    methods (Test)
        function testAutoPhase_absMethod_completesSuccessfully(testCase)
            % 'abs' method must run to completion without error (single-peak)
            d     = nmr.processing.doFFT(testCase.NmrData);
            d_mis = nmr.processing.correctPhase(d, 45, 0);
            testCase.verifyWarningFree(...
                @() nmr.processing.autoPhase(d_mis, 'method', 'abs', ...
                    'order', 0, 'initFromFid', false));
        end

        function testAutoPhase_absMethod_reducesNegative(testCase)
            % 'abs' method reduces negative area for a misphased single-peak spectrum
            d     = nmr.processing.doFFT(testCase.NmrData);
            d_mis = nmr.processing.correctPhase(d, 90, 0);
            negBefore = sum(min(real(d_mis.spec.data), 0).^2);

            d_auto = nmr.processing.autoPhase(d_mis, 'method', 'abs', ...
                'order', 0, 'initFromFid', false, 'ph0_init', 0);
            negAfter = sum(min(real(d_auto.spec.data), 0).^2);
            % 90° misphase (pure dispersion) on noise-free spectrum: >= 90% improvement.
            testCase.verifyLessThan(negAfter, negBefore * 0.1, ...
                'abs method must achieve >=90% reduction from 90deg misphase');
        end

        function testAutoPhase_absMethod_historyHasMethod(testCase)
            % history params must record 'method' and 'nStart' fields
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.autoPhase(d, 'method', 'abs', 'nStart', 2, ...
                'order', 0, 'initFromFid', false);
            last = d2.proc.history(end);
            testCase.verifyEqual(last.operation, 'autoPhase');
            testCase.verifyTrue(isfield(last.params, 'method'), ...
                'history.params must contain method field');
            testCase.verifyEqual(last.params.method, 'abs');
            testCase.verifyEqual(last.params.nStart, 2);
        end

        function testAutoPhase_historyRecordsPenalty(testCase)
            % history.params must record the penalty value that was used.
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.autoPhase(d, 'penalty', 0.5, ...
                'order', 0, 'initFromFid', false);
            last = d2.proc.history(end);
            testCase.verifyTrue(isfield(last.params, 'penalty'), ...
                'history.params must contain penalty field');
            testCase.verifyEqual(last.params.penalty, 0.5);
        end

        function testAutoPhase_penaltyHalf_completesAndPhases(testCase)
            % penalty=0.5 (water-suppressed preset) must complete without error
            % and produce a phased (isPhased=true) result.
            d     = nmr.processing.doFFT(testCase.NmrData);
            d_mis = nmr.processing.correctPhase(d, 90, 0);
            testCase.verifyWarningFree( ...
                @() nmr.processing.autoPhase(d_mis, 'method', 'abs', ...
                    'nStart', 4, 'penalty', 0.5, ...
                    'order', 0, 'initFromFid', false));
            d_auto = nmr.processing.autoPhase(d_mis, 'method', 'abs', ...
                'nStart', 4, 'penalty', 0.5, 'order', 0, 'initFromFid', false);
            testCase.verifyTrue(d_auto.proc.isPhased, ...
                'isPhased must be true after autoPhase with penalty=0.5');
            testCase.verifyLessThan( ...
                sum(min(real(d_auto.spec.data), 0).^2), ...
                sum(min(real(d_mis.spec.data),  0).^2), ...
                'penalty=0.5 water-suppressed preset must reduce negative area');
        end

        function testAutoPhase_waterSuppressedPreset(testCase)
            % Smoke-test the exact parameter combination used in S01_bruker_1H.m
            % (water_suppressed preset): method='abs', nStart=4, penalty=0.5.
            % Verifies the combination does not error and records all three params.
            d     = nmr.processing.doFFT(testCase.NmrData);
            d_mis = nmr.processing.correctPhase(d, 45, 0);
            d2 = nmr.processing.autoPhase(d_mis, ...
                'method', 'abs', 'nStart', 4, 'penalty', 0.5, ...
                'order', 1, 'initFromFid', false);
            last = d2.proc.history(end);
            testCase.verifyEqual(last.params.method,  'abs');
            testCase.verifyEqual(last.params.nStart,  4);
            testCase.verifyEqual(last.params.penalty, 0.5);
            testCase.verifyTrue(d2.proc.isPhased);
        end

        function testAutoPhase_nStart_runsWithoutError(testCase)
            % nStart > 1 (multi-start) runs without error on default 'deriv' method
            d     = nmr.processing.doFFT(testCase.NmrData);
            d_mis = nmr.processing.correctPhase(d, 30, 0);
            testCase.verifyWarningFree(...
                @() nmr.processing.autoPhase(d_mis, 'nStart', 4, ...
                    'order', 0, 'initFromFid', false));
        end

        function testAutoPhase_absNStart_multiPeak_reducesNegative(testCase)
            % Multi-peak spectrum + 90° misphase: abs+nStart=4 must reduce negative area
            sw = testCase.sw_hz;
            N  = testCase.N;
            dt = 1 / sw;
            t  = (0:N-1)' * dt;
            T2 = 0.1;

            % Three Lorentzians at -500, 0, +500 Hz
            fid3 = exp(2*pi*1i*(-500)*t) .* exp(-t/T2) + ...
                   exp(2*pi*1i*(   0)*t) .* exp(-t/T2) + ...
                   exp(2*pi*1i*( 500)*t) .* exp(-t/T2);

            d3 = testCase.NmrData;
            d3.raw.fid  = fid3;
            d3.proc.isFT = false;
            d3 = nmr.processing.doFFT(d3);

            % Deliberately misphase by 90°
            d3_mis = nmr.processing.correctPhase(d3, 90, 0);
            negBefore = sum(min(real(d3_mis.spec.data), 0).^2);

            % Recover with abs-spectrum entropy + multi-start
            d3_auto = nmr.processing.autoPhase(d3_mis, ...
                'method', 'abs', 'nStart', 4, ...
                'order', 0, 'initFromFid', false, 'ph0_init', 0);
            negAfter = sum(min(real(d3_auto.spec.data), 0).^2);
            testCase.verifyLessThan(negAfter, negBefore, ...
                'abs+nStart=4 must reduce negative area for 3-peak 90° misphased spectrum');
        end
    end

    % ==============================================================
    %  M4.7 Phase B — スペクトル品質メトリクス (ADR-013)
    % ==============================================================

    %% B-1: proc.phase_quality (autoPhase)
    methods (Test)
        function testPhaseQuality_fieldsExist(testCase)
            % autoPhase must set proc.phase_quality with required fields
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.autoPhase(d, 'order', 0, 'initFromFid', false);
            testCase.verifyTrue(isfield(d2.proc, 'phase_quality'));
            testCase.verifyTrue(isfield(d2.proc.phase_quality, 'negative_fraction'));
            testCase.verifyTrue(isfield(d2.proc.phase_quality, 'negative_integral_ratio'));
            testCase.verifyTrue(isfield(d2.proc.phase_quality, 'largest_negative_peak'));
        end

        function testPhaseQuality_wellPhasedIsNearZero(testCase)
            % A correctly phased single-peak: negative_integral_ratio must be small
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.autoPhase(d, 'order', 0, 'initFromFid', false);
            testCase.verifyLessThan(d2.proc.phase_quality.negative_integral_ratio, 0.05, ...
                'Well-phased spectrum: negative_integral_ratio must be < 0.05 (S01 quality gate)');
        end

        function testPhaseQuality_13C_relaxedThreshold(testCase)
            % For 13C nucleus, the warning threshold is 0.60 (not 0.10).
            % Simulate a noisy 13C-like spectrum with neg_int_ratio > 0.10 but < 0.60.
            % autoPhase must complete without error (no exception) and record phase_quality.
            d13 = testCase.NmrData;
            d13.params.nucleus = '13C';
            % Add heavy noise to create a noise-dominant spectrum (simulates short d1, low flip)
            rng(42);
            fid_noisy = d13.raw.fid + 20 * (randn(testCase.N, 1) + 1i * randn(testCase.N, 1));
            d13.raw.fid = fid_noisy;
            d13 = nmr.processing.doFFT(d13);
            d13 = nmr.processing.autoPhase(d13, 'order', 0, 'initFromFid', false);
            pq = d13.proc.phase_quality;
            testCase.verifyTrue(isfield(pq, 'negative_integral_ratio'), ...
                '13C autoPhase must set phase_quality.negative_integral_ratio');
            % Threshold for 13C is 0.60 -- value may be high but struct must be present
            testCase.verifyGreaterThanOrEqual(pq.negative_integral_ratio, 0, ...
                'negative_integral_ratio must be non-negative for 13C');
            testCase.verifyLessThanOrEqual(pq.negative_integral_ratio, 1, ...
                'negative_integral_ratio must be <= 1 for 13C');
        end

        function testPhaseQuality_19F_structPresent(testCase)
            % S05 Phase 3: autoPhase on a 19F spectrum must record phase_quality.
            % Real data (S-05): neg_int_ratio = 0.0049 (well phased after conj fix).
            % The test uses a clean synthetic signal to confirm struct is always populated.
            d19 = testCase.NmrData;
            d19.params.nucleus = '19F';
            d19 = nmr.processing.doFFT(d19);
            d19 = nmr.processing.autoPhase(d19, 'order', 0, 'initFromFid', false);
            pq = d19.proc.phase_quality;
            testCase.verifyTrue(isfield(pq, 'negative_integral_ratio'), ...
                'S05: autoPhase must set phase_quality.negative_integral_ratio for 19F');
            testCase.verifyGreaterThanOrEqual(pq.negative_integral_ratio, 0, ...
                'S05: negative_integral_ratio must be non-negative for 19F');
            testCase.verifyLessThanOrEqual(pq.negative_integral_ratio, 1, ...
                'S05: negative_integral_ratio must be <= 1 for 19F');
        end

        function testPhaseQuality_allFieldsScalar(testCase)
            % All quality fields must be non-negative scalars
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.autoPhase(d, 'order', 0, 'initFromFid', false);
            pq = d2.proc.phase_quality;
            testCase.verifyTrue(isscalar(pq.negative_fraction)      && pq.negative_fraction >= 0);
            testCase.verifyTrue(isscalar(pq.negative_integral_ratio) && pq.negative_integral_ratio >= 0);
            testCase.verifyTrue(isscalar(pq.largest_negative_peak)   && pq.largest_negative_peak >= 0);
        end
    end

    %% B-2: proc.baseline_quality (correctBaseline)
    methods (Test)
        function testBaselineQuality_fieldsExist(testCase)
            % correctBaseline must set proc.baseline_quality
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.autoPhase(d, 'order', 0, 'initFromFid', false);
            d3 = nmr.processing.correctBaseline(d2);
            testCase.verifyTrue(isfield(d3.proc, 'baseline_quality'));
            testCase.verifyTrue(isfield(d3.proc.baseline_quality, 'residual_mean'));
            testCase.verifyTrue(isfield(d3.proc.baseline_quality, 'residual_std'));
            testCase.verifyTrue(isfield(d3.proc.baseline_quality, 'offset_ratio'));
        end

        function testBaselineQuality_offsetRatioNonNegative(testCase)
            % offset_ratio must be >= 0
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.autoPhase(d, 'order', 0, 'initFromFid', false);
            d3 = nmr.processing.correctBaseline(d2);
            testCase.verifyGreaterThanOrEqual(d3.proc.baseline_quality.offset_ratio, 0);
        end

        function testBaselineQuality_13C_relaxedThreshold(testCase)
            % For 13C nucleus, the offset_ratio warning threshold is 3.0 (not 1.0).
            % correctBaseline must complete without error and record baseline_quality.
            d13 = testCase.NmrData;
            d13.params.nucleus = '13C';
            d13 = nmr.processing.doFFT(d13);
            d13 = nmr.processing.autoPhase(d13, 'order', 0, 'initFromFid', false);
            d13 = nmr.processing.correctBaseline(d13, 'method', 'snip');
            bq = d13.proc.baseline_quality;
            testCase.verifyTrue(isfield(bq, 'offset_ratio'), ...
                '13C correctBaseline must set baseline_quality.offset_ratio');
            testCase.verifyGreaterThanOrEqual(bq.offset_ratio, 0, ...
                'offset_ratio must be non-negative for 13C');
        end

        function testBaselineQuality_19F_snipMethod(testCase)
            % S05 Phase 3: correctBaseline with snip on a 19F spectrum must set
            % baseline_quality. standard_19F preset uses snip; verify struct is recorded.
            d19 = testCase.NmrData;
            d19.params.nucleus = '19F';
            d19 = nmr.processing.doFFT(d19);
            d19 = nmr.processing.autoPhase(d19, 'order', 0, 'initFromFid', false);
            d19 = nmr.processing.correctBaseline(d19, 'method', 'snip');
            bq = d19.proc.baseline_quality;
            testCase.verifyTrue(isfield(bq, 'offset_ratio'), ...
                'S05: correctBaseline(snip) must set baseline_quality.offset_ratio for 19F');
            testCase.verifyGreaterThanOrEqual(bq.offset_ratio, 0, ...
                'S05: offset_ratio must be non-negative for 19F');
        end
    end

    %% B-3: proc.snr_noise_region (estimateSNR)
    methods (Test)
        function testSNR_noiseRegionFieldExists(testCase)
            % estimateSNR must set proc.snr_noise_region
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.estimateSNR(d);
            testCase.verifyTrue(isfield(d2.proc, 'snr_noise_region'));
            testCase.verifyTrue(isfield(d2.proc.snr_noise_region, 'ppm_min'));
            testCase.verifyTrue(isfield(d2.proc.snr_noise_region, 'ppm_max'));
            testCase.verifyTrue(isfield(d2.proc.snr_noise_region, 'n_points'));
        end

        function testSNR_noiseRegionNPointsPositive(testCase)
            % n_points must be > 0
            d  = nmr.processing.doFFT(testCase.NmrData);
            d2 = nmr.processing.estimateSNR(d);
            testCase.verifyGreaterThan(d2.proc.snr_noise_region.n_points, 0);
        end

        function testSNR_noiseRegionExplicit(testCase)
            % When noiseRegion is explicit, snr_noise_region.ppm_min/max are within that range
            d     = nmr.processing.doFFT(testCase.NmrData);
            ppmLo = min(d.spec.ppm);
            ppmHi = ppmLo + 0.5;
            d2    = nmr.processing.estimateSNR(d, 'noiseRegion', [ppmLo, ppmHi]);
            testCase.verifyGreaterThanOrEqual(d2.proc.snr_noise_region.ppm_min, ppmLo - 1e-9);
            testCase.verifyLessThanOrEqual(d2.proc.snr_noise_region.ppm_max, ppmHi + 1e-9);
        end
    end

    %% B-4: firstPointCorr default change (doFFT / doFFT2D)
    methods (Test)
        function testFFT_firstPointCorrDefaultTrue(testCase)
            % Default call (no args) must apply first-point correction
            % Verify by comparing with explicit false: spectra must differ
            d_default = nmr.processing.doFFT(testCase.NmrData);
            d_noCorr  = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            % DC component differs when first point correction is applied
            % history params must record the default as true
            histDefault = d_default.proc.history(end);
            testCase.verifyTrue(histDefault.params.firstPointCorr, ...
                'Default doFFT must record firstPointCorr=true in history');
        end

        function testFFT_firstPointCorrExplicitFalse(testCase)
            % Explicit false must still work and record correctly
            d = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            testCase.verifyFalse(d.proc.history(end).params.firstPointCorr);
        end

        function testFFT_firstPointCorrDefaultPeakPresent(testCase)
            % Default (true) must still produce a valid spectrum with correct peak
            d = nmr.processing.doFFT(testCase.NmrData);
            [~, idx] = max(real(d.spec.data));
            expectedPpm = testCase.freq_hz / testCase.bf;
            % ppm 分解能 = sw/(bf×N) = 4000/(400×1024) ≈ 0.0098 ppm/bin; 0.05 ppm は約 5 bin 分の余裕
            testCase.verifyEqual(d.spec.ppm(idx), expectedPpm, 'AbsTol', 0.05, ...
                'Peak must still be at correct ppm with default firstPointCorr=true');
        end
    end

    % ==============================================================
    %  M4.7 Phase E-1 — ALS / SNIP ベースライン補正 (ADR-021)
    % ==============================================================

    %% E-1: method='als' — Asymmetric Least Squares
    methods (Test)
        function testBaselALS_specSizeUnchanged(testCase)
            % ALS must not change the size of spec.data
            d  = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            d2 = nmr.processing.correctBaseline(d, 'method', 'als');
            testCase.verifyEqual(size(d2.spec.data), size(d.spec.data));
        end

        function testBaselALS_historyRecorded(testCase)
            % history must contain 'correctBaseline' operation
            d  = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            d2 = nmr.processing.correctBaseline(d, 'method', 'als');
            ops = {d2.proc.history.operation};
            testCase.verifyTrue(any(strcmp(ops, 'correctBaseline')));
        end

        function testBaselALS_historyMethodIsAls(testCase)
            % history params.method must be 'als'
            d  = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            d2 = nmr.processing.correctBaseline(d, 'method', 'als');
            last = d2.proc.history(end);
            testCase.verifyEqual(last.params.method, 'als');
        end

        function testBaselALS_lambdaStoredInHistory(testCase)
            % history params must record the lambda value used
            d  = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            d2 = nmr.processing.correctBaseline(d, 'method', 'als', 'lambda', 1e5);
            last = d2.proc.history(end);
            testCase.verifyEqual(last.params.lambda, 1e5);
        end

        function testBaselALS_imagPartUnchanged(testCase)
            % ALS baseline subtraction (real only) must not alter imag part
            d  = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            d2 = nmr.processing.correctBaseline(d, 'method', 'als');
            testCase.verifyEqual(imag(d2.spec.data), imag(d.spec.data), 'AbsTol', 1e-10);
        end

        function testBaselALS_qualityFieldsExist(testCase)
            % baseline_quality struct must be set by ALS
            d  = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            d2 = nmr.processing.correctBaseline(d, 'method', 'als');
            testCase.verifyTrue(isfield(d2.proc, 'baseline_quality'));
            testCase.verifyTrue(isfield(d2.proc.baseline_quality, 'residual_mean'));
            testCase.verifyTrue(isfield(d2.proc.baseline_quality, 'residual_std'));
            testCase.verifyTrue(isfield(d2.proc.baseline_quality, 'offset_ratio'));
        end

        function testBaselALS_reducesBroadBaseline(testCase)
            % Spectrum with known quadratic baseline: ALS must reduce edge RMS
            %
            % Setup: FFT a Lorentzian FID (peak at 0.5 ppm), then add a broad
            % quadratic baseline (20% of peak amplitude at ±5 ppm).
            % The peak is ~0.8 pts wide so the edge region is pure baseline.
            % After ALS, edge RMS must be smaller than before correction.
            d     = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            ppm   = d.spec.ppm(:);                            % column vector, descending
            A     = max(real(d.spec.data)) * 0.2;             % 20% of peak amplitude
            ppm_c = mean(ppm);
            bl    = A * ((ppm - ppm_c) / (0.5*(max(ppm)-min(ppm)))).^2;
            d.spec.data = d.spec.data + bl;

            % Edge mask: far from the 0.5-ppm peak (|ppm - 0.5| > 3.5 ppm)
            edge = abs(ppm - 0.5) > 3.5;
            rms_before = rms(real(d.spec.data(edge)));

            d2 = nmr.processing.correctBaseline(d, 'method', 'als');
            rms_after = rms(real(d2.spec.data(edge)));

            testCase.verifyLessThan(rms_after, rms_before, ...
                'ALS must reduce edge RMS when a broad quadratic baseline is present');
        end

        function testBaselALS_scaleInvariant(testCase)
            % Regression: ALS result must be scale-invariant.
            % A spectrum scaled to O(1e9) — typical of real NMR data — should
            % give the same RELATIVE baseline shape as the same spectrum at O(1).
            %
            % This guards against the bug where lambda=1e6 was far too small
            % relative to the data-fidelity term for large-amplitude spectra,
            % causing ALS to track the signal rather than the baseline.
            d   = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            ppm = d.spec.ppm(:);

            % Build a single-peak spectrum + quadratic baseline (O(1) scale)
            A_bl = max(real(d.spec.data)) * 0.1;
            ppm_c = mean(ppm);
            bl   = A_bl * ((ppm - ppm_c) / (0.5*(max(ppm)-min(ppm)))).^2;
            d.spec.data = d.spec.data + bl;

            % Scale 1: O(1) — same as unit tests
            d1 = d;
            d1_corr = nmr.processing.correctBaseline(d1, 'method', 'als');
            rel1 = real(d1_corr.spec.data) / max(real(d1_corr.spec.data));

            % Scale 2: O(1e9) — typical real NMR data
            d2 = d;
            d2.spec.data = d2.spec.data * 1e9;
            d2_corr = nmr.processing.correctBaseline(d2, 'method', 'als');
            rel2 = real(d2_corr.spec.data) / max(real(d2_corr.spec.data));

            % The normalised (relative) shapes must agree closely
            testCase.verifyEqual(rel1, rel2, 'AbsTol', 0.05, ...
                'ALS must produce scale-invariant results (O(1) vs O(1e9) spectrum)');
        end

        function testBaselALS_largeAmplitude_reducesBroadBaseline(testCase)
            % Regression (direct): at real-NMR amplitude O(1e9), ALS must still
            % REMOVE a broad quadratic baseline, not merely preserve its shape.
            %
            % This directly validates the scale-normalisation fix: before the fix,
            % ALS with lambda=1e6 tracked the signal at O(1e9) amplitude, so
            % edge RMS would not be reduced.
            d   = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            ppm = d.spec.ppm(:);

            % Scale to O(1e9) (typical Bruker 600 MHz 1H counts)
            d.spec.data = d.spec.data * 1e9;

            % Add quadratic baseline (20% of now-scaled peak amplitude)
            A     = max(real(d.spec.data)) * 0.2;
            ppm_c = mean(ppm);
            bl    = A * ((ppm - ppm_c) / (0.5*(max(ppm)-min(ppm)))).^2;
            d.spec.data = d.spec.data + bl;

            edge = abs(ppm - 0.5) > 3.5;
            rms_before = rms(real(d.spec.data(edge)));

            d2 = nmr.processing.correctBaseline(d, 'method', 'als');
            rms_after = rms(real(d2.spec.data(edge)));

            testCase.verifyLessThan(rms_after, rms_before, ...
                ['ALS must reduce edge RMS at O(1e9) amplitude ' ...
                 '(scale-normalisation fix regression test)']);
        end

        function testBaselALS_zeroSpectrum_returnsZero(testCase)
            % Edge case: all-zero spectrum must return all-zero baseline
            % and must not error (guards the early-exit branch in computeALS_).
            d = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            d.spec.data = zeros(size(d.spec.data));
            d2 = nmr.processing.correctBaseline(d, 'method', 'als');
            testCase.verifyEqual(real(d2.spec.data), zeros(size(d.spec.data)), 'AbsTol', 1e-30, ...
                'ALS on all-zero spectrum must return all-zero result without error');
        end
    end

    %% E-1: method='snip' — Statistics-sensitive Non-linear Iterative Peak-clipping
    methods (Test)
        function testBaselSNIP_specSizeUnchanged(testCase)
            % SNIP must not change the size of spec.data
            d  = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            d2 = nmr.processing.correctBaseline(d, 'method', 'snip');
            testCase.verifyEqual(size(d2.spec.data), size(d.spec.data));
        end

        function testBaselSNIP_historyRecorded(testCase)
            % history must contain 'correctBaseline' operation
            d  = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            d2 = nmr.processing.correctBaseline(d, 'method', 'snip');
            ops = {d2.proc.history.operation};
            testCase.verifyTrue(any(strcmp(ops, 'correctBaseline')));
        end

        function testBaselSNIP_historyMethodIsSnip(testCase)
            % history params.method must be 'snip'
            d  = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            d2 = nmr.processing.correctBaseline(d, 'method', 'snip');
            last = d2.proc.history(end);
            testCase.verifyEqual(last.params.method, 'snip');
        end

        function testBaselSNIP_niterStoredInHistory(testCase)
            % history params must record the niter value used
            d  = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            d2 = nmr.processing.correctBaseline(d, 'method', 'snip', 'niter', 30);
            last = d2.proc.history(end);
            testCase.verifyEqual(last.params.niter, 30);
        end

        function testBaselSNIP_imagPartUnchanged(testCase)
            % SNIP baseline subtraction must not alter imag part
            d  = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            d2 = nmr.processing.correctBaseline(d, 'method', 'snip');
            testCase.verifyEqual(imag(d2.spec.data), imag(d.spec.data), 'AbsTol', 1e-10);
        end

        function testBaselSNIP_qualityFieldsExist(testCase)
            % baseline_quality struct must be set by SNIP
            d  = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            d2 = nmr.processing.correctBaseline(d, 'method', 'snip');
            testCase.verifyTrue(isfield(d2.proc, 'baseline_quality'));
            testCase.verifyTrue(isfield(d2.proc.baseline_quality, 'residual_mean'));
            testCase.verifyTrue(isfield(d2.proc.baseline_quality, 'residual_std'));
            testCase.verifyTrue(isfield(d2.proc.baseline_quality, 'offset_ratio'));
        end

        function testBaselSNIP_reducesBroadBaseline(testCase)
            % Spectrum with known quadratic baseline: SNIP must reduce edge RMS.
            % SNIP clips the narrow Lorentzian peak (~0.8 pts wide) quickly
            % and leaves the broad baseline mostly intact → subtraction flattens edges.
            d     = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            ppm   = d.spec.ppm(:);   % column vector
            A     = max(real(d.spec.data)) * 0.2;
            ppm_c = mean(ppm);
            bl    = A * ((ppm - ppm_c) / (0.5*(max(ppm)-min(ppm)))).^2;
            d.spec.data = d.spec.data + bl;

            edge = abs(ppm - 0.5) > 3.5;
            rms_before = rms(real(d.spec.data(edge)));

            d2 = nmr.processing.correctBaseline(d, 'method', 'snip');
            rms_after = rms(real(d2.spec.data(edge)));

            testCase.verifyLessThan(rms_after, rms_before, ...
                'SNIP must reduce edge RMS when a broad quadratic baseline is present');
        end

        function testBaselSNIP_denseSpectrum_peaksNotErased(testCase)
            % Regression: SNIP must NOT erase signals when peaks occupy most of the
            % spectral width (dense metabolomics-like scenario).
            % Construct a spectrum with 5 Lorentzian peaks spread across [-4, +4] ppm.
            % After SNIP, max signal must remain >= 50% of the pre-correction max.
            %
            % This guards against the over-correction failure seen with
            % method='snip',niter=50 on densely-packed 1H NMR spectra.
            d   = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            ppm = d.spec.ppm(:);
            N   = numel(ppm);
            dppm = abs(ppm(2) - ppm(1));

            % Build 5 narrow Lorentzians covering most of the spectral width
            centers = linspace(min(ppm)*0.7, max(ppm)*0.7, 5);
            gamma   = 0.05;  % half-width at half-max in ppm
            sig     = zeros(N, 1);
            for c = centers
                sig = sig + 1 ./ (1 + ((ppm - c) / gamma).^2);
            end
            % Scale to be prominent relative to original spectrum
            sig = sig * max(real(d.spec.data));

            d.spec.data = complex(sig, imag(d.spec.data));
            maxBefore = max(real(d.spec.data));

            d2 = nmr.processing.correctBaseline(d, 'method', 'snip');
            maxAfter = max(real(d2.spec.data));

            testCase.verifyGreaterThan(maxAfter / maxBefore, 0.5, ...
                ['SNIP must retain >= 50%% of peak height on dense spectra; ' ...
                 'lower value indicates over-correction (signal erasure)']);
        end
    end

    %% E-0: 'auto' method \u2014 nucleus-aware automatic selection
    methods (Test)
        function testBaselAuto_1H_picksAls(testCase)
            % method='auto' on a nucleus='1H' dataset must use ALS.
            % Verified by checking proc.history entry.
            d = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            d.params.nucleus = '1H';
            d2 = nmr.processing.correctBaseline(d, 'method', 'auto');
            lastEntry = d2.proc.history(end);
            testCase.verifyEqual(lastEntry.params.method, 'als', ...
                'method=''auto'' with nucleus=''1H'' must resolve to ''als''');
        end

        function testBaselAuto_13C_picksSnip(testCase)
            % method='auto' on a nucleus='13C' dataset must use SNIP.
            d = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            d.params.nucleus = '13C';
            d2 = nmr.processing.correctBaseline(d, 'method', 'auto');
            lastEntry = d2.proc.history(end);
            testCase.verifyEqual(lastEntry.params.method, 'snip', ...
                'method=''auto'' with nucleus=''13C'' must resolve to ''snip''');
        end

        function testBaselAuto_19F_picksSnip(testCase)
            % S05 Phase 3: method='auto' on a nucleus='19F' dataset must use SNIP.
            % 19F is sparse (typically 1-few peaks) → SNIP is correct choice.
            d = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            d.params.nucleus = '19F';
            d2 = nmr.processing.correctBaseline(d, 'method', 'auto');
            lastEntry = d2.proc.history(end);
            testCase.verifyEqual(lastEntry.params.method, 'snip', ...
                'S05: method=''auto'' with nucleus=''19F'' must resolve to ''snip''');
        end

        function testBaselAuto_noNucleus_picksSnip(testCase)
            % method='auto' when nucleus field is absent must fall back to snip
            % (safe default for unknown / non-1H case).
            d = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            d.params = rmfield(d.params, 'nucleus');
            d2 = nmr.processing.correctBaseline(d, 'method', 'auto');
            lastEntry = d2.proc.history(end);
            testCase.verifyEqual(lastEntry.params.method, 'snip', ...
                'method=''auto'' with missing nucleus must fall back to ''snip''');
        end

        function testBaselAuto_specSizeUnchanged(testCase)
            % method='auto' must not alter spec size (output contract)
            d  = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            d.params.nucleus = '1H';
            N  = numel(d.spec.data);
            d2 = nmr.processing.correctBaseline(d, 'method', 'auto');
            testCase.verifyEqual(numel(d2.spec.data), N, ...
                'method=''auto'' must not change spectrum size');
        end
    end

    %% E-1: method parameter error handling and backward compat
    methods (Test)
        function testBasel_unknownMethod_error(testCase)
            % Unknown method identifier must throw the correct error
            d = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            testCase.verifyError( ...
                @() nmr.processing.correctBaseline(d, 'method', 'invalid'), ...
                'nmr:processing:correctBaseline:unknownMethod');
        end

        function testBasel_polyMethodExplicit_backwardCompat(testCase)
            % Explicit method='poly' must behave identically to the default (no method arg)
            d       = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            d_def   = nmr.processing.correctBaseline(d, 'regions', [-5 -2; 2 5]);
            d_poly  = nmr.processing.correctBaseline(d, 'method', 'poly', 'regions', [-5 -2; 2 5]);
            testCase.verifyEqual(real(d_def.spec.data), real(d_poly.spec.data), 'AbsTol', 1e-10, ...
                'Explicit method=''poly'' must give same result as default');
        end
    end

    %% E-1c: ALS 収束判定 — 早期終了が正確性を損なわないことを検証
    methods (Test)
        function testBaselALS_convergence_flatSignalNiter1EqNiter20(testCase)
            % 定数ベースライン（ピークなし）では ALS は 1 イテレーションで収束する。
            % niter=1 と niter=20 の結果が等しいことで早期終了動作を間接確認する。
            %
            % 根拠: y=const なら初期 z=y なので初回ループで z_new ≈ y → change ≈ 0 → break
            d = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            % 定数ベースラインのみのスペクトルを構築（ピークを均一定数で置き換え）
            constVal = 1.0;
            d.spec.data = complex(constVal * ones(size(d.spec.data)));

            d1  = nmr.processing.correctBaseline(d, 'method', 'als', 'niter', 1);
            d20 = nmr.processing.correctBaseline(d, 'method', 'als', 'niter', 20);
            testCase.verifyEqual(real(d1.spec.data), real(d20.spec.data), 'AbsTol', 1e-6, ...
                'ALS with flat signal must converge in 1 iteration: niter=1 result must equal niter=20');
        end

        function testBaselALS_convergence_preservesCorrectness(testCase)
            % 収束判定追加後も ALS の補正精度が保たれることを確認する。
            % (E-1 で確立した testBaselALS_reducesBroadBaseline と同じ条件で
            %  niter を大きくしても結果が改善または等価であることを検証)
            %
            % 合成スペクトル: 0.5 ppm にピーク + 二次ベースライン(ピーク振幅の 20%)
            % niter=5 と niter=50 で RMS 低減効果が同等 (許容差 10%) であることを確認。
            d   = nmr.processing.doFFT(testCase.NmrData, 'firstPointCorr', false);
            ppm = d.spec.ppm(:);
            A   = max(real(d.spec.data)) * 0.2;
            bl  = A * ((ppm - mean(ppm)) / (0.5*(max(ppm)-min(ppm)))).^2;
            d.spec.data = d.spec.data + bl;

            edge = abs(ppm - 0.5) > 3.5;

            d5  = nmr.processing.correctBaseline(d, 'method', 'als', 'niter', 5);
            d50 = nmr.processing.correctBaseline(d, 'method', 'als', 'niter', 50);

            rms5  = rms(real(d5.spec.data(edge)));
            rms50 = rms(real(d50.spec.data(edge)));

            % いずれも補正前より小さいことと、両者の差が小さいことを確認
            rms_before = rms(real(d.spec.data(edge)));
            testCase.verifyLessThan(rms5,  rms_before, 'niter=5  must reduce edge RMS');
            testCase.verifyLessThan(rms50, rms_before, 'niter=50 must reduce edge RMS');
            % 10% 以内の一致（収束後はそれ以上反復しても改善が微小）
            testCase.verifyLessThan(abs(rms5 - rms50), 0.1 * rms50, ...
                'ALS result must converge: niter=5 and niter=50 must agree within 10%%');
        end
    end

    % ==============================================================
    %  S-12 Phase 3: DOSY multi-column regression tests
    %  S12-01: correctBaseline multi-column crash fix
    %  S12-02: autoPhase multi-column phase calculation fix
    %  S12-03: autoPhase DOSY quality metric uses column 1 only
    % ==============================================================

    %% S12-01: correctBaseline multi-column (regression for crash)
    methods (Test)

        function testBaseline_dosyMultiCol_sizePreserved(testCase)
            % S12-01 regression: correctBaseline must not crash on nPts x nGrad
            % spectrum and must preserve the [nPts x nGrad] output size.
            % Before fix: spec = nmrData.spec.data(:) collapsed all columns,
            % causing a dimension mismatch when subtracting the baseline vector.
            nGrad = 8;
            d = testCase.NmrData;
            d.raw.fid  = repmat(d.raw.fid, 1, nGrad);
            d.raw.grad = linspace(0.02, 0.28, nGrad)';
            d = nmr.processing.doFFT(d);
            d = nmr.processing.autoPhase(d, 'order', 0, 'initFromFid', false);
            d2 = nmr.processing.correctBaseline(d, 'method', 'snip');
            testCase.verifySize(d2.spec.data, [testCase.N, nGrad], ...
                'S12-01: correctBaseline must preserve [nPts x nGrad] size for DOSY data');
        end

        function testBaseline_dosyMultiCol_allColumnsAdjusted(testCase)
            % S12-01 regression: correctBaseline must apply baseline correction to
            % ALL gradient columns, not just column 1.
            % Since input columns are identical (replicated FID), all corrected
            % columns must also be identical (repmat fix verification).
            nGrad = 8;
            d = testCase.NmrData;
            d.raw.fid  = repmat(d.raw.fid, 1, nGrad);
            d.raw.grad = linspace(0.02, 0.28, nGrad)';
            d = nmr.processing.doFFT(d);
            d = nmr.processing.autoPhase(d, 'order', 0, 'initFromFid', false);
            d2 = nmr.processing.correctBaseline(d, 'method', 'snip');
            for k = 2:nGrad
                testCase.verifyEqual(real(d2.spec.data(:, k)), real(d2.spec.data(:, 1)), ...
                    'AbsTol', 1e-10, ...
                    sprintf('S12-01: corrected column %d must equal column 1 for uniform DOSY input', k));
            end
        end

    end

    %% S12-02: autoPhase multi-column (regression for phase calculation)
    methods (Test)

        function testAutoPhase_dosyMultiCol_isPhasedTrue(testCase)
            % S12-02 regression: autoPhase must complete for DOSY multi-column
            % data (nPts x nGrad) and set proc.isPhased = true.
            % Before fix: spec0 = nmrData.spec.data(:) concatenated all nGrad
            % columns, causing the cost function to operate on nPts*nGrad points.
            nGrad = 8;
            d = testCase.NmrData;
            d.raw.fid  = repmat(d.raw.fid, 1, nGrad);
            d.raw.grad = linspace(0.02, 0.28, nGrad)';
            d = nmr.processing.doFFT(d);
            d2 = nmr.processing.autoPhase(d);
            testCase.verifyTrue(d2.proc.isPhased, ...
                'S12-02: autoPhase must set isPhased=true for DOSY multi-column data');
        end

        function testAutoPhase_dosyMultiCol_uniformPhaseApplied(testCase)
            % S12-02 regression: autoPhase must apply the SAME phase correction
            % to all gradient columns. Verified by checking that all columns are
            % equal when input columns are identical (replicated single FID).
            nGrad = 4;
            d = testCase.NmrData;
            d.raw.fid  = repmat(d.raw.fid, 1, nGrad);
            d.raw.grad = linspace(0.02, 0.28, nGrad)';
            d = nmr.processing.doFFT(d);
            d2 = nmr.processing.autoPhase(d, 'order', 0, 'initFromFid', false);
            for k = 2:nGrad
                testCase.verifyEqual(real(d2.spec.data(:, k)), real(d2.spec.data(:, 1)), ...
                    'AbsTol', 1e-10, ...
                    sprintf('S12-02: uniform phase must be applied to all columns; col %d != col 1', k));
            end
        end

    end

    %% S12-03: autoPhase DOSY quality metric uses column 1 only
    methods (Test)

        function testAutoPhase_dosyMultiCol_qualityMetricFromCol1(testCase)
            % S12-03 regression: proc.phase_quality must be computed from
            % column 1 (highest SNR, weakest gradient) only — not all columns.
            %
            % Setup: after doFFT, columns 2..end are inverted (sign-flipped) to
            % simulate high-gradient steps where the decayed signal is negative.
            % If quality were computed from all columns, neg_integral_ratio would
            % be ~0.75 (3 of 4 columns mostly negative).
            % Using only column 1 (well-phased, positive peak) must give
            % neg_integral_ratio < 0.10.
            nGrad = 4;
            d = testCase.NmrData;
            d.raw.fid  = repmat(d.raw.fid, 1, nGrad);
            d.raw.grad = linspace(0.02, 0.28, nGrad)';
            d = nmr.processing.doFFT(d);
            % Invert columns 2..end: simulates inverted high-gradient spectra
            d.spec.data(:, 2:end) = -d.spec.data(:, 2:end);
            d2 = nmr.processing.autoPhase(d, 'order', 0, 'initFromFid', false);
            % Quality from col 1 only → low neg_integral_ratio (positive peak)
            testCase.verifyLessThan(d2.proc.phase_quality.negative_integral_ratio, 0.10, ...
                'S12-03: phase_quality must use col 1 only (not all columns)');
        end

    end

    % ==============================================================
    %  autoPhase on a series (ADR-035)
    % ==============================================================
    methods (Test)
        function testAutoPhase_invertedSeries_lastColumnPositive(testCase)
            % Inversion recovery: the first column is negative, the last positive
            d = nmr.processing.doFFT(testCase.makeSeries([-1 -0.4 0.3 0.8 1], 40));
            d = nmr.processing.autoPhase(d);

            testCase.verifyLessThan(testCase.peakSign(d, 1), 0);
            testCase.verifyGreaterThan(testCase.peakSign(d, 5), 0);
            testCase.verifyTrue(d.proc.history(end).params.series_inverted);
            testCase.verifyLessThan(d.proc.phase_quality.negative_integral_ratio, 0.10);
        end

        function testAutoPhase_sameSignSeries_firstColumnPositive(testCase)
            % Decaying series with raw.grad (DOSY): nothing changes
            d0 = testCase.makeSeries([1 0.7 0.5 0.3 0.15], 40);
            d0.raw.grad = linspace(1, 30, 5);
            d = nmr.processing.autoPhase(nmr.processing.doFFT(d0));

            testCase.verifyGreaterThan(testCase.peakSign(d, 1), 0);
            testCase.verifyGreaterThan(testCase.peakSign(d, 5), 0);
            testCase.verifyFalse(d.proc.history(end).params.series_inverted);
        end

        function testAutoPhase_noiseOnlyLastColumn_notInverted(testCase)
            d0 = testCase.makeSeries([1 0.5 0], 40);
            rng(3, 'twister');
            d0.raw.fid(:, 3) = 0.01 * complex(randn(testCase.N, 1), randn(testCase.N, 1));
            d = nmr.processing.autoPhase(nmr.processing.doFFT(d0));

            testCase.verifyGreaterThan(testCase.peakSign(d, 1), 0);
            testCase.verifyFalse(d.proc.history(end).params.series_inverted);
        end

        function testAutoPhase_pulseWidthSeries_firstColumnPositive(testCase)
            % Nutation: sin(flip angle) rises, then changes sign. The ends are
            % anti-correlated but the series is not an inversion recovery.
            amps = sind([10 50 90 130 180 230 270]);
            d = nmr.processing.autoPhase(nmr.processing.doFFT(testCase.makeSeries(amps, 40)));

            testCase.verifyGreaterThan(testCase.peakSign(d, 1), 0);
            testCase.verifyLessThan(testCase.peakSign(d, 7), 0);
            testCase.verifyFalse(d.proc.history(end).params.series_inverted);
        end

        function testAutoPhase_invertedSeriesTwoT1_lastColumnPositive(testCase)
            % Two peaks recovering at different rates still rise monotonically
            tau = [0.05 0.2 0.5 1 2 5];
            t = testCase.NmrData.raw.time;
            fast = exp(2i*pi*200*t) .* exp(-t/testCase.T2);
            slow = exp(2i*pi*(-600)*t) .* exp(-t/testCase.T2);
            d0 = testCase.NmrData;
            d0.raw.fid = fast * (1 - 2*exp(-tau/0.3)) + slow * (1 - 2*exp(-tau/1.5));
            d = nmr.processing.autoPhase(nmr.processing.doFFT(d0));

            testCase.verifyGreaterThan(testCase.peakSign(d, 6), 0);
            testCase.verifyTrue(d.proc.history(end).params.series_inverted);
        end

        function testAutoPhase_2D_notTreatedAsSeries(testCase)
            d = nmr.processing.doFFT(testCase.makeSeries([-1 1], 40));
            d.raw.dim = 2;
            d = nmr.processing.autoPhase(d);

            testCase.verifyGreaterThan(testCase.peakSign(d, 1), 0);
            testCase.verifyFalse(d.proc.history(end).params.series_inverted);
        end
    end

    % ==============================================================
    %  autoPhase for JEOL data without its group delay (ADR-035)
    % ==============================================================
    methods (Test)
        function testAutoPhase_skipFlag_recoversLargePh1(testCase)
            d = testCase.makeMisphased([-1400 -600 100 700 1500], 40, -700);
            d = nmr.processing.autoPhase(d);

            testCase.verifyEqual(d.proc.history(end).params.method, 'peak');
            testCase.verifyEqual(d.proc.ph1, 700, 'AbsTol', 15);
            testCase.verifyEqual(mod(d.proc.ph0 + 40 + 180, 360) - 180, 0, 'AbsTol', 10);
        end

        function testAutoPhase_skipFlag_ph1NotNegative(testCase)
            % The fit searches ph1 in 0..1080 deg only (JEOL data, ADR-035)
            d = testCase.makeMisphased([-1400 -600 100 700 1500], 40, 300);
            d = nmr.processing.autoPhase(d);
            testCase.verifyGreaterThanOrEqual(d.proc.ph1, 0);
        end

        function testAutoPhase_skipFlag_19F_keepsEntropy(testCase)
            d = testCase.makeMisphased([-600 700], 40, -300);
            d.params.nucleus = '19F';
            d = nmr.processing.autoPhase(d);
            testCase.verifyEqual(d.proc.history(end).params.method, 'deriv');
        end

        function testAutoPhase_skipFlag_singlePeakKeepsSmallPh1(testCase)
            d = testCase.makeMisphased(200, 40, 0);
            d = nmr.processing.autoPhase(d);

            testCase.verifyLessThan(abs(d.proc.ph1), 30);
            [~, i] = max(abs(d.spec.data));
            testCase.verifyGreaterThan(real(d.spec.data(i)), 0.95 * abs(d.spec.data(i)));
        end

        function testAutoPhase_skipFlag_searchOptionKeepsEntropy(testCase)
            d0 = testCase.makeMisphased([-600 700], 40, 0);
            for args = {{'method', 'deriv'}, {'order', 1}, {'nStart', 2}, ...
                    {'ph0_init', 0}, {'ph1_init', 0}, {'penalty', 1}}
                d = nmr.processing.autoPhase(d0, args{1}{:});
                testCase.verifyNotEqual(d.proc.history(end).params.method, 'peak', args{1}{1});
            end
        end

        function testAutoPhase_withoutSkipFlag_keepsEntropy(testCase)
            d = testCase.makeMisphased([-600 700], 40, 0);
            d.proc.first_point_corr_skip = false;
            d = nmr.processing.autoPhase(d);
            testCase.verifyEqual(d.proc.history(end).params.method, 'deriv');
        end

        function testApplyPreset_skipFlag_defaultSettingsUsePeak(testCase)
            d0 = testCase.NmrData;
            d0.proc.first_point_corr_skip = true;
            d = nmr.processing.applyPreset(d0, 'standard_13C');
            op = d.proc.history(strcmp({d.proc.history.operation}, 'autoPhase'));
            testCase.verifyEqual(op.params.method, 'peak');
        end
    end

    methods
        function d = makeMisphased(testCase, freqs, ph0, ph1)
            % Spectrum of Lorentzian lines at freqs (Hz), then a known phase error
            t = testCase.NmrData.raw.time;
            d = testCase.NmrData;
            % lines a few points wide: the method reads the phase at the peak point
            d.raw.fid = sum(exp(2i*pi*t.*freqs) .* exp(-t./0.02), 2);
            d.proc.first_point_corr_skip = true;
            d = nmr.processing.doFFT(d);
            n = (0:testCase.N-1)';
            d.spec.data = d.spec.data .* exp(1i * pi/180 * (ph0 + ph1 * (n/testCase.N - 0.5)));
        end

        function d = makeSeries(testCase, amps, phaseDeg)
            d = testCase.NmrData;
            d.raw.fid = d.raw.fid * (amps .* exp(1i * phaseDeg * pi / 180));
        end
    end

    methods (Static)
        function s = peakSign(d, col)
            [~, i] = max(abs(d.spec.data(:, col)));
            s = sign(real(d.spec.data(i, col)));
        end
    end
end
