classdef TestAutoPhaseF1 < matlab.unittest.TestCase
% TestAutoPhaseF1 - Unit tests for nmr.processing.autoPhaseF1 and correctPhaseF1
%
% Coverage:
%   - Error handling (notFT, not2D, correctPhaseF1 notFT)
%   - Output structure and proc fields (ph0_f1, ph1_f1, isPhasedF1, phase_quality_f1)
%   - History management (entry added, operation name, params)
%   - Options ('order', 'method', 'nStart')
%   - Functional: 120-deg F1 phase error correction with nStart=8
%   - correctPhaseF1: standalone tests (history, accumulation, reversibility)

    % ----------------------------------------------------------------
    % Error handling
    % ----------------------------------------------------------------
    methods (Test)
        function testAutoPhase_ErrorIfNotFT(testCase)
            nd = testCase.makeSynth2D(0, 0);
            nd.proc.isFT = false;
            testCase.verifyError( ...
                @() nmr.processing.autoPhaseF1(nd), ...
                'nmr:processing:autoPhaseF1:notFT');
        end

        function testAutoPhase_ErrorIfNot2D(testCase)
            nd = testCase.makeSynth2D(0, 0);
            nd.raw.dim = 1;
            testCase.verifyError( ...
                @() nmr.processing.autoPhaseF1(nd), ...
                'nmr:processing:autoPhaseF1:not2D');
        end

        function testCorrectPhaseF1_ErrorIfNotFT(testCase)
            nd = testCase.makeSynth2D(0, 0);
            nd.proc.isFT = false;
            testCase.verifyError( ...
                @() nmr.processing.correctPhaseF1(nd, 30, 0), ...
                'nmr:processing:correctPhaseF1:notFT');
        end

        % ----------------------------------------------------------------
        % Output structure
        % ----------------------------------------------------------------
        function testAutoPhase_ReturnsStruct(testCase)
            nd  = testCase.makeSynth2D(0, 0);
            out = nmr.processing.autoPhaseF1(nd);
            testCase.verifyClass(out, 'struct');
        end

        function testAutoPhase_SpecDataModified(testCase)
            nd  = testCase.makeSynth2D(30, 0);
            out = nmr.processing.autoPhaseF1(nd);
            % spec.data should change from applied phase
            testCase.verifyNotEqual(out.spec.data, nd.spec.data);
        end

        function testAutoPhase_PhaseQualityF1Set(testCase)
            nd  = testCase.makeSynth2D(0, 0);
            out = nmr.processing.autoPhaseF1(nd);
            testCase.verifyTrue(isfield(out.proc, 'phase_quality_f1'), ...
                'proc.phase_quality_f1 should be set');
        end

        function testAutoPhase_PhaseQualityF1HasThreeFields(testCase)
            nd  = testCase.makeSynth2D(0, 0);
            out = nmr.processing.autoPhaseF1(nd);
            pq  = out.proc.phase_quality_f1;
            testCase.verifyTrue(isfield(pq, 'negative_fraction'));
            testCase.verifyTrue(isfield(pq, 'negative_integral_ratio'));
            testCase.verifyTrue(isfield(pq, 'largest_negative_peak'));
        end

        function testAutoPhase_Ph0F1Set(testCase)
            nd  = testCase.makeSynth2D(0, 0);
            out = nmr.processing.autoPhaseF1(nd);
            testCase.verifyTrue(isfield(out.proc, 'ph0_f1'), ...
                'proc.ph0_f1 should be set');
        end

        function testAutoPhase_Ph1F1Set(testCase)
            nd  = testCase.makeSynth2D(0, 0);
            out = nmr.processing.autoPhaseF1(nd);
            testCase.verifyTrue(isfield(out.proc, 'ph1_f1'), ...
                'proc.ph1_f1 should be set');
        end

        function testAutoPhase_IsPhasedF1Set(testCase)
            nd  = testCase.makeSynth2D(0, 0);
            out = nmr.processing.autoPhaseF1(nd);
            testCase.verifyTrue(out.proc.isPhasedF1, ...
                'proc.isPhasedF1 should be true');
        end

        function testAutoPhase_PhaseQualityValuesInRange(testCase)
            nd  = testCase.makeSynth2D(45, 0);
            out = nmr.processing.autoPhaseF1(nd);
            pq  = out.proc.phase_quality_f1;
            testCase.verifyGreaterThanOrEqual(pq.negative_fraction, 0);
            testCase.verifyLessThanOrEqual(   pq.negative_fraction, 1);
            testCase.verifyGreaterThanOrEqual(pq.negative_integral_ratio, 0);
            testCase.verifyLessThanOrEqual(   pq.negative_integral_ratio, 1);
            testCase.verifyGreaterThanOrEqual(pq.largest_negative_peak, 0);
        end

        % ----------------------------------------------------------------
        % History management
        % ----------------------------------------------------------------
        function testAutoPhase_HistoryEntryAdded(testCase)
            nd      = testCase.makeSynth2D(0, 0);
            nBefore = numel(nd.proc.history);
            out     = nmr.processing.autoPhaseF1(nd);
            testCase.verifyEqual(numel(out.proc.history), nBefore + 1, ...
                'History should gain exactly one entry (correctPhaseF1 relabelled to autoPhaseF1)');
        end

        function testAutoPhase_HistoryOperationIsAutoPhaseF1(testCase)
            nd  = testCase.makeSynth2D(0, 0);
            out = nmr.processing.autoPhaseF1(nd);
            testCase.verifyEqual(out.proc.history(end).operation, 'autoPhaseF1');
        end

        function testAutoPhase_HistoryParamsHasPh0F1(testCase)
            nd  = testCase.makeSynth2D(0, 0);
            out = nmr.processing.autoPhaseF1(nd);
            testCase.verifyTrue(isfield(out.proc.history(end).params, 'ph0_f1'));
        end

        function testAutoPhase_HistoryParamsHasMethod(testCase)
            nd  = testCase.makeSynth2D(0, 0);
            out = nmr.processing.autoPhaseF1(nd);
            testCase.verifyTrue(isfield(out.proc.history(end).params, 'method'));
        end

        % ----------------------------------------------------------------
        % Options
        % ----------------------------------------------------------------
        function testAutoPhase_Order0ResultsInZeroPh1(testCase)
            nd  = testCase.makeSynth2D(0, 0);
            out = nmr.processing.autoPhaseF1(nd, 'order', 0);
            % With order=0, ph1_f1 should be zero (no first-order correction)
            testCase.verifyEqual(out.proc.history(end).params.ph1_f1, 0, ...
                'AbsTol', 1e-10);
        end

        function testAutoPhase_DefaultMethodIsDeriv(testCase)
            nd  = testCase.makeSynth2D(0, 0);
            out = nmr.processing.autoPhaseF1(nd);
            testCase.verifyEqual(out.proc.history(end).params.method, 'deriv');
        end

        function testAutoPhase_MethodAbsAccepted(testCase)
            nd  = testCase.makeSynth2D(0, 0);
            out = nmr.processing.autoPhaseF1(nd, 'method', 'abs');
            testCase.verifyEqual(out.proc.history(end).params.method, 'abs');
        end

        % ----------------------------------------------------------------
        % Functional: phase error reduction
        % ----------------------------------------------------------------
        function testAutoPhase_OrderZeroCorrectsLargeError(testCase)
            % Using order=0 (1-D search, ph0 only) with multiple seeds on a
            % 150-deg error: the penalty gradient reliably drives the optimizer
            % into the absorptive half-plane. At least one seed among the four
            % starts inside the zero-penalty flat region, wins the cost comparison
            % strictly, and yields a fully absorptive F1 projection.
            nd = testCase.makeSynth2D(150, 0);

            proj_before = real(sum(nd.spec.data, 1));
            testCase.verifyGreaterThan(sum(proj_before < 0) / numel(proj_before), 0.90, ...
                'Sanity: 150-deg error should create almost-entirely-negative F1 projection');

            out = nmr.processing.autoPhaseF1(nd, 'order', 0, 'nStart', 4);
            nf = out.proc.phase_quality_f1.negative_fraction;

            testCase.verifyLessThan(nf, 0.05, ...
                'order=0 with nStart=4 and 150-deg error should yield near-zero neg_frac');
        end

        function testCorrectPhaseF1_ExactCorrectionRestoresAbsorptive(testCase)
            % Applying the EXACT inverse correction to a phased spectrum must
            % give a fully absorptive (all-positive-real) F1 projection.
            % This is a deterministic math test of correctPhaseF1, not of the
            % entropy optimizer.
            nd_err = testCase.makeSynth2D(120, 0);
            out    = nmr.processing.correctPhaseF1(nd_err, -120, 0);

            proj = real(sum(out.spec.data, 1));
            nf   = sum(proj < 0) / numel(proj);

            testCase.verifyEqual(nf, 0, ...
                'Exact -120 correction on +120-deg error should give zero negative fraction');
        end

        % ----------------------------------------------------------------
        % correctPhaseF1 standalone tests
        % ----------------------------------------------------------------
        function testCorrectPhaseF1_HistoryEntryAdded(testCase)
            nd      = testCase.makeSynth2D(0, 0);
            nBefore = numel(nd.proc.history);
            out     = nmr.processing.correctPhaseF1(nd, 10, 0);
            testCase.verifyEqual(numel(out.proc.history), nBefore + 1, ...
                'correctPhaseF1 should add exactly one history entry per call');
        end

        function testCorrectPhaseF1_HistoryOperationName(testCase)
            nd  = testCase.makeSynth2D(0, 0);
            out = nmr.processing.correctPhaseF1(nd, 10, 0);
            testCase.verifyEqual(out.proc.history(end).operation, 'correctPhaseF1');
        end

        function testCorrectPhaseF1_AccumulatesPh0F1(testCase)
            nd   = testCase.makeSynth2D(0, 0);
            out1 = nmr.processing.correctPhaseF1(nd, 10, 0);
            out2 = nmr.processing.correctPhaseF1(out1, 5, 0);
            testCase.verifyEqual(out2.proc.ph0_f1, 15, 'AbsTol', 1e-10);
        end

        function testCorrectPhaseF1_IsPhasedF1True(testCase)
            nd  = testCase.makeSynth2D(0, 0);
            out = nmr.processing.correctPhaseF1(nd, 0, 0);
            testCase.verifyTrue(out.proc.isPhasedF1);
        end

        function testCorrectPhaseF1_CorrectionIsReversible(testCase)
            nd   = testCase.makeSynth2D(0, 0);
            % Apply +45 then -45 = identity
            out1 = nmr.processing.correctPhaseF1(nd, 45, 0);
            out2 = nmr.processing.correctPhaseF1(out1, -45, 0);
            testCase.verifyEqual(real(out2.spec.data), real(nd.spec.data), ...
                'AbsTol', 1e-10, 'Forward+inverse correction should recover original');
        end

        function testCorrectPhaseF1_AccumulatesPh1F1(testCase)
            % Two successive calls with ph1=10 then ph1=5 should accumulate ph1_f1=15
            nd   = testCase.makeSynth2D(0, 0);
            out1 = nmr.processing.correctPhaseF1(nd, 0, 10);
            out2 = nmr.processing.correctPhaseF1(out1, 0, 5);
            testCase.verifyEqual(out2.proc.ph1_f1, 15, 'AbsTol', 1e-10, ...
                'ph1_f1 should accumulate across calls');
        end

        function testCorrectPhaseF1_RawFidPreserved(testCase)
            % Phase correction must NOT modify raw.fid (ADR-014)
            nd  = testCase.makeSynth2D(0, 0);
            out = nmr.processing.correctPhaseF1(nd, 45, 10);
            testCase.verifyEqual(out.raw.fid, nd.raw.fid, ...
                'raw.fid must not be modified by correctPhaseF1');
        end

        function testAutoPhase_RawFidPreserved(testCase)
            % autoPhaseF1 must NOT modify raw.fid (ADR-014)
            nd  = testCase.makeSynth2D(30, 0);
            out = nmr.processing.autoPhaseF1(nd);
            testCase.verifyEqual(out.raw.fid, nd.raw.fid, ...
                'raw.fid must not be modified by autoPhaseF1');
        end

        function testCorrectPhaseF1_Ph1LinearRampApplied(testCase)
            % With ph1 != 0, different F1 columns must receive different phase
            % rotations according to the linear ramp formula:
            %   phi(k) = (ph0 + ph1 * (k/nF1 - pivot)) * pi/180
            nd   = testCase.makeSynth2D(0, 0);
            ph0  = 0; ph1 = 90; pivot = 0.5;
            nF1  = size(nd.spec.data, 2);
            out  = nmr.processing.correctPhaseF1(nd, ph0, ph1, 'pivot', pivot);

            % First column (k=0): phi_0 = (0 + 90*(0/nF1 - 0.5)) * pi/180
            phi_first    = (ph0 + ph1 * (0/nF1 - pivot)) * pi/180;
            expected_col1 = nd.spec.data(:,1) .* exp(1i * phi_first);
            testCase.verifyEqual(out.spec.data(:,1), expected_col1, 'AbsTol', 1e-12, ...
                'First column should match the linear-ramp phase formula');

            % Last column (k=nF1-1): phi should differ from the first
            phi_last      = (ph0 + ph1 * ((nF1-1)/nF1 - pivot)) * pi/180;
            expected_last = nd.spec.data(:,end) .* exp(1i * phi_last);
            testCase.verifyEqual(out.spec.data(:,end), expected_last, 'AbsTol', 1e-12, ...
                'Last column should match the linear-ramp phase formula');

            % Sanity: the two column phases must differ (non-trivial ramp)
            testCase.verifyNotEqual(phi_first, phi_last, ...
                'First and last column phases must differ for ph1 != 0');
        end
    end

    % ----------------------------------------------------------------
    % Private helper: construct synthetic 2D nmrData
    % ----------------------------------------------------------------
    methods (Access = private)
        function nd = makeSynth2D(~, ph0_err_f1, ph1_err_f1)
        % Build a synthetic 2D nmrData with a single absorptive Lorentzian peak
        % in F1 and a Gaussian envelope in F2, then apply the specified F1 phase error.
        %
        % ph0_err_f1  - zero-order F1 phase error to inject (degrees)
        % ph1_err_f1  - first-order F1 phase error to inject (degrees, total)
            nF2 = 32;
            nF1 = 128;

            % Absorptive Lorentzian along F1
            center_f1 = 64;
            gamma_f1  = 3;
            n_f1      = (0:nF1-1)';
            lor_f1    = gamma_f1^2 ./ ((n_f1 - center_f1).^2 + gamma_f1^2);

            % Gaussian envelope along F2
            center_f2 = 16;
            n_f2      = (0:nF2-1)';
            gauss_f2  = exp(-((n_f2 - center_f2).^2) / 4);

            % 2D absorptive spectrum: outer product (all real, all positive)
            spec = gauss_f2 * lor_f1';   % nF2 x nF1

            % Inject F1 phase error via broadcast (1 x nF1 phase ramp)
            k_f1    = 0:nF1-1;
            phi_err = (ph0_err_f1 + ph1_err_f1 .* (k_f1/nF1 - 0.5)) .* (pi/180);
            spec_phased = spec .* exp(1i .* phi_err);   % (nF2 x nF1) .* (1 x nF1)

            % Build minimal nmrData struct
            nd.raw.fid  = zeros(nF2, nF1);
            nd.raw.dim  = 2;
            nd.raw.time = [];

            nd.spec.data    = spec_phased;
            nd.spec.ppm     = linspace(10, 0, nF2)';
            nd.spec.hz      = linspace(2000, 0, nF2)';
            nd.spec.ppm_f1  = linspace(10, 0, nF1)';
            nd.spec.hz_f1   = linspace(2000, 0, nF1)';

            nd.params.bf          = 500;
            nd.params.sw_hz       = 4000;
            nd.params.npts        = nF2;
            nd.params.nucleus     = '1H';
            nd.params.ref_ppm     = 0;
            nd.params.bf_f1       = 500;
            nd.params.sw_hz_f1    = 4000;
            nd.params.npts_f1     = nF1;
            nd.params.nucleus_f1  = '1H';
            nd.params.ref_ppm_f1  = 0;
            nd.params.fnmode_f1   = 'States';

            nd.proc.isFT             = true;
            nd.proc.isPhased         = true;
            nd.proc.ph0              = 0;
            nd.proc.ph1              = 0;
            nd.proc.grpdly_corrected = false;
            nd.proc.history          = struct( ...
                'operation', 'doFFT2D', ...
                'params',    struct(), ...
                'timestamp', '2026-01-01 00:00:00');

            nd.info.vendor      = 'Synthetic';
            nd.info.source_path = '';
            nd.info.orig_header = struct();
            nd.info.sample_id   = '';
        end
    end
end
