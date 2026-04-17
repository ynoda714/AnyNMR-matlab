classdef TestEstimateSNR2D < matlab.unittest.TestCase
% TestEstimateSNR2D - Unit tests for nmr.processing.estimateSNR2D

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
        end
    end

    methods (Test)

        %% --- Error handling ---

        function testRejectsNot2D(testCase)
            d = makeSpec2D(64, 32, 0);
            d.raw.dim = 1;
            testCase.verifyError( ...
                @() nmr.processing.estimateSNR2D(d), ...
                'nmr:processing:estimateSNR2D:not2D');
        end

        function testRejectsNotFT(testCase)
            d = makeSpec2D(64, 32, 0);
            d.proc.isFT = false;
            testCase.verifyError( ...
                @() nmr.processing.estimateSNR2D(d), ...
                'nmr:processing:estimateSNR2D:notFT');
        end

        function testRejectsBadNoiseRegionF2(testCase)
            d = makeSpec2D(64, 32, 0);
            % ppm range 100–200 doesn't overlap with [10, 0] ppm axis
            testCase.verifyError( ...
                @() nmr.processing.estimateSNR2D(d, 'noiseRegion', [100 200]), ...
                'nmr:processing:estimateSNR2D:badNoiseRegion');
        end

        function testRejectsBadNoiseRegionF1(testCase)
            d = makeSpec2D(64, 32, 0);
            testCase.verifyError( ...
                @() nmr.processing.estimateSNR2D(d, 'noiseRegion_f1', [100 200]), ...
                'nmr:processing:estimateSNR2D:badNoiseRegionF1');
        end

        %% --- Basic output structure ---

        function testProducesPositiveSNR(testCase)
            rng(1);
            d = makeSpec2D(64, 32, 1.0);
            out = nmr.processing.estimateSNR2D(d);
            testCase.verifyTrue(isfield(out.proc, 'snr'));
            testCase.verifyTrue(out.proc.snr > 0);
        end

        function testOutputFields(testCase)
            rng(2);
            d = makeSpec2D(64, 32, 1.0);
            out = nmr.processing.estimateSNR2D(d);
            testCase.verifyTrue(isfield(out.proc, 'snr'));
            testCase.verifyTrue(isfield(out.proc, 'snr_sigma'));
            testCase.verifyTrue(isfield(out.proc, 'snr_threshold'));
            testCase.verifyTrue(isfield(out.proc, 'snr_noise_region'));
        end

        function testNoiseRegionFields(testCase)
            rng(3);
            d = makeSpec2D(64, 32, 1.0);
            out = nmr.processing.estimateSNR2D(d);
            nr = out.proc.snr_noise_region;
            testCase.verifyTrue(isfield(nr, 'ppm_min'));
            testCase.verifyTrue(isfield(nr, 'ppm_max'));
            testCase.verifyTrue(isfield(nr, 'ppm_min_f1'));
            testCase.verifyTrue(isfield(nr, 'ppm_max_f1'));
            testCase.verifyTrue(isfield(nr, 'n_points'));
            testCase.verifyTrue(nr.n_points >= 4);
        end

        function testNoiseRegionPpmInAxis(testCase)
            % Noise region ppm values should lie within the spectrum axes
            rng(4);
            d = makeSpec2D(128, 64, 1.0);
            out = nmr.processing.estimateSNR2D(d);
            nr = out.proc.snr_noise_region;
            ppmF2 = d.spec.ppm;
            ppmF1 = d.spec.ppm_f1;
            testCase.verifyGreaterThanOrEqual(nr.ppm_min, min(ppmF2));
            testCase.verifyLessThanOrEqual(nr.ppm_max,    max(ppmF2));
            testCase.verifyGreaterThanOrEqual(nr.ppm_min_f1, min(ppmF1));
            testCase.verifyLessThanOrEqual(nr.ppm_max_f1,    max(ppmF1));
        end

        %% --- SNR accuracy ---

        function testSNRAccuracyKnownPeak(testCase)
            % Place a peak with amplitude A onto Gaussian noise with sigma N.
            % Expected SNR ≈ A / N (corner noise std ≈ N).
            % Tolerance: ±50% (finite sample statistics of corner region).
            rng(42);
            nF2 = 256; nF1 = 128;
            sigma_noise = 0.1;
            peak_amp    = 10.0;
            expectedSNR = peak_amp / sigma_noise;   % = 100

            d = makeSpec2D(nF2, nF1, sigma_noise);
            % Add a Gaussian-shaped peak near center (not in corners)
            [cgx, cgy] = meshgrid(1:nF1, 1:nF2);
            cx = round(nF1/2); cy = round(nF2/2);
            d.spec.data = d.spec.data + ...
                peak_amp * exp(-((cgy-cy).^2/16 + (cgx-cx).^2/9));

            out = nmr.processing.estimateSNR2D(d);
            snrLo = expectedSNR * 0.5;
            snrHi = expectedSNR * 1.5;
            testCase.verifyGreaterThanOrEqual(out.proc.snr, snrLo);
            testCase.verifyLessThanOrEqual(out.proc.snr,    snrHi);
        end

        function testSNRScalesWithPeakHeight(testCase)
            % Doubling peak height should roughly double SNR
            rng(5);
            sigma_noise = 0.1;
            nF2 = 128; nF1 = 64;

            d1 = makeSpec2D(nF2, nF1, sigma_noise);
            d2 = makeSpec2D(nF2, nF1, sigma_noise);
            cx = round(nF1/2); cy = round(nF2/2);
            [cgx, cgy] = meshgrid(1:nF1, 1:nF2);
            peak1 = 5.0 * exp(-((cgy-cy).^2/9 + (cgx-cx).^2/4));
            peak2 = 10.0 * exp(-((cgy-cy).^2/9 + (cgx-cx).^2/4));
            d1.spec.data = d1.spec.data + peak1;
            d2.spec.data = d2.spec.data + peak2;

            out1 = nmr.processing.estimateSNR2D(d1);
            out2 = nmr.processing.estimateSNR2D(d2);
            % snr2 / snr1 should be ≈ 2 (within ±40%)
            ratio = out2.proc.snr / out1.proc.snr;
            testCase.verifyGreaterThan(ratio, 1.2);
            testCase.verifyLessThan(ratio, 2.8);
        end

        %% --- Nucleus-aware threshold ---

        function testThreshold1H(testCase)
            d = makeSpec2D(64, 32, 0);
            d.params.nucleus = '1H';
            out = nmr.processing.estimateSNR2D(d);
            testCase.verifyEqual(out.proc.snr_threshold, 10);
        end

        function testThreshold13C(testCase)
            d = makeSpec2D(64, 32, 0);
            d.params.nucleus = '13C';
            out = nmr.processing.estimateSNR2D(d);
            testCase.verifyEqual(out.proc.snr_threshold, 5);
        end

        function testThresholdOther(testCase)
            d = makeSpec2D(64, 32, 0);
            d.params.nucleus = '31P';
            out = nmr.processing.estimateSNR2D(d);
            testCase.verifyEqual(out.proc.snr_threshold, 3);
        end

        function testThresholdOverride(testCase)
            d = makeSpec2D(64, 32, 0);
            out = nmr.processing.estimateSNR2D(d, 'threshold', 42);
            testCase.verifyEqual(out.proc.snr_threshold, 42);
        end

        %% --- All-zero noise corner ---

        function testAllZeroNoiseGivesInf(testCase)
            % If spec.data is all-zero, sigma = 0, SNR should be Inf
            d = makeSpec2D(64, 32, 0);
            out = nmr.processing.estimateSNR2D(d);
            testCase.verifyEqual(out.proc.snr, Inf);
        end

        %% --- Custom noise region ---

        function testCustomNoiseRegionF2(testCase)
            rng(6);
            d = makeSpec2D(128, 64, 0.2);
            % Use explicit F2 noise region in high-ppm end
            noiseRng = sort([max(d.spec.ppm)*0.85, max(d.spec.ppm)]);
            out = nmr.processing.estimateSNR2D(d, 'noiseRegion', noiseRng);
            testCase.verifyTrue(out.proc.snr > 0);
            testCase.verifyGreaterThanOrEqual(out.proc.snr_noise_region.ppm_min, noiseRng(1) - 0.01);
        end

        function testCustomNoiseRegionF1(testCase)
            rng(7);
            d = makeSpec2D(128, 64, 0.2);
            noiseRng_f1 = sort([max(d.spec.ppm_f1)*0.85, max(d.spec.ppm_f1)]);
            out = nmr.processing.estimateSNR2D(d, 'noiseRegion_f1', noiseRng_f1);
            testCase.verifyTrue(out.proc.snr > 0);
            testCase.verifyGreaterThanOrEqual( ...
                out.proc.snr_noise_region.ppm_min_f1, noiseRng_f1(1) - 0.01);
        end

        %% --- noiseFrac parameter ---

        function testNoiseFracLarger(testCase)
            % Larger noiseFrac → more noise points
            rng(8);
            d1 = makeSpec2D(128, 64, 0.1);
            d2 = makeSpec2D(128, 64, 0.1);
            out1 = nmr.processing.estimateSNR2D(d1, 'noiseFrac', 0.05);
            out2 = nmr.processing.estimateSNR2D(d2, 'noiseFrac', 0.10);
            testCase.verifyGreaterThan( ...
                out2.proc.snr_noise_region.n_points, ...
                out1.proc.snr_noise_region.n_points);
        end

        %% --- B1: tooFewNoisePoints error ---

        function testTooFewNoisePointsError(testCase)
            % A 2×1 spectrum: rowMask has 2 rows, colMask has 1 col →
            % noiseRaw has 2 elements (< 4), triggering tooFewNoisePoints.
            d = makeSpec2D(2, 1, 0.1);
            testCase.verifyError( ...
                @() nmr.processing.estimateSNR2D(d), ...
                'nmr:processing:estimateSNR2D:tooFewNoisePoints');
        end

        %% --- B3: MAD outlier exclusion ---

        function testMADOutlierExclusionPreservesSNR(testCase)
            % Inject a 50-sigma spike inside the corner noise region.
            % MAD-based outlier exclusion should suppress the spike and keep
            % the SNR estimate close to the clean case.
            % Criterion: SNR_spiked / SNR_clean in [0.5, 2.0].
            rng(99);
            nF2 = 128; nF1 = 64;
            sigma_true = 0.1;
            peak_amp   = 10.0;
            d = makeSpec2D(nF2, nF1, sigma_true);
            [cgx, cgy] = meshgrid(1:nF1, 1:nF2);
            cx = round(nF1/2); cy = round(nF2/2);
            d.spec.data = d.spec.data + ...
                peak_amp * exp(-((cgy-cy).^2/9 + (cgx-cx).^2/4));

            % Spike at top-left corner (inside noise region)
            d_spike = d;
            d_spike.spec.data(1, 1) = real(d_spike.spec.data(1, 1)) + 50 * sigma_true;

            out_clean = nmr.processing.estimateSNR2D(d);
            out_spike = nmr.processing.estimateSNR2D(d_spike);

            ratio = out_spike.proc.snr / out_clean.proc.snr;
            testCase.verifyGreaterThan(ratio, 0.5, ...
                'MAD exclusion should prevent spike from collapsing SNR (ratio > 0.5)');
            testCase.verifyLessThan(ratio, 2.0, ...
                'MAD exclusion should keep SNR ratio under 2.0 after spike injection');
        end

        %% --- C2: proc.history ---

        function testHistoryAppended(testCase)
            % estimateSNR2D must append an entry to proc.history.
            rng(10);
            d = makeSpec2D(64, 32, 0.1);
            out = nmr.processing.estimateSNR2D(d);
            testCase.verifyFalse(isempty(out.proc.history));
            ops = {out.proc.history.operation};
            testCase.verifyTrue(any(strcmp(ops, 'estimateSNR2D')));
        end

        function testHistorySnrRecorded(testCase)
            % The history entry must carry the computed SNR value.
            rng(11);
            d = makeSpec2D(64, 32, 0.1);
            out = nmr.processing.estimateSNR2D(d);
            idx = find(strcmp({out.proc.history.operation}, 'estimateSNR2D'), 1, 'last');
            testCase.verifyEqual(out.proc.history(idx).params.snr, out.proc.snr);
        end

    end
end

%% ====================================================================
%  Local helper: create minimal post-FFT nmrData for 2D SNR tests
%  ====================================================================
function d = makeSpec2D(nF2, nF1, sigma)
% makeSpec2D  Create a minimal 2D nmrData struct (post-FFT state).
%   nF2   - number of F2 (row) points
%   nF1   - number of F1 (column) points
%   sigma - Gaussian noise standard deviation (0 = pure zeros)
    if sigma > 0
        d_re = sigma * randn(nF2, nF1);
        d_im = sigma * randn(nF2, nF1);
        spec = complex(d_re, d_im);
    else
        spec = zeros(nF2, nF1);
    end

    d.raw.fid   = zeros(nF2, 1);  % placeholder
    d.raw.dim   = 2;
    d.raw.time  = linspace(0, nF2/4000, nF2)';

    d.spec.data    = spec;
    d.spec.ppm     = linspace(10, 0, nF2)';
    d.spec.hz      = linspace(4000, 0, nF2)';
    d.spec.ppm_f1  = linspace(10, 0, nF1)';
    d.spec.hz_f1   = linspace(4000, 0, nF1)';

    d.params.bf        = 400.0;
    d.params.sw_hz     = 4000.0;
    d.params.npts      = nF2;
    d.params.nucleus   = '1H';
    d.params.ref_ppm   = 0;
    d.params.bf_f1     = 400.0;
    d.params.sw_hz_f1  = 4000.0;
    d.params.npts_f1   = nF1;
    d.params.nucleus_f1 = '1H';
    d.params.ref_ppm_f1 = 0;

    d.proc.isFT     = true;
    d.proc.isPhased = false;
    d.proc.ph0      = 0;
    d.proc.ph1      = 0;
    d.proc.history  = struct([]);

    d.info.vendor      = 'Test';
    d.info.source_path = '';
    d.info.orig_header = struct();
end
