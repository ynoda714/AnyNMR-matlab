classdef TestApplyPreset < matlab.unittest.TestCase
% TestApplyPreset - Unit tests for nmr.processing.applyPreset
%
% Validates pipeline completion, output state, and error handling for
% all 7 named presets on synthetic 1D and 2D data.

    properties
        NmrData1D   % synthetic 1D nmrData (pre-FFT)
        NmrData2D   % synthetic 2D nmrData (pre-FFT)
    end

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
        end

        function buildSyntheticData(testCase)
            sw = 4000; N = 512; bf = 400;
            dt = 1/sw;
            t  = (0:N-1)' * dt;
            fid = exp(2*pi*1i * 200 .* t) .* exp(-t ./ 0.1);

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
            testCase.NmrData1D = d;

            % 2D: F2=128 pts, F1=16 rows
            N2 = 128; ni = 16;
            t2 = (0:N2-1)' * (1/sw);
            fid2D = zeros(N2, ni);
            for k = 1:ni
                fid2D(:,k) = exp(2*pi*1i * 200 .* t2) .* exp(-t2 ./ 0.1);
            end
            d2 = d;
            d2.raw.fid    = fid2D;
            d2.raw.dim    = 2;
            d2.raw.time   = t2;
            d2.params.npts    = N2;
            d2.params.bf_f1   = bf;
            d2.params.sw_hz_f1 = sw;
            d2.params.npts_f1  = ni;
            d2.params.nucleus_f1 = '1H';
            d2.params.ref_ppm_f1 = 0;
            d2.params.fnmode_f1  = 'States';
            d2.params.ni_f1      = ni;
            testCase.NmrData2D = d2;
        end
    end

    % ==============================================================
    %  1D presets — pipeline completion
    % ==============================================================
    methods (Test)
        function test_standard1H_isFT(testCase)
            d = nmr.processing.applyPreset(testCase.NmrData1D, 'standard_1H');
            testCase.verifyTrue(d.proc.isFT, 'proc.isFT should be true after standard_1H');
        end

        function test_standard1H_isPhased(testCase)
            d = nmr.processing.applyPreset(testCase.NmrData1D, 'standard_1H');
            testCase.verifyTrue(d.proc.isPhased, 'proc.isPhased should be true after standard_1H');
        end

        function test_standard1H_hasPeaks(testCase)
            d = nmr.processing.applyPreset(testCase.NmrData1D, 'standard_1H');
            testCase.verifyTrue(isfield(d, 'peaks') && ~isempty(d.peaks.ppm), ...
                'peaks.ppm should be set and non-empty after standard_1H');
        end

        function test_standard1H_specDataNotEmpty(testCase)
            d = nmr.processing.applyPreset(testCase.NmrData1D, 'standard_1H');
            testCase.verifyFalse(isempty(d.spec.data), 'spec.data should be non-empty');
        end

        function test_waterSuppressed1H_isFT(testCase)
            d = nmr.processing.applyPreset(testCase.NmrData1D, 'water_suppressed_1H');
            testCase.verifyTrue(d.proc.isFT);
        end

        function test_waterSuppressed1H_isPhased(testCase)
            d = nmr.processing.applyPreset(testCase.NmrData1D, 'water_suppressed_1H');
            testCase.verifyTrue(d.proc.isPhased);
        end

        function test_waterSuppressed1H_hasPeaks(testCase)
            d = nmr.processing.applyPreset(testCase.NmrData1D, 'water_suppressed_1H');
            testCase.verifyTrue(isfield(d, 'peaks'));
        end

        function test_standard13C_isFT(testCase)
            d13 = testCase.NmrData1D;
            d13.params.nucleus = '13C';
            d = nmr.processing.applyPreset(d13, 'standard_13C');
            testCase.verifyTrue(d.proc.isFT);
        end

        function test_standard13C_isPhased(testCase)
            d13 = testCase.NmrData1D;
            d13.params.nucleus = '13C';
            d = nmr.processing.applyPreset(d13, 'standard_13C');
            testCase.verifyTrue(d.proc.isPhased);
        end

        function test_highRes1H_zeroFillFactor4(testCase)
            d = nmr.processing.applyPreset(testCase.NmrData1D, 'high_res_1H');
            % factor=4, original N=512 -> expect at least 2048 pts
            testCase.verifyGreaterThanOrEqual(numel(d.spec.data), 2048);
        end

        function test_standard19F_isFT(testCase)
            d19 = testCase.NmrData1D;
            d19.params.nucleus = '19F';
            d = nmr.processing.applyPreset(d19, 'standard_19F');
            testCase.verifyTrue(d.proc.isFT);
        end

        function test_standard19F_lb1_0_windowApplied(testCase)
            % S05 Phase 3: standard_19F uses lb=1.0 (em window).
            % Verify that the last FID point is damped relative to the first.
            d19 = testCase.NmrData1D;
            d19.params.nucleus = '19F';
            d = nmr.processing.applyPreset(d19, 'standard_19F');
            % applyPreset runs applyWindow internally; history must record it
            ops = {d.proc.history.operation};
            testCase.verifyTrue(any(strcmp(ops, 'applyWindow')), ...
                'S05: standard_19F must apply window function (lb=1.0)');
        end

        function test_standard19F_baseline_snip(testCase)
            % S05 Phase 3: standard_19F uses blMethod='snip'.
            % Verify history records correctBaseline with method=snip.
            d19 = testCase.NmrData1D;
            d19.params.nucleus = '19F';
            d = nmr.processing.applyPreset(d19, 'standard_19F');
            ops    = {d.proc.history.operation};
            idxBL  = find(strcmp(ops, 'correctBaseline'), 1, 'last');
            testCase.verifyNotEmpty(idxBL, 'S05: standard_19F must run correctBaseline');
            testCase.verifyEqual(d.proc.history(idxBL).params.method, 'snip', ...
                'S05: standard_19F correctBaseline must use method=snip');
        end
    end

    % ==============================================================
    %  2D presets — pipeline completion
    % ==============================================================
    methods (Test)
        function test_2Dhomonu_isFT(testCase)
            d = nmr.processing.applyPreset(testCase.NmrData2D, '2D_homonuclear');
            testCase.verifyTrue(d.proc.isFT);
        end

        function test_2Dhomonu_noPeaks(testCase)
            % 2D presets should NOT call pickPeaks
            d = nmr.processing.applyPreset(testCase.NmrData2D, '2D_homonuclear');
            hasPeaks = isfield(d, 'peaks') && isfield(d.peaks, 'ppm') && ~isempty(d.peaks.ppm);
            testCase.verifyFalse(hasPeaks, ...
                '2D preset should not populate peaks.ppm');
        end

        function test_2Dhetero_isFT(testCase)
            d = nmr.processing.applyPreset(testCase.NmrData2D, '2D_heteronuclear');
            testCase.verifyTrue(d.proc.isFT);
        end
    end

    % ==============================================================
    %  SkipPreFFT option
    % ==============================================================
    methods (Test)
        function test_skipPreFFT_usesExistingSpec(testCase)
            % Pre-process manually, then call applyPreset with SkipPreFFT
            d = nmr.processing.doFFT(testCase.NmrData1D);
            testCase.verifyTrue(d.proc.isFT);
            specBefore = d.spec.data;
            d2 = nmr.processing.applyPreset(d, 'standard_1H');
            % spec.data must remain sized the same (not re-FFT'ed)
            testCase.verifyEqual(numel(d2.spec.data), numel(specBefore));
        end

        function test_autoSkipWhenIsFTTrue(testCase)
            % When proc.isFT is already true, SkipPreFFT is auto-applied
            d = nmr.processing.doFFT(testCase.NmrData1D);
            nPts = numel(d.spec.data);
            d2 = nmr.processing.applyPreset(d, 'standard_1H');
            testCase.verifyEqual(numel(d2.spec.data), nPts, ...
                'spec.data size should be unchanged when proc.isFT=true');
        end
    end

    % ==============================================================
    %  SkipPhase option
    % ==============================================================
    methods (Test)
        function test_skipPhase_option(testCase)
            d = nmr.processing.applyPreset(testCase.NmrData1D, 'standard_1H', ...
                'SkipPhase', true);
            % Without phase correction, proc.isPhased should remain false
            testCase.verifyFalse(d.proc.isPhased);
        end

        function test_autoSkipPhaseWhenIsPhasedTrue(testCase)
            d = nmr.processing.doFFT(testCase.NmrData1D);
            d = nmr.processing.autoPhase(d);
            testCase.verifyTrue(d.proc.isPhased);
            ph0Before = d.proc.ph0;
            d2 = nmr.processing.applyPreset(d, 'standard_1H');
            testCase.verifyEqual(d2.proc.ph0, ph0Before, ...
                'ph0 should be unchanged when proc.isPhased=true');
        end
    end

    % ==============================================================
    %  Error handling
    % ==============================================================
    methods (Test)
        function test_unknownPreset_throws(testCase)
            testCase.verifyError( ...
                @() nmr.processing.applyPreset(testCase.NmrData1D, 'nonexistent'), ...
                'nmr:processing:applyPreset:unknownPreset');
        end

        function test_invalidPresetType_throws(testCase)
            testCase.verifyError( ...
                @() nmr.processing.applyPreset(testCase.NmrData1D, 123), ...
                'nmr:processing:applyPreset:invalidInput');
        end
    end

    % ==============================================================
    %  History recording
    % ==============================================================
    methods (Test)
        function test_historyRecorded(testCase)
            d = nmr.processing.applyPreset(testCase.NmrData1D, 'standard_1H');
            testCase.verifyTrue(isfield(d.proc, 'history') && ~isempty(d.proc.history), ...
                'proc.history should be populated after applyPreset');
        end
    end
end
