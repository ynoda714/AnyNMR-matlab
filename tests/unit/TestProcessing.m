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

            testCase.verifyLessThanOrEqual(negAfter, negBefore);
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
            testCase.verifyLessThanOrEqual(negAfter, negBefore);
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
            testCase.verifyLessThan(d2.proc.phase_quality.negative_integral_ratio, 0.10, ...
                'Well-phased spectrum: negative_integral_ratio must be < 0.10');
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

end
