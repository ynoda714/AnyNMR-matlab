classdef TestFitPeaks < matlab.unittest.TestCase
% TestFitPeaks — Unit tests for nmr.processing.fitPeaks (Phase E-2)
%
% Synthetic data: 1H at 400 MHz, sw=4000 Hz, N=1024 pts.
% Single Lorentzian at 200 Hz (0.5 ppm), T2 = 0.05 s.
% FWHM_theoretical = 1/(pi*T2) Hz = ~6.366 Hz = ~0.0159 ppm.
%
% Coverage:
%   - Error conditions (notFT, noPeaks)
%   - Output field structure (Lorentzian / Voigt)
%   - Fitting accuracy: center / FWHM / T2* / R^2 / area
%   - Two-peak case: K=2 outputs
%   - Voigt: eta in [0,1], high eta on Lorentzian input
%   - Overlapping peaks: simultaneous group fit and local baseline co-estimation
%   - Fallback paths: low-point fallback and group->individual fallback
%   - History recording (operation / model / nPeaks)
%   - fitRange option

    properties
        D_single          % pre-built FFT+picked single-peak nmrData
        D_overlap         % overlapping peaks requiring simultaneous fit
        D_baseline        % single peak with linear baseline
        overlapFreqs = [100, 112]
        overlapT2 = [0.03, 0.03]
        overlapAmps = [1.0, 0.8]
        freq_hz  = 200    % peak offset (Hz)
        T2       = 0.05   % relaxation time constant (s)
        bf       = 400    % base frequency (MHz)
        sw       = 4000   % sweep width (Hz)
        N        = 1024   % FID points
        baselineOffset = 0
        baselineSlope  = 0
    end

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
            addpath(fullfile(root, 'tests', 'util'));
        end
    end

    methods (TestMethodSetup)
        function buildSinglePeak(testCase)
            % Noise-free single Lorentzian — doFFT + pickPeaks
            d = TestHelpers.makeSyntheticSpectrum( ...
                'bf',      testCase.bf,  ...
                'sw',      testCase.sw,  ...
                'N',       testCase.N,   ...
                'freq_hz', testCase.freq_hz, ...
                'T2',      testCase.T2,  ...
                'doFFT',   true);
            d = nmr.processing.pickPeaks(d, 'minProm', 0.01);
            testCase.D_single = d;

            dOverlap = TestHelpers.makeSyntheticSpectrum( ...
                'bf',        400, ...
                'sw',        4000, ...
                'N',         4096, ...
                'freq_hz',   testCase.overlapFreqs, ...
                'T2',        testCase.overlapT2, ...
                'amplitude', testCase.overlapAmps, ...
                'doFFT',     true);
            dOverlap = nmr.processing.pickPeaks(dOverlap, 'minProm', 0.005);
            testCase.D_overlap = dOverlap;

            dBaseline = TestHelpers.makeSyntheticSpectrum( ...
                'bf',      testCase.bf,  ...
                'sw',      testCase.sw,  ...
                'N',       4096, ...
                'freq_hz', testCase.freq_hz, ...
                'T2',      testCase.T2,  ...
                'doFFT',   true);
            peakAmp = max(real(dBaseline.spec.data));
            testCase.baselineOffset = 0.05 * peakAmp;
            testCase.baselineSlope = 0.01 * peakAmp;
            baseline = testCase.baselineOffset + testCase.baselineSlope .* dBaseline.spec.ppm(:);
            dBaseline.spec.data = dBaseline.spec.data + complex(baseline, 0);
            dBaseline = nmr.processing.pickPeaks(dBaseline, 'minProm', 0.01);
            testCase.D_baseline = dBaseline;
        end
    end

    % =================================================================
    %  Error conditions
    % =================================================================
    methods (Test)
        function testFit_errorIfNotFT(testCase)
            d = TestHelpers.makeSyntheticSpectrum();   % doFFT=false
            testCase.verifyError( ...
                @() nmr.processing.fitPeaks(d), ...
                'nmr:processing:fitPeaks:notFT');
        end

        function testFit_errorIfNoPeaks(testCase)
            d = TestHelpers.makeSyntheticSpectrum('doFFT', true);
            % No pickPeaks call — peaks field absent
            testCase.verifyError( ...
                @() nmr.processing.fitPeaks(d), ...
                'nmr:processing:fitPeaks:noPeaks');
        end
    end

    % =================================================================
    %  Output field structure
    % =================================================================
    methods (Test)
        function testFit_lorentzian_outputFields(testCase)
            d = nmr.processing.fitPeaks(testCase.D_single, 'model', 'lorentzian');
            requiredFields = {'fit_model','fit_center','fit_height','fit_fwhm_ppm', ...
                'fit_fwhm_hz','fit_t2star','fit_r2','fit_area','fit_residuals', ...
                'fit_group','fit_baseline_offset','fit_baseline_slope'};
            for i = 1:numel(requiredFields)
                testCase.verifyTrue(isfield(d.peaks, requiredFields{i}), ...
                    sprintf('Missing field: peaks.%s', requiredFields{i}));
            end
        end

        function testFit_voigt_hasEtaField(testCase)
            d = nmr.processing.fitPeaks(testCase.D_single, 'model', 'voigt');
            testCase.verifyTrue(isfield(d.peaks, 'fit_eta'));
        end

        function testFit_lorentzian_noEtaField(testCase)
            % Lorentzian model must NOT add fit_eta to avoid confusion
            d = nmr.processing.fitPeaks(testCase.D_single, 'model', 'lorentzian');
            testCase.verifyFalse(isfield(d.peaks, 'fit_eta'));
        end

        function testFit_model_string_stored(testCase)
            d = nmr.processing.fitPeaks(testCase.D_single, 'model', 'lorentzian');
            testCase.verifyEqual(d.peaks.fit_model, 'lorentzian');
        end

        function testFit_residuals_is_cell(testCase)
            d = nmr.processing.fitPeaks(testCase.D_single);
            testCase.verifyClass(d.peaks.fit_residuals, 'cell');
        end
    end

    % =================================================================
    %  Single-peak Lorentzian fitting accuracy
    % =================================================================
    methods (Test)
        function testFit_lorentzian_center(testCase)
            % Fitted centre should match true ppm within 2 bins.
            % bin size = sw/(bf*N) = 4000/(400*1024) ≈ 0.00977 ppm; 2 bins ≈ 0.02 ppm
            d = nmr.processing.fitPeaks(testCase.D_single, 'model', 'lorentzian');
            expectedPpm = testCase.freq_hz / testCase.bf;  % 0.5 ppm
            testCase.verifyEqual(d.peaks.fit_center(1), expectedPpm, 'AbsTol', 0.02);
        end

        function testFit_lorentzian_fwhm_ppm(testCase)
            % Theoretical FWHM = 1/(pi*T2) Hz / bf.  RelTol 10% for discrete FFT.
            d = nmr.processing.fitPeaks(testCase.D_single, 'model', 'lorentzian');
            expectedFwhm_ppm = (1 / (pi * testCase.T2)) / testCase.bf;  % ~0.0159 ppm
            testCase.verifyEqual(d.peaks.fit_fwhm_ppm(1), expectedFwhm_ppm, 'RelTol', 0.10);
        end

        function testFit_lorentzian_fwhm_hz_consistency(testCase)
            % fit_fwhm_hz must equal fit_fwhm_ppm * bf (by definition)
            d = nmr.processing.fitPeaks(testCase.D_single, 'model', 'lorentzian');
            expected_hz = d.peaks.fit_fwhm_ppm(1) * testCase.bf;
            testCase.verifyEqual(d.peaks.fit_fwhm_hz(1), expected_hz, 'AbsTol', 1e-10);
        end

        function testFit_lorentzian_t2star(testCase)
            % T2* = 1/(pi * fwhm_hz).  RelTol 10% for discrete broadening.
            d = nmr.processing.fitPeaks(testCase.D_single, 'model', 'lorentzian');
            expectedT2star = testCase.T2;
            testCase.verifyEqual(d.peaks.fit_t2star(1), expectedT2star, 'RelTol', 0.10);
        end

        function testFit_lorentzian_t2star_formula(testCase)
            % fit_t2star = 1/(pi * fit_fwhm_hz)  (definitions must be consistent)
            d = nmr.processing.fitPeaks(testCase.D_single, 'model', 'lorentzian');
            expected = 1 / (pi * d.peaks.fit_fwhm_hz(1));
            testCase.verifyEqual(d.peaks.fit_t2star(1), expected, 'AbsTol', 1e-12);
        end

        function testFit_lorentzian_r2_highQuality(testCase)
            % Noise-free Lorentzian fitted with Lorentzian model: R^2 > 0.99
            d = nmr.processing.fitPeaks(testCase.D_single, 'model', 'lorentzian');
            testCase.verifyGreaterThan(d.peaks.fit_r2(1), 0.99);
        end

        function testFit_lorentzian_height_positive(testCase)
            d = nmr.processing.fitPeaks(testCase.D_single, 'model', 'lorentzian');
            testCase.verifyGreaterThan(d.peaks.fit_height(1), 0);
        end

        function testFit_lorentzian_area_formula(testCase)
            % Lorentzian area = fit_height * pi * fit_fwhm_ppm / 2 (analytical)
            d  = nmr.processing.fitPeaks(testCase.D_single, 'model', 'lorentzian');
            expected = d.peaks.fit_height(1) * pi * d.peaks.fit_fwhm_ppm(1) / 2;
            testCase.verifyEqual(d.peaks.fit_area(1), expected, 'AbsTol', 1e-10);
        end

        function testFit_lorentzian_area_positive(testCase)
            d = nmr.processing.fitPeaks(testCase.D_single, 'model', 'lorentzian');
            testCase.verifyGreaterThan(d.peaks.fit_area(1), 0);
        end
    end

    % =================================================================
    %  Two-peak case
    % =================================================================
    methods (Test)
        function testFit_twoPeaks_countK2(testCase)
            d = TestHelpers.makeSyntheticSpectrum( ...
                'bf',      400, 'sw', 4000, 'N', 2048, ...
                'freq_hz', [100, 300],  ...
                'T2',      [0.05, 0.05], ...
                'doFFT',   true);
            d = nmr.processing.pickPeaks(d, 'minProm', 0.01);
            d = nmr.processing.fitPeaks(d, 'model', 'lorentzian');
            testCase.verifyEqual(numel(d.peaks.fit_center), 2);
        end

        function testFit_twoPeaks_residualsCell_size(testCase)
            d = TestHelpers.makeSyntheticSpectrum( ...
                'bf',      400, 'sw', 4000, 'N', 2048, ...
                'freq_hz', [100, 300],  ...
                'T2',      [0.05, 0.05], ...
                'doFFT',   true);
            d = nmr.processing.pickPeaks(d, 'minProm', 0.01);
            d = nmr.processing.fitPeaks(d, 'model', 'lorentzian');
            testCase.verifyEqual(numel(d.peaks.fit_residuals), 2);
        end

        function testFit_overlapAuto_groupsPeaksTogether(testCase)
            d = nmr.processing.fitPeaks(testCase.D_overlap, 'model', 'lorentzian');
            testCase.verifyEqual(numel(unique(d.peaks.fit_group)), 1);
            testCase.verifyEqual(numel(d.peaks.fit_center), 2);
        end

        function testFit_overlapAuto_beatsIndividualR2(testCase)
            dAuto = nmr.processing.fitPeaks(testCase.D_overlap, ...
                'model', 'lorentzian', 'baselineModel', 'none');
            dInd = nmr.processing.fitPeaks(testCase.D_overlap, ...
                'model', 'lorentzian', 'fitMode', 'individual', 'baselineModel', 'none');
            testCase.verifyGreaterThan(mean(dAuto.peaks.fit_r2), mean(dInd.peaks.fit_r2));
        end

        function testFit_overlapAuto_centersNearTruth(testCase)
            d = nmr.processing.fitPeaks(testCase.D_overlap, 'model', 'lorentzian', 'baselineModel', 'none');
            expected = sort(testCase.overlapFreqs ./ testCase.bf).';
            actual = sort(d.peaks.fit_center(:));
            testCase.verifyEqual(actual, expected, 'AbsTol', 0.01);
        end

        function testFit_overlapAuto_heightRatioNearTruth(testCase)
            d = nmr.processing.fitPeaks(testCase.D_overlap, 'model', 'lorentzian', 'baselineModel', 'none');
            [centers, order] = sort(d.peaks.fit_center(:)); %#ok<ASGLU>
            ratioActual = d.peaks.fit_height(order(1)) / d.peaks.fit_height(order(2));
            ratioExpected = testCase.overlapAmps(1) / testCase.overlapAmps(2);
            testCase.verifyEqual(ratioActual, ratioExpected, 'RelTol', 0.15);
        end

        function testFit_overlapAuto_fwhmNearTruth(testCase)
            d = nmr.processing.fitPeaks(testCase.D_overlap, 'model', 'lorentzian', 'baselineModel', 'none');
            expected = (1 ./ (pi * testCase.overlapT2)) ./ testCase.bf;
            actual = sort(d.peaks.fit_fwhm_ppm(:));
            testCase.verifyEqual(actual, sort(expected(:)), 'RelTol', 0.15);
        end

        function testFit_overlapAuto_areaRatioNearTruth(testCase)
            d = nmr.processing.fitPeaks(testCase.D_overlap, 'model', 'lorentzian', 'baselineModel', 'none');
            [~, order] = sort(d.peaks.fit_center(:));
            ratioActual = d.peaks.fit_area(order(1)) / d.peaks.fit_area(order(2));
            ratioExpected = testCase.overlapAmps(1) / testCase.overlapAmps(2);
            testCase.verifyEqual(ratioActual, ratioExpected, 'RelTol', 0.20);
        end
    end

    % =================================================================
    %  Voigt model
    % =================================================================
    methods (Test)
        function testFit_voigt_center(testCase)
            d = nmr.processing.fitPeaks(testCase.D_single, 'model', 'voigt');
            expectedPpm = testCase.freq_hz / testCase.bf;
            testCase.verifyEqual(d.peaks.fit_center(1), expectedPpm, 'AbsTol', 0.02);
        end

        function testFit_voigt_etaRange(testCase)
            d = nmr.processing.fitPeaks(testCase.D_single, 'model', 'voigt');
            testCase.verifyGreaterThanOrEqual(d.peaks.fit_eta(1), 0);
            testCase.verifyLessThanOrEqual(d.peaks.fit_eta(1), 1);
        end

        function testFit_voigt_highEtaOnLorentzian(testCase)
            % A pure Lorentzian input → Voigt fit should give eta > 0.5
            % (Lorentzian-dominated)
            d = nmr.processing.fitPeaks(testCase.D_single, 'model', 'voigt');
            testCase.verifyGreaterThan(d.peaks.fit_eta(1), 0.5);
        end

        function testFit_voigt_r2_highQuality(testCase)
            d = nmr.processing.fitPeaks(testCase.D_single, 'model', 'voigt');
            testCase.verifyGreaterThan(d.peaks.fit_r2(1), 0.99);
        end

        function testFit_voigt_height_positive(testCase)
            d = nmr.processing.fitPeaks(testCase.D_single, 'model', 'voigt');
            testCase.verifyGreaterThan(d.peaks.fit_height(1), 0);
        end

        function testFit_voigt_area_positive(testCase)
            d = nmr.processing.fitPeaks(testCase.D_single, 'model', 'voigt');
            testCase.verifyGreaterThan(d.peaks.fit_area(1), 0);
        end
    end

    % =================================================================
    %  History recording
    % =================================================================
    methods (Test)
        function testFit_historyRecorded(testCase)
            d = nmr.processing.fitPeaks(testCase.D_single);
            ops = {d.proc.history.operation};
            testCase.verifyTrue(any(strcmp(ops, 'fitPeaks')));
        end

        function testFit_modelInHistory(testCase)
            d = nmr.processing.fitPeaks(testCase.D_single, 'model', 'voigt');
            ops = {d.proc.history.operation};
            idx = find(strcmp(ops, 'fitPeaks'), 1, 'last');
            testCase.verifyEqual(d.proc.history(idx).params.model, 'voigt');
        end

        function testFit_nPeaksInHistory(testCase)
            d = nmr.processing.fitPeaks(testCase.D_single);
            ops = {d.proc.history.operation};
            idx = find(strcmp(ops, 'fitPeaks'), 1, 'last');
            testCase.verifyEqual(d.proc.history(idx).params.nPeaks, 1);
        end

        function testFit_historyStoresModeAndBaseline(testCase)
            d = nmr.processing.fitPeaks(testCase.D_single, ...
                'fitMode', 'individual', 'baselineModel', 'constant');
            ops = {d.proc.history.operation};
            idx = find(strcmp(ops, 'fitPeaks'), 1, 'last');
            testCase.verifyEqual(d.proc.history(idx).params.fitMode, 'individual');
            testCase.verifyEqual(d.proc.history(idx).params.baselineModel, 'constant');
        end

        function testFit_historyStoresActualGroupsAfterFallback(testCase)
            d = testCase.makeLowPointTwoPeakCase_();
            d = nmr.processing.fitPeaks(d, 'model', 'lorentzian', 'fitMode', 'auto', ...
                'baselineModel', 'none', 'fitRange', 0.2);
            ops = {d.proc.history.operation};
            idx = find(strcmp(ops, 'fitPeaks'), 1, 'last');
            testCase.verifyEqual(d.proc.history(idx).params.nGroups, 2);
        end
    end

    % =================================================================
    %  fitRange option
    % =================================================================
    methods (Test)
        function testFit_explicitFitRange_works(testCase)
            % With an explicit 0.1 ppm half-window the fit should still succeed
            d = nmr.processing.fitPeaks(testCase.D_single, 'fitRange', 0.1);
            testCase.verifyGreaterThan(d.peaks.fit_r2(1), 0.95);
        end

        function testFit_linearBaseline_recoversSlope(testCase)
            d = nmr.processing.fitPeaks(testCase.D_baseline, ...
                'model', 'lorentzian', 'baselineModel', 'linear');
            testCase.verifyEqual(d.peaks.fit_baseline_slope(1), testCase.baselineSlope, 'RelTol', 0.20);
        end

        function testFit_linearBaseline_preservesCenter(testCase)
            d = nmr.processing.fitPeaks(testCase.D_baseline, ...
                'model', 'lorentzian', 'baselineModel', 'linear');
            expectedPpm = testCase.freq_hz / testCase.bf;
            testCase.verifyEqual(d.peaks.fit_center(1), expectedPpm, 'AbsTol', 0.02);
        end

        function testFit_fallbackLowPoint_usesPickEstimates(testCase)
            d = testCase.makeLowPointSinglePeakCase_();
            ppmExpected = d.peaks.ppm(1);
            heightExpected = d.peaks.height(1);
            widthExpected = d.peaks.width(1);

            d = nmr.processing.fitPeaks(d, 'model', 'lorentzian', 'baselineModel', 'linear', 'fitRange', 0.2);
            testCase.verifyEqual(d.peaks.fit_center(1), ppmExpected, 'AbsTol', 1e-12);
            testCase.verifyEqual(d.peaks.fit_height(1), heightExpected, 'AbsTol', 1e-12);
            testCase.verifyEqual(d.peaks.fit_fwhm_ppm(1), widthExpected, 'AbsTol', 1e-12);
        end

        function testFit_fallbackLowPoint_setsNaNR2AndEmptyResiduals(testCase)
            d = testCase.makeLowPointSinglePeakCase_();
            d = nmr.processing.fitPeaks(d, 'model', 'lorentzian', 'baselineModel', 'linear', 'fitRange', 0.2);
            testCase.verifyTrue(isnan(d.peaks.fit_r2(1)));
            testCase.verifyEmpty(d.peaks.fit_residuals{1});
        end

        function testFit_fallbackLowPoint_voigtSetsEtaHalf(testCase)
            d = testCase.makeLowPointSinglePeakCase_();
            d = nmr.processing.fitPeaks(d, 'model', 'voigt', 'baselineModel', 'linear', 'fitRange', 0.2);
            testCase.verifyEqual(d.peaks.fit_eta(1), 0.5, 'AbsTol', 1e-12);
        end

        function testFit_groupFallback_degradesToIndividualFits(testCase)
            d = testCase.makeLowPointTwoPeakCase_();
            d = nmr.processing.fitPeaks(d, 'model', 'lorentzian', 'fitMode', 'auto', ...
                'baselineModel', 'none', 'fitRange', 0.2);
            testCase.verifyEqual(numel(unique(d.peaks.fit_group)), 2);
            testCase.verifyEqual(numel(d.peaks.fit_center), 2);
            testCase.verifyFalse(any(isnan(d.peaks.fit_center)));
        end
    end

    methods (Access = private)
        function d = makeLowPointSinglePeakCase_(testCase)
            d = TestHelpers.makeSyntheticSpectrum( ...
                'bf', testCase.bf, 'sw', testCase.sw, 'N', 5, ...
                'freq_hz', testCase.freq_hz, 'T2', testCase.T2, 'doFFT', true);
            peakIdx = find(real(d.spec.data) == max(real(d.spec.data)), 1, 'first');
            d.peaks.ppm = d.spec.ppm(peakIdx);
            d.peaks.hz = d.spec.hz(peakIdx);
            d.peaks.height = real(d.spec.data(peakIdx));
            d.peaks.width = 0.02;
        end

        function d = makeLowPointTwoPeakCase_(testCase)
            d = TestHelpers.makeSyntheticSpectrum( ...
                'bf', testCase.bf, 'sw', testCase.sw, 'N', 6, ...
                'freq_hz', testCase.overlapFreqs, 'T2', testCase.overlapT2, ...
                'amplitude', testCase.overlapAmps, 'doFFT', true);

            [~, idxSorted] = maxk(real(d.spec.data), 2);
            idxSorted = sort(idxSorted(:), 'ascend');
            d.peaks.ppm = d.spec.ppm(idxSorted);
            d.peaks.hz = d.spec.hz(idxSorted);
            d.peaks.height = real(d.spec.data(idxSorted));
            d.peaks.width = repmat(0.02, 2, 1);
        end
    end

end
