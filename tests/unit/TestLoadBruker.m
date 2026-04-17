classdef TestLoadBruker < matlab.unittest.TestCase
% TestLoadBruker - Unit tests for nmr.io.loadBruker using synthetic data

    properties
        SynthDir   string
        SynthPath  string
        Opts       struct
    end

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
            addpath(fullfile(root, 'tests', 'util'));
        end

        function createSyntheticData(testCase)
            testCase.SynthDir = string(tempname);
            mkdir(testCase.SynthDir);
            testCase.addTeardown(@() rmdir(testCase.SynthDir, 's'));

            testCase.Opts = struct();
            testCase.Opts.BF1         = 400.0;
            testCase.Opts.SW_h        = 4000.0;
            testCase.Opts.npComplex   = 1024;
            testCase.Opts.GRPDLY      = 0;
            testCase.Opts.frequencies = [100, 250];
            testCase.Opts.amplitudes  = [1.0, 0.5];
            testCase.Opts.T2          = [0.5, 0.3];
            testCase.Opts.nucleus     = '1H';
            testCase.Opts.DTYPA       = 0;   % int32

            testCase.SynthPath = generateSyntheticBruker(testCase.SynthDir, ...
                'BF1', testCase.Opts.BF1, 'SW_h', testCase.Opts.SW_h, ...
                'npComplex', testCase.Opts.npComplex, 'GRPDLY', testCase.Opts.GRPDLY, ...
                'frequencies', testCase.Opts.frequencies, ...
                'amplitudes',  testCase.Opts.amplitudes, ...
                'T2', testCase.Opts.T2, ...
                'nucleus', testCase.Opts.nucleus, 'DTYPA', testCase.Opts.DTYPA);
        end
    end

    %% --- Required fields ---
    methods (Test)
        function testStructureCreated(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyClass(d, 'struct');
        end

        function testRequiredRawFields(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyTrue(isfield(d.raw, 'fid'));
            testCase.verifyTrue(isfield(d.raw, 'dim'));
            testCase.verifyTrue(isfield(d.raw, 'time'));
        end

        function testRequiredParamFields(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyTrue(isfield(d.params, 'bf'));
            testCase.verifyTrue(isfield(d.params, 'sw_hz'));
            testCase.verifyTrue(isfield(d.params, 'npts'));
            testCase.verifyTrue(isfield(d.params, 'nucleus'));
            testCase.verifyTrue(isfield(d.params, 'ref_ppm'));
            testCase.verifyTrue(isfield(d.params, 'grpdly'));
        end

        function testRequiredProcFields(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyFalse(d.proc.isFT);
            testCase.verifyFalse(d.proc.isPhased);
            testCase.verifyTrue(isfield(d.proc, 'grpdly_corrected'));
        end

        function testRequiredInfoFields(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyEqual(d.info.vendor, 'Bruker');
            testCase.verifyTrue(isfield(d.info, 'source_path'));
            testCase.verifyTrue(isfield(d.info, 'orig_header'));
        end
    end

    %% --- Parameter values ---
    methods (Test)
        function testBF1(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyEqual(d.params.bf, 400.0, 'AbsTol', 1e-6);
        end

        function testSweepWidth(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyEqual(d.params.sw_hz, 4000.0, 'AbsTol', 1e-6);
        end

        function testComplexPoints(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyEqual(d.params.npts, 1024);
        end

        function testNucleus(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyEqual(d.params.nucleus, '1H');
        end

        function testRefPpmZero(testCase)
            % Synthetic data has no O1 field → ref_ppm stays 0
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyEqual(d.params.ref_ppm, 0);
        end

        function testRefPpmFromO1(testCase)
            % CAL-02 (1D): when acqus contains O1, ref_ppm = O1/BF1.
            % This ensures the ppm axis is centred at the carrier frequency
            % (e.g. ~4.7 ppm for water-suppressed metabolomics).
            o1Dir = string(tempname); mkdir(o1Dir);
            testCase.addTeardown(@() rmdir(o1Dir, 's'));
            bf    = 600.0;    % MHz
            o1_hz = 2820.0;  % Hz -> should yield ref_ppm = 2820/600e6 * 1e6 = 4.700 ppm
            sp = generateSyntheticBruker(o1Dir, ...
                'BF1', bf, 'SW_h', 12000, 'npComplex', 1024, ...
                'O1', o1_hz, 'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.5]);
            d = nmr.io.loadBruker(sp);
            expected_ref = o1_hz / bf;   % Hz/MHz = ppm
            testCase.verifyEqual(d.params.ref_ppm, expected_ref, 'AbsTol', 1e-6, ...
                'ref_ppm must equal O1/BF1 when O1 is present in acqus (CAL-02 for 1D)');
        end
    end

    %% --- FID data integrity ---
    methods (Test)
        function testFidDimensions(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifySize(d.raw.fid, [1024, 1]);
        end

        function testFidIsComplex(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyTrue(~isreal(d.raw.fid));
        end

        function testFidType(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyClass(d.raw.fid, 'double');
        end

        function testFidNotAllZero(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyGreaterThan(max(abs(d.raw.fid)), 0);
        end

        function testTimeAxis(testCase)
            d = nmr.io.loadBruker(testCase.SynthPath);
            expectedAt = 1024 / 4000;
            testCase.verifyEqual(d.raw.time(1),   0,          'AbsTol', 1e-10);
            testCase.verifyEqual(d.raw.time(end),  expectedAt, 'RelTol', 1e-6);
            testCase.verifyLength(d.raw.time, 1024);
        end
    end

    %% --- GRPDLY correction ---
    methods (Test)
        function testNoGrpdlyCorrection(testCase)
            % GRPDLY=0 → grpdly_corrected should be false
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyFalse(d.proc.grpdly_corrected);
        end

        function testWithGrpdlyCorrection(testCase)
            % Create data with GRPDLY>0
            grpdlyDir  = string(tempname); mkdir(grpdlyDir);
            testCase.addTeardown(@() rmdir(grpdlyDir, 's'));
            sp = generateSyntheticBruker(grpdlyDir, ...
                'BF1', 400, 'SW_h', 4000, 'npComplex', 1024, ...
                'GRPDLY', 67, 'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.5]);
            d = nmr.io.loadBruker(sp);
            testCase.verifyTrue(d.proc.grpdly_corrected);
        end

        function testGrpdlyIntegerFormat(testCase)
            % TopSpin 4.x writes GRPDLY as integer (e.g. "68" not "68.0031").
            % round(68) = 68; correction must still apply correctly.
            tsDir = string(tempname); mkdir(tsDir);
            testCase.addTeardown(@() rmdir(tsDir, 's'));
            sp = generateSyntheticBruker(tsDir, ...
                'BF1', 400, 'SW_h', 4000, 'npComplex', 1024, ...
                'GRPDLY', 68, 'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.5]);
            d = nmr.io.loadBruker(sp);
            testCase.verifyTrue(d.proc.grpdly_corrected);
            testCase.verifyEqual(d.params.grpdly, 68, 'AbsTol', 0.01);
        end

        function testGrpdlyNegativeSkipped(testCase)
            % GRPDLY=-1 (pre-TopSpin 2 instruments) must not crash; correction
            % is skipped and grpdly_corrected must be false.
            oldDir = string(tempname); mkdir(oldDir);
            testCase.addTeardown(@() rmdir(oldDir, 's'));
            sp = generateSyntheticBruker(oldDir, ...
                'BF1', 200, 'SW_h', 4000, 'npComplex', 512, ...
                'GRPDLY', -1, 'frequencies', [50], 'amplitudes', [1.0], 'T2', [0.3]);
            d = nmr.io.loadBruker(sp);
            testCase.verifyFalse(d.proc.grpdly_corrected);
            % params.grpdly should be stored as 0 (clamped by parser default)
            testCase.verifyEqual(d.params.grpdly, 0, 'AbsTol', 0.01);
        end
    end

    %% --- Error handling ---
    methods (Test)
        function testErrorOnMissingFolder(testCase)
            testCase.verifyError( ...
                @() nmr.io.loadBruker('/nonexistent/path'), ...
                'nmr:io:loadBruker:notFound');
        end

        function testErrorOnMissingFid(testCase)
            emptyDir = fullfile(testCase.SynthDir, 'nofid');
            mkdir(emptyDir);
            fclose(fopen(fullfile(emptyDir, 'acqus'), 'w'));
            testCase.verifyError( ...
                @() nmr.io.loadBruker(emptyDir), ...
                'nmr:io:loadBruker:noFid');
        end

        function testErrorMsgIncludesAcqusStatus(testCase)
            % When fid is absent but acqus is present, error message
            % must confirm acqus existence (acqus present: true)
            emptyDir = fullfile(testCase.SynthDir, 'nofid_diag');
            mkdir(emptyDir);
            fclose(fopen(fullfile(emptyDir, 'acqus'), 'w'));
            try
                nmr.io.loadBruker(emptyDir);
                testCase.verifyFail('Expected error was not thrown');
            catch ME
                testCase.verifyTrue( ...
                    contains(ME.message, 'true'), ...
                    'Error message should state acqus present: true');
            end
        end

        function testErrorMsgIncludesDirContents(testCase)
            % When fid is absent, error message must list directory files
            emptyDir = fullfile(testCase.SynthDir, 'nofid_dirlisting');
            mkdir(emptyDir);
            fclose(fopen(fullfile(emptyDir, 'acqus'), 'w'));
            fclose(fopen(fullfile(emptyDir, 'pulseprogram'), 'w'));
            try
                nmr.io.loadBruker(emptyDir);
                testCase.verifyFail('Expected error was not thrown');
            catch ME
                testCase.verifyTrue( ...
                    contains(ME.message, 'acqus'), ...
                    'Error message should list directory contents including ''acqus''');
            end
        end

        function testErrorOnMissingAcqus(testCase)
            emptyDir = fullfile(testCase.SynthDir, 'noacqus');
            mkdir(emptyDir);
            fclose(fopen(fullfile(emptyDir, 'fid'), 'w'));
            testCase.verifyError( ...
                @() nmr.io.loadBruker(emptyDir), ...
                'nmr:io:loadBruker:noAcqus');
        end
    end

    %% --- P10: DTYPA missing (M3.7 Step 5) ---
    methods (Test)
        function testDtypaMissingDefaultsToInt32(testCase)
            % acqus without DTYPA line → loadBruker must succeed (defaults to int32)
            % and return valid FID (same as with explicit DTYPA=0).
            noDtDir = string(tempname); mkdir(noDtDir);
            testCase.addTeardown(@() rmdir(noDtDir, 's'));
            sp = generateSyntheticBruker(noDtDir, ...
                'BF1', 400, 'SW_h', 4000, 'npComplex', 256, ...
                'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.5], ...
                'omitDTYPA', true);           % no DTYPA line in acqus
            d = nmr.io.loadBruker(sp);
            testCase.verifyEqual(d.params.npts, 256, ...
                'npts should match npComplex even without DTYPA');
            testCase.verifyTrue(~isreal(d.raw.fid), ...
                'FID must be complex even when DTYPA is absent from acqus');
        end
    end

    %% --- D1 and pw parameters (ADR-014, S-01 Phase 3) ---
    methods (Test)
        function testD1Parameter(testCase)
            % ADR-014: D[1] from acqus must be stored as params.d1 (s)
            d1Dir = string(tempname); mkdir(d1Dir);
            testCase.addTeardown(@() rmdir(d1Dir, 's'));
            sp = generateSyntheticBruker(d1Dir, ...
                'BF1', 600, 'SW_h', 12000, 'npComplex', 1024, ...
                'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.5], ...
                'D1', 2.0);
            d = nmr.io.loadBruker(sp);
            testCase.verifyTrue(isfield(d.params, 'd1'), ...
                'params.d1 must be present when D[] array is in acqus');
            testCase.verifyEqual(d.params.d1, 2.0, 'AbsTol', 1e-9, ...
                'd1 must equal D[1] from acqus');
        end

        function testPwParameter(testCase)
            % ADR-014: P[1] from acqus must be stored as params.pw (us)
            pwDir = string(tempname); mkdir(pwDir);
            testCase.addTeardown(@() rmdir(pwDir, 's'));
            sp = generateSyntheticBruker(pwDir, ...
                'BF1', 600, 'SW_h', 12000, 'npComplex', 1024, ...
                'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.5], ...
                'P1', 11.5);
            d = nmr.io.loadBruker(sp);
            testCase.verifyTrue(isfield(d.params, 'pw'), ...
                'params.pw must be present when P[] array is in acqus');
            testCase.verifyEqual(d.params.pw, 11.5, 'AbsTol', 1e-9, ...
                'pw must equal P[1] from acqus (us)');
        end

        function testD1PwAbsentNotSet(testCase)
            % When D[]/P[] not in acqus, params.d1 and params.pw must NOT be set
            d = nmr.io.loadBruker(testCase.SynthPath);  % default generator: no D1/P1
            testCase.verifyFalse(isfield(d.params, 'd1'), ...
                'params.d1 must not be set when D[] array is absent from acqus');
            testCase.verifyFalse(isfield(d.params, 'pw'), ...
                'params.pw must not be set when P[] array is absent from acqus');
        end

        function testD1ParsedAfterStringArray_S09BUG01(testCase)
            % S09-BUG-01 regression: readAcqusArray consumed the next ##$D= header
            % line when it was reading a string-valued array (e.g. CPDPRG) and
            % broke without seeking back. Fix: fseek(fid, pos, 'bof') before break.
            %
            % Test: CPDPRG (string-valued array, 4 elements) placed BEFORE ##$D= in
            % acqus. After loadBruker, params.d1 must equal D[1]=1.5 and params.pw
            % must equal P[1]=7.0 (i.e. neither field is swallowed by CPDPRG parsing).
            bugDir = string(tempname); mkdir(bugDir);
            testCase.addTeardown(@() rmdir(bugDir, 's'));
            expDir = fullfile(bugDir, 'exp');
            mkdir(expDir);

            npts = 128;  % 128 complex points (TD=256)

            % Write acqus with CPDPRG string array BEFORE ##$D=
            acqusPath = fullfile(expDir, 'acqus');
            fout = fopen(acqusPath, 'w');
            fprintf(fout, '##TITLE= S09-BUG-01 regression acqus\n');
            fprintf(fout, '##JCAMP-DX= 5.00 Bruker JCAMP library\n');
            fprintf(fout, '##$BF1= 400.000000\n');
            fprintf(fout, '##$SW_h= 4000.000000\n');
            fprintf(fout, '##$TD= %d\n', npts * 2);
            fprintf(fout, '##$GRPDLY= 0\n');
            fprintf(fout, '##$DTYPA= 0\n');
            fprintf(fout, '##$BYTORDA= 0\n');
            fprintf(fout, '##$NUC1= <1H>\n');
            fprintf(fout, '##$PULPROG= <zg>\n');
            fprintf(fout, '##$TE= 298.0\n');
            % CPDPRG: 4-element string array placed BEFORE D[]
            % readAcqusArray reads these; str2num('<waltz16>') = [] so idx stays 0.
            % Bug: loop hits '##$D=' next, breaks without fseek -> D[] lost.
            % Fix: fseek(fid, pos, 'bof') before break -> D[] preserved.
            fprintf(fout, '##$CPDPRG= (0..3)\n');
            fprintf(fout, '<waltz16>\n');
            fprintf(fout, '<waltz16>\n');
            fprintf(fout, '<garp4>\n');
            fprintf(fout, '<garp4>\n');
            % D[] immediately follows CPDPRG — this is where the bug fired
            fprintf(fout, '##$D= (0..1)\n');
            fprintf(fout, '0 1.5\n');    % D[1] = 1.5 s  (d1)
            fprintf(fout, '##$P= (0..1)\n');
            fprintf(fout, '0 7.0\n');    % P[1] = 7.0 µs (pw)
            fprintf(fout, '##END=\n');
            fclose(fout);

            % Write minimal int32 FID (little-endian, interleaved re/im)
            rng(42, 'twister');
            re_raw  = int32(round(randn(npts, 1) * 1e6));
            im_raw  = int32(round(randn(npts, 1) * 1e6));
            interleaved = zeros(npts * 2, 1, 'int32');
            interleaved(1:2:end) = re_raw;
            interleaved(2:2:end) = im_raw;
            f = fopen(fullfile(expDir, 'fid'), 'w', 'ieee-le');
            fwrite(f, interleaved, 'int32');
            fclose(f);

            d = nmr.io.loadBruker(expDir);
            testCase.verifyTrue(isfield(d.params, 'd1'), ...
                'params.d1 must be parsed when CPDPRG string array precedes D[] in acqus');
            testCase.verifyEqual(d.params.d1, 1.5, 'AbsTol', 1e-9, ...
                'S09-BUG-01: d1 must equal D[1]=1.5 even when CPDPRG precedes D[]');
            testCase.verifyTrue(isfield(d.params, 'pw'), ...
                'params.pw must be parsed when P[] follows CPDPRG in acqus');
            testCase.verifyEqual(d.params.pw, 7.0, 'AbsTol', 1e-9, ...
                'S09-BUG-01: pw must equal P[1]=7.0 µs');
        end
    end

    %% --- FID signal fidelity (DTYPA=2 float64 round-trip) ---
    methods (Test)
        function testFidSignalFidelity_float64(testCase)
            % DTYPA=2 (float64) round-trip: loaded FID must match the synthetic
            % signal within float64 floating-point precision (bit-exact).
            % Bruker int32 (DTYPA=0) has quantisation error; float64 has none.
            % Equivalent of Varian's testKnownSignalRecovery for Bruker.
            rf64Dir = string(tempname); mkdir(rf64Dir);
            testCase.addTeardown(@() rmdir(rf64Dir, 's'));
            bf = 400.0; sw = 4000.0; npts = 512;
            freq = 100; amp = 1.0; T2 = 0.3;
            sp = generateSyntheticBruker(rf64Dir, ...
                'BF1', bf, 'SW_h', sw, 'npComplex', npts, ...
                'frequencies', freq, 'amplitudes', amp, 'T2', T2, ...
                'DTYPA', 2);   % float64 — lossless format
            d = nmr.io.loadBruker(sp);
            % Reconstruct expected FID using the same time vector as loadBruker
            % (at = npts/sw, linspace(0, at, npts))
            at = npts / sw;
            t  = linspace(0, at, npts)';
            expected = amp * exp(1i * 2*pi * freq .* t) .* exp(-t ./ T2);
            testCase.verifyEqual(d.raw.fid, expected, 'AbsTol', 1e-12, ...
                'DTYPA=2 float64 FID must match synthetic signal bit-exact (AbsTol=1e-12)');
        end

        function testGrpdlyShiftApplied(testCase)
            % Verify Bruker GRPDLY correction left-shifts the FID by round(grpdly)
            % points. Two datasets share the same underlying signal; grpdly=5
            % prepends 5 zeros to simulate the digital filter delay. After
            % loadBruker corrects the shift, the overlap region must match the
            % unshifted reference. Equivalent of JEOL testGrpdlyShiftApplied.
            shiftDir = string(tempname); mkdir(shiftDir);
            testCase.addTeardown(@() rmdir(shiftDir, 's'));
            d0Dir = fullfile(shiftDir, 'd0');
            d5Dir = fullfile(shiftDir, 'd5');
            mkdir(d0Dir); mkdir(d5Dir);
            sharedOpts = {'BF1', 400, 'SW_h', 4000, 'npComplex', 128, ...
                          'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.3], ...
                          'DTYPA', 2};   % float64 for bit-exact round-trip
            sp0 = generateSyntheticBruker(d0Dir, sharedOpts{:}, 'GRPDLY', 0);
            sp5 = generateSyntheticBruker(d5Dir, sharedOpts{:}, 'GRPDLY', 5);
            d0 = nmr.io.loadBruker(sp0);
            d5 = nmr.io.loadBruker(sp5);
            % Generator prepends 5 zeros; parser strips them via left-shift.
            % After correction: fid5(1:N-5) must equal fid0(1:N-5).
            shift = 5;
            n = size(d0.raw.fid, 1);
            testCase.verifyEqual(d5.raw.fid(1:n-shift), d0.raw.fid(1:n-shift), ...
                'AbsTol', 1e-10, ...
                'Bruker GRPDLY shift: corrected FID must match unshifted signal');
        end
    end

    %% --- NUC-A4: Bruker ¹⁹F nucleus tests (S-NUC-B1) ---
    methods (Test)
        function testNucleus19F(testCase)
            % S-NUC-B1: loadBruker must correctly parse nucleus=19F.
            % BF1=376.56 MHz matches real Avance NEO 400 19F experiments (F001-F003).
            f19Dir = string(tempname); mkdir(f19Dir);
            testCase.addTeardown(@() rmdir(f19Dir, 's'));
            sp = generateSyntheticBruker(f19Dir, ...
                'BF1', 376.56, 'SW_h', 90909, 'npComplex', 65536, ...
                'nucleus', '19F', 'GRPDLY', 68, ...
                'frequencies', [1000], 'amplitudes', [1.0], 'T2', [0.1]);
            d = nmr.io.loadBruker(sp);
            testCase.verifyEqual(d.params.nucleus, '19F', ...
                'S-NUC-B1: params.nucleus must be ''19F'' for 19F acqus');
        end

        function testNucleus19F_BF1Range(testCase)
            % S-NUC-B1: BF1 must be in the 300–500 MHz range for a 400 MHz 19F experiment.
            f19Dir = string(tempname); mkdir(f19Dir);
            testCase.addTeardown(@() rmdir(f19Dir, 's'));
            sp = generateSyntheticBruker(f19Dir, ...
                'BF1', 376.56, 'SW_h', 90909, 'npComplex', 65536, ...
                'nucleus', '19F', 'GRPDLY', 68, ...
                'frequencies', [1000], 'amplitudes', [1.0], 'T2', [0.1]);
            d = nmr.io.loadBruker(sp);
            testCase.verifyGreaterThan(d.params.bf, 300, ...
                'S-NUC-B1: bf must be > 300 MHz for 400 MHz 19F experiment');
            testCase.verifyLessThan(d.params.bf, 500, ...
                'S-NUC-B1: bf must be < 500 MHz for 400 MHz 19F experiment');
        end

        function testNucleus19F_GRPDLY68(testCase)
            % S-NUC-B1: GRPDLY=68 (TopSpin 4.x, Avance NEO) must be parsed and
            % grpdly_corrected=true. Reproduces F001/F002 (a-Glc-3h/a-Glc-3e).
            f19Dir = string(tempname); mkdir(f19Dir);
            testCase.addTeardown(@() rmdir(f19Dir, 's'));
            sp = generateSyntheticBruker(f19Dir, ...
                'BF1', 376.56, 'SW_h', 90909, 'npComplex', 1024, ...
                'nucleus', '19F', 'GRPDLY', 68, ...
                'frequencies', [1000], 'amplitudes', [1.0], 'T2', [0.1]);
            d = nmr.io.loadBruker(sp);
            testCase.verifyEqual(d.params.grpdly, 68, 'AbsTol', 0.01, ...
                'S-NUC-B1: grpdly must be 68 as written in acqus');
            testCase.verifyTrue(d.proc.grpdly_corrected, ...
                'S-NUC-B1: grpdly_corrected must be true when GRPDLY=68');
        end

        function testNucleus19F_SweepWidth(testCase)
            % S-NUC-B1: SW_h=90909 Hz (200 ppm at 376.56 MHz) must be parsed exactly.
            f19Dir = string(tempname); mkdir(f19Dir);
            testCase.addTeardown(@() rmdir(f19Dir, 's'));
            sp = generateSyntheticBruker(f19Dir, ...
                'BF1', 376.56, 'SW_h', 90909, 'npComplex', 65536, ...
                'nucleus', '19F', 'GRPDLY', 68, ...
                'frequencies', [1000], 'amplitudes', [1.0], 'T2', [0.1]);
            d = nmr.io.loadBruker(sp);
            testCase.verifyEqual(d.params.sw_hz, 90909, 'AbsTol', 1, ...
                'S-NUC-B1: sw_hz must match SW_h=90909 for 200 ppm 19F window');
        end

        function testNucleus19F_validatePass(testCase)
            % S-NUC-B1: validateNmrData must PASS for a 19F synthetic dataset.
            f19Dir = string(tempname); mkdir(f19Dir);
            testCase.addTeardown(@() rmdir(f19Dir, 's'));
            sp = generateSyntheticBruker(f19Dir, ...
                'BF1', 376.56, 'SW_h', 90909, 'npComplex', 1024, ...
                'nucleus', '19F', 'GRPDLY', 68, ...
                'frequencies', [1000], 'amplitudes', [1.0], 'T2', [0.1]);
            d = nmr.io.loadBruker(sp);
            testCase.verifyWarningFree( ...
                @() nmr.io.validateNmrData(d), ...
                'S-NUC-B1: validateNmrData must succeed without error for 19F dataset');
        end
    end
end
