classdef TestDoFFT2D < matlab.unittest.TestCase
% TestDoFFT2D - Unit tests for nmr.processing.doFFT2D

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
            addpath(fullfile(root, 'tests', 'util'));
        end
    end

    methods (Test)
        %% --- Error handling ---

        function testRejectsNon2D(testCase)
            % Should error when raw.dim is not 2
            d = struct();
            d.raw.fid = randn(64, 1) + 1i*randn(64, 1);
            d.raw.dim = 1;
            d.params.bf      = 400.0;
            d.params.sw_hz   = 4000.0;
            d.params.npts    = 64;
            d.params.ref_ppm = 0;
            d.proc.isFT      = false;
            d.proc.isPhased  = false;
            d.proc.history   = struct([]);
            testCase.verifyError(@() nmr.processing.doFFT2D(d), ...
                'nmr:processing:doFFT2D:not2D');
        end

        function testRejectsMissingFnmodeF1(testCase)
            d = makeMinimalNmrData2D(64, 16, 'QF');
            d.params = rmfield(d.params, 'fnmode_f1');
            testCase.verifyError(@() nmr.processing.doFFT2D(d), ...
                'nmr:processing:doFFT2D:missingParams2');
        end

        %% --- QF mode ---

        function testQFOutputSize(testCase)
            nF2 = 64; nF1 = 16;
            d = makeMinimalNmrData2D(nF2, nF1, 'QF');
            out = nmr.processing.doFFT2D(d);
            testCase.verifyEqual(size(out.spec.data), [nF2, nF1]);
        end

        function testQFProcFlagSet(testCase)
            d = makeMinimalNmrData2D(64, 16, 'QF');
            out = nmr.processing.doFFT2D(d);
            testCase.verifyTrue(out.proc.isFT);
        end

        function testQFAxesPresent(testCase)
            d = makeMinimalNmrData2D(64, 16, 'QF');
            out = nmr.processing.doFFT2D(d);
            testCase.verifyTrue(isfield(out.spec, 'ppm'));
            testCase.verifyTrue(isfield(out.spec, 'hz'));
            testCase.verifyTrue(isfield(out.spec, 'ppm_f1'));
            testCase.verifyTrue(isfield(out.spec, 'hz_f1'));
        end

        function testQFAxisLength(testCase)
            nF2 = 64; nF1 = 16;
            d = makeMinimalNmrData2D(nF2, nF1, 'QF');
            out = nmr.processing.doFFT2D(d);
            testCase.verifyEqual(numel(out.spec.ppm),    nF2);
            testCase.verifyEqual(numel(out.spec.hz),     nF2);
            testCase.verifyEqual(numel(out.spec.ppm_f1), nF1);
            testCase.verifyEqual(numel(out.spec.hz_f1),  nF1);
        end

        %% --- States mode ---

        function testStatesOutputSize(testCase)
            nF2 = 64; nF1 = 16;   % nF1_out = 8 after States pairing
            d = makeMinimalNmrData2D(nF2, nF1, 'States');
            out = nmr.processing.doFFT2D(d);
            testCase.verifyEqual(size(out.spec.data), [nF2, nF1/2]);
        end

        function testStatesF1AxisLength(testCase)
            nF2 = 64; nF1 = 16;
            d = makeMinimalNmrData2D(nF2, nF1, 'States');
            out = nmr.processing.doFFT2D(d);
            testCase.verifyEqual(numel(out.spec.ppm_f1), nF1/2);
        end

        function testStatesOddF1Error(testCase)
            d = makeMinimalNmrData2D(64, 15, 'States');
            testCase.verifyError(@() nmr.processing.doFFT2D(d), ...
                'nmr:processing:doFFT2D:oddF1States');
        end

        %% --- States-TPPI mode ---

        function testStatesTppiOutputSize(testCase)
            nF2 = 64; nF1 = 16;
            d = makeMinimalNmrData2D(nF2, nF1, 'States-TPPI');
            out = nmr.processing.doFFT2D(d);
            testCase.verifyEqual(size(out.spec.data), [nF2, nF1/2]);
        end

        %% --- TPPI mode ---

        function testTppiOutputSize(testCase)
            nF2 = 64; nF1 = 16;
            d = makeMinimalNmrData2D(nF2, nF1, 'TPPI');
            out = nmr.processing.doFFT2D(d);
            testCase.verifyEqual(size(out.spec.data), [nF2, nF1]);
        end

        %% --- Peak position test (States, synthetic FID) ---

        function testPeakPositionStates(testCase)
            % Create a synthetic 2D FID with known peak at (f2=200 Hz, f1=100 Hz)
            % States encoding: FID column k:
            %   k odd  (cos-modulated): real component of F1 at increment (k+1)/2
            %   k even (sin-modulated): imag component of F1 at increment k/2
            nF2   = 128;
            nF1   = 32;     % States: 32 increments → 16 F1 points
            swF2  = 1000;   % Hz
            swF1  = 500;    % Hz
            bf    = 400.0;  % MHz
            f2Sig = 200;    % Hz (within [-500, +500])
            f1Sig = 100;    % Hz (within [-250, +250])

            atF2  = nF2 / swF2;
            atF1r = (nF1/2) / swF1;   % time step for each pair
            tF2   = linspace(0, atF2, nF2)';

            % Generate States-encoded FID:
            % For each unique t1 increment m (1..nF1/2):
            %   col 2m-1 = cos(2*pi*f1*t1(m)) * f2_fid   → cos-mod
            %   col 2m   = sin(2*pi*f1*t1(m)) * f2_fid   → sin-mod
            nPairs = nF1 / 2;
            t1 = (0:nPairs-1) / swF1;           % t1 time axis
            f2fid = exp(1i*2*pi*f2Sig*tF2) .* exp(-tF2*5);   % (nF2 x 1)

            fid = zeros(nF2, nF1);
            fid(:, 1:2:end) = f2fid .* cos(2*pi*f1Sig*t1);  % cos cols
            fid(:, 2:2:end) = f2fid .* sin(2*pi*f1Sig*t1);  % sin cols

            d = makeMinimalNmrData2D(nF2, nF1, 'States');
            d.raw.fid          = fid;
            d.params.sw_hz     = swF2;
            d.params.bf        = bf;
            d.params.npts      = nF2;
            d.params.sw_hz_f1  = swF1;
            d.params.bf_f1     = bf;
            d.params.npts_f1   = nF1;

            out = nmr.processing.doFFT2D(d);

            % Find peak coordinates in the spectrum
            absSpec = abs(out.spec.data);
            [~, idxF2] = max(max(absSpec, [], 2));
            [~, idxF1] = max(max(absSpec, [], 1));

            peakHz_F2 = out.spec.hz(idxF2);
            peakHz_F1 = out.spec.hz_f1(idxF1);

            % Allow ±1 bin tolerance
            binF2 = swF2 / nF2;
            binF1 = swF1 / (nF1/2);
            testCase.verifyEqual(peakHz_F2, f2Sig, 'AbsTol', binF2 * 1.5, ...
                sprintf('F2 peak at %.1f Hz (expected %.1f Hz)', peakHz_F2, f2Sig));
            testCase.verifyEqual(peakHz_F1, f1Sig, 'AbsTol', binF1 * 1.5, ...
                sprintf('F1 peak at %.1f Hz (expected %.1f Hz)', peakHz_F1, f1Sig));
        end

        %% --- States-TPPI: frequency discrimination and spectrum shift ---

        function testStatesTppiFrequencyDiscrimination(testCase)
            % States-TPPI applies TPPI phase alternation (-1)^n on top of States pairing.
            % (-1)^n = exp(i*pi*n) shifts the F1 spectrum by +SW_F1/2.
            % A peak at f1Sig Hz in States appears at (f1Sig + SW_F1/2 - SW_F1) = (f1Sig - SW_F1/2) Hz
            % in States-TPPI (the +SW_F1/2 shift wraps past +SW_F1/2 to the negative side).
            % Also verifies no mirror image: properly encoded States-TPPI suppresses the
            % symmetric peak at -f1Sig that would appear with pure-cosine (non-quadrature) input.
            nF2 = 128; nF1 = 32;
            swF2 = 1000; swF1 = 500; bf = 400.0;
            f2Sig = 200; f1Sig = 100;   % Hz, within [-swF1/2, +swF1/2]

            nPairs = nF1 / 2;
            tF2 = linspace(0, nF2/swF2, nF2)';
            t1 = (0:nPairs-1) / swF1;
            f2fid = exp(1i*2*pi*f2Sig*tF2) .* exp(-tF2*5);

            % Properly States-encoded: cos + i*sin → single complex exponential in F1
            fid = zeros(nF2, nF1);
            fid(:, 1:2:end) = f2fid .* cos(2*pi*f1Sig*t1);
            fid(:, 2:2:end) = f2fid .* sin(2*pi*f1Sig*t1);

            d = makeMinimalNmrData2D(nF2, nF1, 'States-TPPI');
            d.raw.fid = fid;
            d.params.sw_hz = swF2; d.params.bf = bf; d.params.npts = nF2;
            d.params.sw_hz_f1 = swF1; d.params.bf_f1 = bf; d.params.npts_f1 = nF1;

            out = nmr.processing.doFFT2D(d);
            absSpec = abs(out.spec.data);

            % TPPI shift: peak moves from +f1Sig to (f1Sig + SW/2), wrapped to negative side
            expectedF1 = f1Sig + swF1/2;
            if expectedF1 > swF1/2
                expectedF1 = expectedF1 - swF1;   % wrap: 100+250=350 → 350-500 = -150 Hz
            end
            binF1 = swF1 / (nF1/2);

            [~, idxF1] = max(max(absSpec, [], 1));
            peakHz_F1 = out.spec.hz_f1(idxF1);
            testCase.verifyEqual(peakHz_F1, expectedF1, 'AbsTol', binF1 * 1.5, ...
                sprintf('States-TPPI: F1 peak at %.1f Hz (expected %.1f Hz)', peakHz_F1, expectedF1));

            % No mirror check: mirror of +f1Sig after TPPI shift is at (-f1Sig + SW/2 - SW) = +150 Hz
            % (or symmetrically at the TPPI-shifted position of -f1Sig)
            mirrorF1 = -f1Sig + swF1/2;
            if mirrorF1 > swF1/2
                mirrorF1 = mirrorF1 - swF1;
            end
            [~, idxMirror] = min(abs(out.spec.hz_f1 - mirrorF1));
            mirrorPower = max(absSpec(:, idxMirror));
            peakPower = max(absSpec(:, idxF1));
            testCase.verifyLessThan(mirrorPower / peakPower, 0.3, ...
                sprintf(['States-TPPI frequency discrimination: mirror power at %.0f Hz ' ...
                    'should be < 30%% of peak (got %.1f%%)'], ...
                    mirrorF1, mirrorPower / peakPower * 100));
        end

        %% --- Echo-AntiEcho mode ---

        function testEchoAntiEchoOutputSize(testCase)
            % Echo-AntiEcho: pairs odd/even F1 columns → output nF1_out = nF1 / 2
            nF2 = 64; nF1 = 16;
            d = makeMinimalNmrData2D(nF2, nF1, 'Echo-AntiEcho');
            out = nmr.processing.doFFT2D(d);
            testCase.verifyEqual(size(out.spec.data), [nF2, nF1/2]);
        end

        function testEchoAntiEchoF1AxisLength(testCase)
            nF2 = 64; nF1 = 16;
            d = makeMinimalNmrData2D(nF2, nF1, 'Echo-AntiEcho');
            out = nmr.processing.doFFT2D(d);
            testCase.verifyEqual(numel(out.spec.ppm_f1), nF1/2);
        end

        function testEchoAntiEchoOddF1Error(testCase)
            d = makeMinimalNmrData2D(64, 15, 'Echo-AntiEcho');
            testCase.verifyError(@() nmr.processing.doFFT2D(d), ...
                'nmr:processing:doFFT2D:oddF1Echo');
        end

        function testEchoAntiEchoPeakPosition(testCase)
            % Bruker EA formula: S_EA(t1) = S_echo + conj(S_antiEcho)
            % Echo rows (odd cols): exp(-i*omega1*t1) modulation → constructive at +f1Sig
            % AntiEcho rows (even cols): exp(+i*omega1*t1) modulation
            % After conj(antiEchoComp): both modulations become exp(-i*omega1*t1)
            % → single peak at F1 = +f1Sig (no mirror at -f1Sig)
            nF2 = 128; nF1 = 32;
            swF2 = 1000; swF1 = 500; bf = 400.0;
            f2Sig = 200; f1Sig = 100;

            nPairs = nF1 / 2;
            tF2 = linspace(0, nF2/swF2, nF2)';
            t1 = (0:nPairs-1) / swF1;
            f2fid = exp(1i*2*pi*f2Sig*tF2) .* exp(-tF2*5);

            fid = zeros(nF2, nF1);
            fid(:, 1:2:end) = f2fid .* exp(+1i*2*pi*f1Sig*t1);  % Echo: exp(+i*omega1*t1)  — positive freq
            fid(:, 2:2:end) = f2fid .* exp(-1i*2*pi*f1Sig*t1);  % AntiEcho: exp(-i*omega1*t1) — negative freq

            d = makeMinimalNmrData2D(nF2, nF1, 'Echo-AntiEcho');
            d.raw.fid = fid;
            d.params.sw_hz = swF2; d.params.bf = bf; d.params.npts = nF2;
            d.params.sw_hz_f1 = swF1; d.params.bf_f1 = bf; d.params.npts_f1 = nF1;

            out = nmr.processing.doFFT2D(d);
            absSpec = abs(out.spec.data);

            % Peak position check
            [~, idxF2] = max(max(absSpec, [], 2));
            [~, idxF1] = max(max(absSpec, [], 1));
            peakHz_F2 = out.spec.hz(idxF2);
            peakHz_F1 = out.spec.hz_f1(idxF1);

            binF2 = swF2 / nF2;
            binF1 = swF1 / (nF1/2);
            testCase.verifyEqual(peakHz_F2, f2Sig, 'AbsTol', binF2 * 1.5, ...
                sprintf('EA: F2 peak at %.1f Hz (expected %.1f Hz)', peakHz_F2, f2Sig));
            testCase.verifyEqual(peakHz_F1, f1Sig, 'AbsTol', binF1 * 1.5, ...
                sprintf('EA: F1 peak at %.1f Hz (expected %.1f Hz)', peakHz_F1, f1Sig));

            % No mirror image: conj(antiEchoComp) cancels the exp(+i*omega1*t1) component,
            % so no peak should appear at F1 = -f1Sig
            [~, idxMirror] = min(abs(out.spec.hz_f1 - (-f1Sig)));
            mirrorPower = max(absSpec(:, idxMirror));
            peakPower   = max(absSpec(:, idxF1));
            testCase.verifyLessThan(mirrorPower / peakPower, 0.3, ...
                sprintf(['EA no mirror: power at F1=%.0f Hz = %.1f%% of peak ' ...
                    '(should be < 30%%; use conj(antiEchoComp) not plain +)'], ...
                    -f1Sig, mirrorPower / peakPower * 100));
        end

        function testFirstPointCorrDoesNotError(testCase)
            d = makeMinimalNmrData2D(64, 16, 'QF');
            testCase.verifyWarningFree( ...
                @() nmr.processing.doFFT2D(d, 'firstPointCorr', true));
        end

        %% --- History entry ---

        function testHistoryAppended(testCase)
            d = makeMinimalNmrData2D(64, 16, 'QF');
            out = nmr.processing.doFFT2D(d);
            testCase.verifyTrue(isfield(out.proc, 'history'));
            ops = {out.proc.history.operation};
            testCase.verifyTrue(any(strcmp(ops, 'FFT2D')));
        end

        %% --- Integration: loadBruker2D + doFFT2D ---

        function integrationBruker2DStates(testCase)
            tmpDir = string(tempname);
            mkdir(tmpDir);
            testCase.addTeardown(@() rmdir(tmpDir, 's'));

            synthPath = generateSyntheticBruker2D(tmpDir, ...
                'BF1', 600.0, 'SW_h', 6000.0, 'npF2', 128, ...
                'SW_h2', 6000.0, 'npF1', 16, 'FnMODE', 4);
            d   = nmr.io.loadBruker(synthPath);
            out = nmr.processing.doFFT2D(d);
            testCase.verifyTrue(out.proc.isFT);
            testCase.verifyEqual(size(out.spec.data, 1), 128);
            testCase.verifyEqual(size(out.spec.data, 2), 8);   % States: 16/2
        end
    end

    %% --- E-1a: doFFT2D axis orientation (column vectors) ---
    methods (Test)
        function testDoFFT2D_ppmIsColumnVector(testCase)
            % spec.ppm after doFFT2D must be a column vector (N×1) per E-1a
            d   = makeMinimalNmrData2D(64, 8, 1);
            out = nmr.processing.doFFT2D(d);
            testCase.verifyEqual(size(out.spec.ppm, 2), 1, ...
                'doFFT2D: spec.ppm must be column vector');
        end

        function testDoFFT2D_hzIsColumnVector(testCase)
            % spec.hz after doFFT2D must be a column vector (N×1) per E-1a
            d   = makeMinimalNmrData2D(64, 8, 1);
            out = nmr.processing.doFFT2D(d);
            testCase.verifyEqual(size(out.spec.hz, 2), 1, ...
                'doFFT2D: spec.hz must be column vector');
        end

        function testDoFFT2D_ppmF1IsColumnVector(testCase)
            % spec.ppm_f1 after doFFT2D must be a column vector (M×1) per E-1a
            d   = makeMinimalNmrData2D(64, 8, 1);
            out = nmr.processing.doFFT2D(d);
            testCase.verifyEqual(size(out.spec.ppm_f1, 2), 1, ...
                'doFFT2D: spec.ppm_f1 must be column vector');
        end

        function testDoFFT2D_hzF1IsColumnVector(testCase)
            % spec.hz_f1 after doFFT2D must be a column vector (M×1) per E-1a
            d   = makeMinimalNmrData2D(64, 8, 1);
            out = nmr.processing.doFFT2D(d);
            testCase.verifyEqual(size(out.spec.hz_f1, 2), 1, ...
                'doFFT2D: spec.hz_f1 must be column vector');
        end
    end
end

%% ====================================================================
%  Local helper: create minimal nmrData struct for 2D
%  ====================================================================
function d = makeMinimalNmrData2D(nF2, nF1, fnmode)
    tF2 = linspace(0, nF2/4000, nF2)';
    f   = 100;
    fid = complex(zeros(nF2, nF1));
    for k = 1:nF1
        fid(:, k) = exp(1i*2*pi*f*tF2) .* exp(-tF2*5);
    end

    d.raw.fid     = fid;
    d.raw.dim     = 2;
    d.raw.time    = tF2;
    d.raw.time2   = linspace(0, nF1/4000, nF1);

    d.params.bf      = 400.0;
    d.params.sw_hz   = 4000.0;
    d.params.npts    = nF2;
    d.params.nucleus = '1H';
    d.params.ref_ppm = 0;

    d.params.bf_f1      = 400.0;
    d.params.sw_hz_f1   = 4000.0;
    d.params.npts_f1    = nF1;
    d.params.ni_f1      = nF1;
    d.params.nucleus_f1 = '1H';
    d.params.fnmode_f1  = fnmode;
    d.params.ref_ppm_f1 = 0;

    d.spec = struct();

    d.proc.isFT     = false;
    d.proc.isPhased = false;
    d.proc.ph0      = 0;
    d.proc.ph1      = 0;
    d.proc.history  = struct([]);

    d.info.vendor      = 'Test';
    d.info.source_path = '';
    d.info.orig_header = struct();
end
