classdef TestEstimateSNR < matlab.unittest.TestCase
% TestEstimateSNR - Unit tests for nmr.processing.estimateSNR (1D)

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
        end
    end

    methods (Test)

        %% --- Error handling ---

        function testRejectsNotFT(testCase)
            d = makeSpec1D(256, 0);
            d.proc.isFT = false;
            testCase.verifyError( ...
                @() nmr.processing.estimateSNR(d), ...
                'nmr:processing:estimateSNR:notFT');
        end

        function testRejectsBadNoiseRegion(testCase)
            % noiseRegion outside ppm axis [0, 10] → fewer than 4 points
            d = makeSpec1D(256, 0);
            testCase.verifyError( ...
                @() nmr.processing.estimateSNR(d, 'noiseRegion', [100 200]), ...
                'nmr:processing:estimateSNR:badNoiseRegion');
        end

        %% --- Basic output structure ---

        function testOutputFields(testCase)
            rng(1);
            d = makeSpec1D(256, 0.1);
            out = nmr.processing.estimateSNR(d);
            testCase.verifyTrue(isfield(out.proc, 'snr'));
            testCase.verifyTrue(isfield(out.proc, 'snr_sigma'));
            testCase.verifyTrue(isfield(out.proc, 'snr_threshold'));
            testCase.verifyTrue(isfield(out.proc, 'snr_noise_region'));
        end

        function testNoiseRegionFields(testCase)
            rng(2);
            d = makeSpec1D(256, 0.1);
            out = nmr.processing.estimateSNR(d);
            nr = out.proc.snr_noise_region;
            testCase.verifyTrue(isfield(nr, 'ppm_min'));
            testCase.verifyTrue(isfield(nr, 'ppm_max'));
            testCase.verifyTrue(isfield(nr, 'n_points'));
            testCase.verifyGreaterThanOrEqual(nr.n_points, 4);
        end

        function testNoiseRegionPpmInAxis(testCase)
            rng(3);
            d = makeSpec1D(512, 0.1);
            out = nmr.processing.estimateSNR(d);
            nr = out.proc.snr_noise_region;
            testCase.verifyGreaterThanOrEqual(nr.ppm_min, min(d.spec.ppm));
            testCase.verifyLessThanOrEqual(nr.ppm_max,    max(d.spec.ppm));
        end

        function testProducesPositiveSNR(testCase)
            rng(4);
            d = makeSpec1D(256, 1.0);
            out = nmr.processing.estimateSNR(d);
            testCase.verifyTrue(out.proc.snr > 0);
        end

        %% --- SNR accuracy ---

        function testSNRAccuracyKnownPeak(testCase)
            % Peak amplitude A, noise sigma N → expected SNR ≈ A/N (±50%).
            % Peak placed at center; noise measured from outermost 5%.
            rng(42);
            N           = 1024;
            sigma_noise = 0.1;
            peak_amp    = 10.0;
            expectedSNR = peak_amp / sigma_noise;  % = 100
            d = makeSpec1D(N, sigma_noise);
            center = round(N/2);
            idx    = (1:N)';
            d.spec.data = d.spec.data + ...
                peak_amp * exp(-((idx - center).^2) / 64);
            out = nmr.processing.estimateSNR(d);
            testCase.verifyGreaterThanOrEqual(out.proc.snr, expectedSNR * 0.5);
            testCase.verifyLessThanOrEqual(out.proc.snr,    expectedSNR * 1.5);
        end

        function testSNRScalesWithPeakHeight(testCase)
            % Doubling peak height should roughly double SNR (factor in [1.2, 2.8]).
            % Both spectra share the SAME noise realisation so the ratio is
            % determined only by peak height, removing seed-dependent flakiness.
            rng(5);
            N = 512;
            sigma_noise = 0.1;
            center = round(N/2);
            idx    = (1:N)';
            d_base = makeSpec1D(N, sigma_noise);   % single noise draw
            d1 = d_base;
            d2 = d_base;
            d1.spec.data = d_base.spec.data + 5.0  * exp(-((idx - center).^2) / 64);
            d2.spec.data = d_base.spec.data + 10.0 * exp(-((idx - center).^2) / 64);
            out1 = nmr.processing.estimateSNR(d1);
            out2 = nmr.processing.estimateSNR(d2);
            ratio = out2.proc.snr / out1.proc.snr;
            testCase.verifyGreaterThan(ratio, 1.2);
            testCase.verifyLessThan(ratio, 2.8);
        end

        %% --- Nucleus-aware threshold ---

        function testThreshold1H(testCase)
            d = makeSpec1D(256, 0);
            d.params.nucleus = '1H';
            out = nmr.processing.estimateSNR(d);
            testCase.verifyEqual(out.proc.snr_threshold, 10);
        end

        function testThreshold13C(testCase)
            d = makeSpec1D(256, 0);
            d.params.nucleus = '13C';
            out = nmr.processing.estimateSNR(d);
            testCase.verifyEqual(out.proc.snr_threshold, 5);
        end

        function testThresholdOther(testCase)
            d = makeSpec1D(256, 0);
            d.params.nucleus = '31P';
            out = nmr.processing.estimateSNR(d);
            testCase.verifyEqual(out.proc.snr_threshold, 3);
        end

        function testThresholdOverride(testCase)
            d = makeSpec1D(256, 0);
            out = nmr.processing.estimateSNR(d, 'threshold', 42);
            testCase.verifyEqual(out.proc.snr_threshold, 42);
        end

        %% --- All-zero noise ---

        function testAllZeroNoiseGivesInf(testCase)
            % sigma = 0 → SNR defined as Inf
            d = makeSpec1D(256, 0);
            out = nmr.processing.estimateSNR(d);
            testCase.verifyEqual(out.proc.snr, Inf);
        end

        %% --- Custom noiseRegion ---

        function testCustomNoiseRegionUsed(testCase)
            rng(6);
            d = makeSpec1D(512, 0.2);
            ppmMax   = max(d.spec.ppm);
            noiseRng = [ppmMax * 0.85, ppmMax];
            out = nmr.processing.estimateSNR(d, 'noiseRegion', noiseRng);
            testCase.verifyTrue(out.proc.snr > 0);
            testCase.verifyGreaterThanOrEqual( ...
                out.proc.snr_noise_region.ppm_min, noiseRng(1) - 0.01);
        end

        %% --- noiseFrac parameter ---

        function testNoiseFracLarger(testCase)
            % Larger noiseFrac → more noise points used
            rng(7);
            d1 = makeSpec1D(512, 0.1);
            d2 = makeSpec1D(512, 0.1);
            out1 = nmr.processing.estimateSNR(d1, 'noiseFrac', 0.05);
            out2 = nmr.processing.estimateSNR(d2, 'noiseFrac', 0.10);
            testCase.verifyGreaterThan( ...
                out2.proc.snr_noise_region.n_points, ...
                out1.proc.snr_noise_region.n_points);
        end

        %% --- MAD outlier exclusion (B2/B3 equivalent for 1D) ---

        function testMADOutlierExclusionPreservesSNR(testCase)
            % Inject a 50-sigma spike at the noise-region end (high-ppm end).
            % MAD-based outlier exclusion should suppress the spike and keep
            % the SNR estimate close to the clean case.
            % Criterion: SNR_spiked / SNR_clean in [0.5, 2.0].
            rng(99);
            N          = 1024;
            sigma_true = 0.1;
            peak_amp   = 10.0;
            d = makeSpec1D(N, sigma_true);
            center = round(N/2);
            idx    = (1:N)';
            d.spec.data = d.spec.data + ...
                peak_amp * exp(-((idx - center).^2) / 64);

            % Spike at index 1 (ppm = 10, inside high-end noise region)
            d_spike = d;
            d_spike.spec.data(1) = real(d_spike.spec.data(1)) + 50 * sigma_true;

            out_clean = nmr.processing.estimateSNR(d);
            out_spike = nmr.processing.estimateSNR(d_spike);

            ratio = out_spike.proc.snr / out_clean.proc.snr;
            testCase.verifyGreaterThan(ratio, 0.5, ...
                'MAD exclusion should prevent spike from collapsing SNR (ratio > 0.5)');
            testCase.verifyLessThan(ratio, 2.0, ...
                'MAD exclusion should keep SNR ratio under 2.0 after spike injection');
        end

        %% --- C2: proc.history ---

        function testHistoryAppended(testCase)
            % estimateSNR must append an entry to proc.history.
            rng(10);
            d = makeSpec1D(256, 0.1);
            out = nmr.processing.estimateSNR(d);
            testCase.verifyFalse(isempty(out.proc.history));
            ops = {out.proc.history.operation};
            testCase.verifyTrue(any(strcmp(ops, 'estimateSNR')));
        end

        function testHistorySnrRecorded(testCase)
            % The history entry must carry the computed SNR value.
            rng(11);
            d = makeSpec1D(256, 0.1);
            out = nmr.processing.estimateSNR(d);
            idx = find(strcmp({out.proc.history.operation}, 'estimateSNR'), 1, 'last');
            testCase.verifyEqual(out.proc.history(idx).params.snr, out.proc.snr);
        end

    end
end

%% ====================================================================
%  Local helper: create minimal post-FFT 1D nmrData
%% ====================================================================
function d = makeSpec1D(nPts, sigma)
% makeSpec1D  Create a minimal 1D nmrData struct in post-FFT state.
%   nPts  - number of spectral points
%   sigma - Gaussian noise standard deviation (0 = pure zeros)
    if sigma > 0
        d_re = sigma * randn(nPts, 1);
        d_im = sigma * randn(nPts, 1);
        spec = complex(d_re, d_im);
    else
        spec = zeros(nPts, 1);
    end

    d.raw.fid   = zeros(nPts, 1);
    d.raw.dim   = 1;
    d.raw.time  = linspace(0, nPts/4000, nPts)';

    d.spec.data = spec;
    d.spec.ppm  = linspace(10, 0, nPts)';
    d.spec.hz   = linspace(4000, 0, nPts)';

    d.params.bf      = 400.0;
    d.params.sw_hz   = 4000.0;
    d.params.npts    = nPts;
    d.params.nucleus = '1H';
    d.params.ref_ppm = 0;

    d.proc.isFT     = true;
    d.proc.isPhased = false;
    d.proc.ph0      = 0;
    d.proc.ph1      = 0;
    d.proc.history  = struct([]);

    d.info.vendor      = 'Test';
    d.info.source_path = '';
    d.info.orig_header = struct();
end
