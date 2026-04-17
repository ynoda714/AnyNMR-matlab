classdef TestLoadJeol < matlab.unittest.TestCase
% TestLoadJeol - Unit tests for nmr.io.loadJeol using synthetic data
%
% Run: addpath(genpath('src')); addpath('tests/util'); runtests('tests/unit/TestLoadJeol')

    properties
        SynthDir  string   % base temp directory
        JdfPath   string   % synthetic.jdf file
        Opts      struct   % generation options used for default test data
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
            testCase.Opts.bf          = 400.0;
            testCase.Opts.sw_hz       = 4000.0;
            testCase.Opts.npComplex   = 1024;
            testCase.Opts.nucleus     = '1H';
            testCase.Opts.solvent     = 'CDCl3';
            testCase.Opts.frequencies = [100, 250];
            testCase.Opts.amplitudes  = [1.0, 0.5];
            testCase.Opts.T2          = [0.5, 0.3];

            testCase.JdfPath = generateSyntheticJeol(testCase.SynthDir, ...
                'bf',          testCase.Opts.bf, ...
                'sw_hz',       testCase.Opts.sw_hz, ...
                'npComplex',   testCase.Opts.npComplex, ...
                'nucleus',     testCase.Opts.nucleus, ...
                'solvent',     testCase.Opts.solvent, ...
                'frequencies', testCase.Opts.frequencies, ...
                'amplitudes',  testCase.Opts.amplitudes, ...
                'T2',          testCase.Opts.T2);
        end
    end

    %% --- Required structural fields ---
    methods (Test)
        function testStructureCreated(testCase)
            d = nmr.io.loadJeol(testCase.JdfPath);
            testCase.verifyClass(d, 'struct');
        end

        function testRequiredRawFields(testCase)
            d = nmr.io.loadJeol(testCase.JdfPath);
            testCase.verifyTrue(isfield(d.raw, 'fid'));
            testCase.verifyTrue(isfield(d.raw, 'dim'));
            testCase.verifyTrue(isfield(d.raw, 'time'));
        end

        function testRequiredParamFields(testCase)
            d = nmr.io.loadJeol(testCase.JdfPath);
            testCase.verifyTrue(isfield(d.params, 'bf'));
            testCase.verifyTrue(isfield(d.params, 'sw_hz'));
            testCase.verifyTrue(isfield(d.params, 'npts'));
            testCase.verifyTrue(isfield(d.params, 'nucleus'));
            testCase.verifyTrue(isfield(d.params, 'ref_ppm'));
        end

        function testRequiredProcFields(testCase)
            d = nmr.io.loadJeol(testCase.JdfPath);
            testCase.verifyFalse(d.proc.isFT);
            testCase.verifyFalse(d.proc.isPhased);
        end

        function testRequiredInfoFields(testCase)
            d = nmr.io.loadJeol(testCase.JdfPath);
            testCase.verifyEqual(d.info.vendor, 'JEOL');
            testCase.verifyTrue(isfield(d.info, 'source_path'));
            testCase.verifyTrue(isfield(d.info, 'orig_header'));
        end
    end

    %% --- Parameter values ---
    methods (Test)
        function testBF(testCase)
            d = nmr.io.loadJeol(testCase.JdfPath);
            testCase.verifyEqual(d.params.bf, 400.0, 'AbsTol', 1e-9);
        end

        function testSweepWidth(testCase)
            d = nmr.io.loadJeol(testCase.JdfPath);
            testCase.verifyEqual(d.params.sw_hz, 4000.0, 'AbsTol', 1e-9);
        end

        function testComplexPoints(testCase)
            d = nmr.io.loadJeol(testCase.JdfPath);
            testCase.verifyEqual(d.params.npts, 1024);
        end

        function testNucleus(testCase)
            d = nmr.io.loadJeol(testCase.JdfPath);
            testCase.verifyEqual(d.params.nucleus, '1H');
        end

        function testRefPpmZero(testCase)
            % Synthetic JDF has no context x_offset -> ref_ppm must be 0 (carrier-relative)
            d = nmr.io.loadJeol(testCase.JdfPath);
            testCase.verifyEqual(d.params.ref_ppm, 0);
        end

        function testRefPpmFromContextXOffset(testCase)
            % CAL-01x: When context block contains x_offset, loadJeol sets
            % ref_ppm = x_offset and carrier_relative = false (JEOL-FID-01).
            xoff = -100;  % representative 19F value
            jdfXoff = generateSyntheticJeol(testCase.SynthDir, ...
                'bf', 376.171054, 'sw_hz', 75758, 'npComplex', 256, ...
                'nucleus', '19F', ...
                'frequencies', [11325], 'amplitudes', [1.0], 'T2', [0.3], ...
                'data_start', 4096, 'context_x_offset_ppm', xoff);
            d = nmr.io.loadJeol(jdfXoff);
            testCase.verifyEqual(d.params.ref_ppm, double(xoff), ...
                'CAL-01x: ref_ppm must equal context x_offset value');
            testCase.verifyFalse(d.info.carrier_relative, ...
                'CAL-01x: carrier_relative must be false when x_offset is applied');
        end

        function testVendorIsJeol(testCase)
            d = nmr.io.loadJeol(testCase.JdfPath);
            testCase.verifyEqual(d.info.vendor, 'JEOL');
        end

        function testRawDimIs1(testCase)
            d = nmr.io.loadJeol(testCase.JdfPath);
            testCase.verifyEqual(d.raw.dim, 1);
        end
    end

    %% --- FID data integrity ---
    methods (Test)
        function testFidDimensions(testCase)
            d = nmr.io.loadJeol(testCase.JdfPath);
            testCase.verifySize(d.raw.fid, [1024, 1]);
        end

        function testFidIsComplex(testCase)
            d = nmr.io.loadJeol(testCase.JdfPath);
            testCase.verifyFalse(isreal(d.raw.fid));
        end

        function testFidTypeIsDouble(testCase)
            d = nmr.io.loadJeol(testCase.JdfPath);
            testCase.verifyClass(d.raw.fid, 'double');
        end

        function testFidNotAllZero(testCase)
            d = nmr.io.loadJeol(testCase.JdfPath);
            testCase.verifyGreaterThan(max(abs(d.raw.fid)), 0);
        end

        function testTimeAxis(testCase)
            d = nmr.io.loadJeol(testCase.JdfPath);
            % Time axis: dwell-based, t(k) = (k-1)/sw_hz
            expectedEnd = (1024 - 1) / 4000;
            testCase.verifyEqual(d.raw.time(1),   0,           'AbsTol', 1e-12);
            testCase.verifyEqual(d.raw.time(end), expectedEnd, 'RelTol', 1e-6);
            testCase.verifyLength(d.raw.time, 1024);
        end

        function testNptsMatchesFidRows(testCase)
            d = nmr.io.loadJeol(testCase.JdfPath);
            testCase.verifyEqual(d.params.npts, size(d.raw.fid, 1));
        end
    end

    %% --- Directory-based loading ---
    methods (Test)
        function testAcceptFolderPath(testCase)
            % loadJeol should work when given a folder that contains one .jdf file.
            % Use a dedicated subfolder to avoid interference with other test files.
            folderDir = fullfile(testCase.SynthDir, 'folder_test');
            mkdir(folderDir);
            generateSyntheticJeol(folderDir, 'bf', 400, 'sw_hz', 4000, 'npComplex', 512);
            d = nmr.io.loadJeol(folderDir);
            testCase.verifyEqual(d.info.vendor, 'JEOL');
            testCase.verifyEqual(d.params.npts, 512);
        end
    end

    %% --- Error handling ---
    methods (Test)
        function testErrorOnMissingFile(testCase)
            testCase.verifyError( ...
                @() nmr.io.loadJeol('/nonexistent/path/file.jdf'), ...
                'nmr:io:loadJeol:notFound');
        end

        function testErrorOnNoJdfInFolder(testCase)
            emptyDir = fullfile(testCase.SynthDir, 'empty_nojdf');
            mkdir(emptyDir);
            testCase.verifyError( ...
                @() nmr.io.loadJeol(emptyDir), ...
                'nmr:io:loadJeol:noJdf');
        end

        function testErrorOnInvalidMagic(testCase)
            badFile = fullfile(testCase.SynthDir, 'bad_magic.jdf');
            fout = fopen(badFile, 'wb');
            fwrite(fout, zeros(1, 2048, 'uint8'), 'uint8');  % all zeros, no magic
            fclose(fout);
            testCase.verifyError( ...
                @() nmr.io.loadJeol(badFile), ...
                'nmr:io:loadJeol:invalidMagic');
        end

        function testErrorOnWrongExtension(testCase)
            txtFile = fullfile(testCase.SynthDir, 'notajdf.txt');
            fclose(fopen(txtFile, 'w'));
            testCase.verifyError( ...
                @() nmr.io.loadJeol(txtFile), ...
                'nmr:io:loadJeol:invalidExt');
        end
    end

    %% --- P01: JEOL 2D heteronuclear F1 BF fallback (M3.7) ---
    methods (Test)
        function testJeol2dHeteronuclearMissingYOffsetErrors(testCase)
            % P01: Y_OFFSET absent + F1/F2 nuclei differ → must error
            % HSQC/HMBC have different nuclei (e.g., 1H vs 13C).
            % Using F2 BF as F1 BF would give a wrong ppm axis, so an
            % error must be raised instead of silently falling back.
            dir2D = fullfile(testCase.SynthDir, 'p01_hetero');
            mkdir(dir2D);
            jdf2D = generateSyntheticJeol2D(dir2D, ...
                'nucleus',  '1H', ...
                'nucleus2', '13C', ...
                'bf2_hz',   NaN);   % NaN = omit Y_OFFSET block
            testCase.verifyError( ...
                @() nmr.io.loadJeol(jdf2D), ...
                'nmr:io:loadJeol:missingF1BF');
        end

        function testJeol2dHomonuclearMissingYOffsetFallback(testCase)
            % P01: Y_OFFSET absent + F1/F2 same nucleus → warn + fallback
            % COSY/NOESY are homonuclear; F1 BF = F2 BF is physically correct.
            % loadJeol should succeed and set params.bf_f1 == params.bf.
            dir2D = fullfile(testCase.SynthDir, 'p01_homo');
            mkdir(dir2D);
            jdf2D = generateSyntheticJeol2D(dir2D, ...
                'nucleus',  '1H', ...
                'nucleus2', '1H', ...
                'bf2_hz',   NaN);   % NaN = omit Y_OFFSET block
            d = nmr.io.loadJeol(jdf2D);
            testCase.verifyEqual(d.raw.dim, 2);
            testCase.verifyEqual(d.params.bf_f1, d.params.bf, 'AbsTol', 1e-9, ...
                'homonuclear fallback: bf_f1 must equal bf');
        end
    end

    %% --- GRPDLY-01c: Digital filter correction (M4.6) ---
    methods (Test)
        function testGrpdlyZeroFlagFalse(testCase)
            % grpdly=0 (no DECIMATION_REG) → grpdly_corrected must be false
            d = nmr.io.loadJeol(testCase.JdfPath);
            testCase.verifyFalse(d.proc.grpdly_corrected, ...
                'grpdly_corrected must be false when DECIMATION_REG=0');
        end

        function testGrpdlyNonzeroFlagTrue(testCase)
            % grpdly=7 (DECIMATION_REG block present) → grpdly_corrected must be true
            grpdlyDir = string(tempname); mkdir(grpdlyDir);
            testCase.addTeardown(@() rmdir(grpdlyDir, 's'));
            jdfGrpdly = generateSyntheticJeol(grpdlyDir, ...
                'bf', 400.0, 'sw_hz', 4000.0, 'npComplex', 256, ...
                'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.3], ...
                'grpdly', 7);
            d = nmr.io.loadJeol(jdfGrpdly);
            testCase.verifyTrue(d.proc.grpdly_corrected, ...
                'grpdly_corrected must be true when DECIMATION_REG>0');
        end

        function testGrpdlyShiftApplied(testCase)
            % Verify that FID is left-shifted by round(grpdly) points.
            % Compare grpdly=0 vs grpdly=5: first 5 points of shifted FID
            % should equal points 6..end of the unshifted FID.
            grpdlyDir = string(tempname); mkdir(grpdlyDir);
            testCase.addTeardown(@() rmdir(grpdlyDir, 's'));

            grpdlyDir0 = fullfile(grpdlyDir, 'd0');
            grpdlyDir5 = fullfile(grpdlyDir, 'd5');
            mkdir(grpdlyDir0); mkdir(grpdlyDir5);

            sharedOpts = {'bf', 400.0, 'sw_hz', 4000.0, 'npComplex', 128, ...
                          'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.3]};

            jdf0 = generateSyntheticJeol(grpdlyDir0, sharedOpts{:}, 'grpdly', 0);
            jdf5 = generateSyntheticJeol(grpdlyDir5, sharedOpts{:}, 'grpdly', 5);

            d0 = nmr.io.loadJeol(jdf0);
            d5 = nmr.io.loadJeol(jdf5);

            % After applying grpdly=5 shift, fid5(1:end-5) ≈ fid0(6:end)
            % (tail is zeroed by correctGrpdly)
            shift = 5;
            n = size(d0.raw.fid, 1);
            testCase.verifyEqual(d5.raw.fid(1:n-shift), d0.raw.fid(shift+1:end), ...
                'RelTol', 1e-10, 'GRPDLY shift: fid5(1:n-5) must equal fid0(6:end)');
        end
    end

    %% --- CAL-01g: SHIM_DELAY_STATE solvent fallback (M4.7 Phase A) ---
    methods (Test)
        function testNormalSolventReadDirectly(testCase)
            % When SOLVENT is a real chemical name (e.g., 'CDCl3'),
            % it must be stored directly without fallback.
            d = nmr.io.loadJeol(testCase.JdfPath);  % default solvent = 'CDCl3'
            testCase.verifyEqual(d.params.solvent, 'CDCl3');
        end

        function testSpinOffWithShimDelaySolventFallback(testCase)
            % When SOLVENT = 'SPIN OFF' (spinner status, not solvent name) AND
            % SHIM_DELAY_STATE = 'DMSO-D6', the parser must use SHIM_DELAY_STATE.
            spinDir = fullfile(testCase.SynthDir, 'spin_off');
            mkdir(spinDir);
            jdfSpin = generateSyntheticJeol(spinDir, ...
                'bf', 400.0, 'sw_hz', 4000.0, 'npComplex', 256, ...
                'solvent', 'SPIN OFF', ...
                'shim_delay_state', 'DMSO-D6', ...
                'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.5]);
            d = nmr.io.loadJeol(jdfSpin);
            testCase.verifyEqual(d.params.solvent, 'DMSO-D6', ...
                'CAL-01g: SPIN OFF solvent must be replaced by shim_delay_state');
        end

        function testSpinOffWithoutShimDelayKeepsSpinOff(testCase)
            % When SOLVENT = 'SPIN OFF' but no SHIM_DELAY_STATE block exists,
            % the raw spinner-status string is kept (no crash, no silent change).
            spinDir2 = fullfile(testCase.SynthDir, 'spin_off_nofallback');
            mkdir(spinDir2);
            jdfSpin2 = generateSyntheticJeol(spinDir2, ...
                'bf', 400.0, 'sw_hz', 4000.0, 'npComplex', 256, ...
                'solvent', 'SPIN OFF', ...
                'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.5]);
            d = nmr.io.loadJeol(jdfSpin2);
            % No shim_delay_state → solvent stays as-is (no crash, raw value preserved)
            testCase.verifyEqual(d.params.solvent, 'SPIN OFF');
        end

        function testRegularSolventIgnoresShimDelay(testCase)
            % When SOLVENT is a real chemical name, SHIM_DELAY_STATE is ignored.
            shimDir = fullfile(testCase.SynthDir, 'real_solvent_shim');
            mkdir(shimDir);
            jdfShim = generateSyntheticJeol(shimDir, ...
                'bf', 400.0, 'sw_hz', 4000.0, 'npComplex', 256, ...
                'solvent', 'D2O', ...
                'shim_delay_state', 'DMSO-D6', ...
                'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.5]);
            d = nmr.io.loadJeol(jdfShim);
            % 'D2O' is a real solvent → shim_delay_state fallback must NOT override it
            testCase.verifyEqual(d.params.solvent, 'D2O', ...
                'Real solvent name must not be overridden by shim_delay_state');
        end
    end

    %% --- S03-T1/T2/T3: binary header + first_point_corr_skip (Phase 3) ---
    methods (Test)
        function testFirstPointCorrSkipFlag(testCase)
            % S03-T3: JEOL 1D must set first_point_corr_skip=true so that
            % doFFT skips the standard t=0 first-point correction (which only
            % applies to non-GRPDLY-corrected data).
            d = nmr.io.loadJeol(testCase.JdfPath);
            testCase.verifyTrue(d.proc.first_point_corr_skip, ...
                'S03-T3: JEOL 1D data must set proc.first_point_corr_skip=true');
        end

        function testBinHdrNptsAndDataStartOverride(testCase)
            % S03-T1/T2: Verify that binary header fields (bytes 176 and 1284)
            % are used as authoritative npts and data_start for standard JDF files.
            % generateSyntheticJeol data_start>0 mode embeds these fields.
            rlDir = fullfile(testCase.SynthDir, 'binhdr_npts_ds');
            mkdir(rlDir);
            jdfRL = generateSyntheticJeol(rlDir, ...
                'bf', 400.0, 'sw_hz', 4000.0, 'npComplex', 256, ...
                'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.3], ...
                'data_start', 2048);
            d = nmr.io.loadJeol(jdfRL);
            % npts from binary header must match the actual complex points
            testCase.verifyEqual(d.params.npts, 256, ...
                'S03-T1: npts must equal binary header data_points[0]');
            testCase.verifySize(d.raw.fid, [256, 1], ...
                'S03-T2: FID must have 256 rows when data_start is read from binary header');
            % FID must be the expected sinusoidal signal (not garbage from wrong offset)
            testCase.verifyGreaterThan(max(abs(d.raw.fid)), 0.1, ...
                'S03-T2: FID read from correct data_start must contain valid signal');
        end

        function testBinHdrDataStartOffsetFidIntegrity(testCase)
            % S03-T2: When data_start != filesize-npts*16, the binary header
            % data_start value must be used; reading from the wrong offset would
            % yield nearly-zero or NaN values (padding bytes interpreted as float64).
            rlDir2 = fullfile(testCase.SynthDir, 'binhdr_offset_check');
            mkdir(rlDir2);
            npts_check = 128;
            jdfRL2 = generateSyntheticJeol(rlDir2, ...
                'bf', 500.0, 'sw_hz', 5000.0, 'npComplex', npts_check, ...
                'frequencies', [200], 'amplitudes', [1.0], 'T2', [0.4], ...
                'data_start', 4096);   % large padding: old formula would fail
            d = nmr.io.loadJeol(jdfRL2);
            testCase.verifyEqual(d.params.npts, npts_check);
            % The first FID point should be the amplitude ~1.0 (damped sinusoid at t=0)
            % JDF stores float64: amplitude at t=0 must be bit-exact (no quantisation).
            testCase.verifyEqual(abs(d.raw.fid(1)), 1.0, 'AbsTol', 1e-10, ...
                'S03-T2: FID(1) amplitude must equal 1.0 (float64 exact, correct data_start)');
        end

        function testContextBlockGrpdlyExtraction(testCase)
            % S03-T3: When the JDF context block contains the pattern
            %   r: NNN( MMM),g: GGG
            % the g: value must be used as grpdly (not the DECIMATION_REG float64 value).
            ctxDir = fullfile(testCase.SynthDir, 'ctx_grpdly');
            mkdir(ctxDir);
            jdfCtx = generateSyntheticJeol(ctxDir, ...
                'bf', 400.0, 'sw_hz', 4000.0, 'npComplex', 256, ...
                'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.3], ...
                'grpdly',         7.5, ...   % DECIMATION_REG float value (X90 pulse µs)
                'data_start',     2048, ...  % real layout needed for context block
                'context_grpdly', 23);       % authoritative group delay from context block
            d = nmr.io.loadJeol(jdfCtx);
            % Context block g:23 must win over DECIMATION_REG float 7.5
            testCase.verifyEqual(d.params.grpdly, 23, ...
                'S03-T3: grpdly must come from context block g: field (not DECIMATION_REG float)');
            testCase.verifyTrue(d.proc.grpdly_corrected, ...
                'S03-T3: grpdly_corrected must be true when context grpdly > 0');
        end

        function testDecimationRateZeroUsesOnsetGrpdly(testCase)
            % S03-T3b: When context block contains "decimation_rate = 0;" the
            % r:NNN,g:GGG pattern (inactive filter params) must be IGNORED.
            % Pass 0c onset detection should then estimate grpdly from the FID peak
            % position. fid_onset_delay=25 shifts the FID peak to position 26, so the
            % expected onset grpdly = 25 (max_k-1).
            drDir = fullfile(testCase.SynthDir, 'dr_zero_onset');
            mkdir(drDir);
            jdfDR = generateSyntheticJeol(drDir, ...
                'bf', 400.0, 'sw_hz', 4000.0, 'npComplex', 256, ...
                'frequencies', [100], 'amplitudes', [1.0], 'T2', [0.5], ...
                'grpdly',                    49, ...  % DECIMATION_REG (inactive, X90 µs)
                'data_start',              4096, ...  % real layout for context + onset
                'context_grpdly',            49, ...  % pulse program r:NNN,g:49 (inactive)
                'context_decimation_rate',    0, ...  % explicitly off → Skip r:NNN,g:NNN
                'fid_onset_delay',           25);     % FID peak at position 26
            d = nmr.io.loadJeol(jdfDR);
            % onset detection (Pass 0c) must produce grpdly = 25
            testCase.verifyEqual(d.params.grpdly, 25, ...
                'S03-T3b: decimation_rate=0 must skip pulse-prog g: field; onset grpdly must be used');
            testCase.verifyTrue(d.proc.grpdly_corrected, ...
                'S03-T3b: grpdly_corrected must be true after onset-based correction');
        end
    end

    %% --- S05 Phase 3: 19F JEOL specific value tests ---
    methods (Test)
        function testNucleusNormalizationFluorineTo19F(testCase)
            % S05-T1: JEOL stores nucleus as long-form 'Fluorine' in X_PRESCANS.
            % normalizeJeolNucleus must convert 'Fluorine' -> '19F'.
            % This is a regression test for the Phase 2 confirmed conversion path.
            f19Dir = fullfile(testCase.SynthDir, 's05_fluorine_norm');
            mkdir(f19Dir);
            jdf19F = generateSyntheticJeol(f19Dir, ...
                'bf',        376.171054, ...
                'sw_hz',     75758.0, ...
                'npComplex', 256, ...
                'nucleus',   'Fluorine', ...
                'frequencies', [-26287], 'amplitudes', [1.0], 'T2', [0.01]);
            d = nmr.io.loadJeol(jdf19F);
            testCase.verifyEqual(d.params.nucleus, '19F', ...
                'S05-T1: JEOL long-form "Fluorine" must be normalized to "19F"');
        end

        function testFidConjugation_JeolFidO1_ImagSign(testCase)
            % S05-T2 / JEOL-FID-01 regression: loadJeol must apply conj() to the raw FID.
            % JEOL hardware stores FID with -sin imaginary convention; conj() corrects this.
            %
            % Verification: For a synthetic FID with positive frequency (f > 0),
            % the stored imaginary part at t=dt is sin(2*pi*f*dt) > 0.
            % After conj(), imag(d.raw.fid(2)) = -sin(2*pi*f*dt) < 0.
            conjDir = fullfile(testCase.SynthDir, 's05_fid_conj');
            mkdir(conjDir);
            sw_hz = 20000.0;
            f_pos = 3000.0;  % positive offset (Hz), sin(2*pi*3000/20000) > 0
            jdfConj = generateSyntheticJeol(conjDir, ...
                'bf',        376.171054, ...
                'sw_hz',     sw_hz, ...
                'npComplex', 256, ...
                'nucleus',   '19F', ...
                'frequencies', [f_pos], 'amplitudes', [1.0], 'T2', [0.02]);
            d = nmr.io.loadJeol(jdfConj);
            % At t = dt = 1/sw_hz, stored imag > 0, so after conj, imag < 0
            testCase.verifyLessThan(imag(d.raw.fid(2)), 0, ...
                'JEOL-FID-01: After loadJeol, imag(fid(2)) must be negative for f>0 (conj applied)');
        end

        function testBF_19F_368MHz(testCase)
            % S05-T3: bf value test for 19F JDF (JEOL ECZ 400 MHz instrument).
            % Verifies that the float64 bf value is recovered with machine precision.
            bf19F = 376.171054;
            bfDir = fullfile(testCase.SynthDir, 's05_bf_19f');
            mkdir(bfDir);
            jdf19Fbf = generateSyntheticJeol(bfDir, ...
                'bf',        bf19F, ...
                'sw_hz',     75758.0, ...
                'npComplex', 256, ...
                'nucleus',   '19F', ...
                'frequencies', [-26287], 'amplitudes', [1.0], 'T2', [0.01]);
            d = nmr.io.loadJeol(jdf19Fbf);
            testCase.verifyEqual(d.params.bf, bf19F, 'AbsTol', 1e-9, ...
                'S05-T3: bf for 19F (376.171054 MHz) must be recovered with float64 precision');
        end
    end

    %% --- NUC-A: 13C nucleus normalization (NUC-A1/A2) ---
    methods (Test)
        function testNucleusNormalizationCarbon13To13C(testCase)
            % NUC-A: JEOL chemserv stores nucleus as 'Carbon13' in X_PRESCANS.
            % normalizeJeolNucleus must convert 'Carbon13' -> '13C'.
            % Synthetic JDF with nucleus='Carbon13' must yield params.nucleus='13C'.
            c13Dir = fullfile(testCase.SynthDir, 'nuc_a_carbon13_norm');
            mkdir(c13Dir);
            jdf13C = generateSyntheticJeol(c13Dir, ...
                'bf',        100.525303, ...
                'sw_hz',     25252.5253, ...
                'npComplex', 256, ...
                'nucleus',   'Carbon13', ...
                'frequencies', [5000], 'amplitudes', [1.0], 'T2', [0.1]);
            d = nmr.io.loadJeol(jdf13C);
            testCase.verifyEqual(d.params.nucleus, '13C', ...
                'NUC-A: JEOL long-form "Carbon13" must be normalized to "13C"');
        end

        function testNucleusNormalizationCarbonTo13C(testCase)
            % NUC-A: JEOL Rutin-style JDF stores nucleus as 'Carbon'.
            % normalizeJeolNucleus must also convert 'Carbon' -> '13C'.
            cDir = fullfile(testCase.SynthDir, 'nuc_a_carbon_norm');
            mkdir(cDir);
            jdfC = generateSyntheticJeol(cDir, ...
                'bf',        100.525303, ...
                'sw_hz',     25252.5253, ...
                'npComplex', 256, ...
                'nucleus',   'Carbon', ...
                'frequencies', [5000], 'amplitudes', [1.0], 'T2', [0.1]);
            d = nmr.io.loadJeol(jdfC);
            testCase.verifyEqual(d.params.nucleus, '13C', ...
                'NUC-A: JEOL long-form "Carbon" must be normalized to "13C"');
        end

        function testNucleusNormalizationAlreadyStandard13C(testCase)
            % NUC-A: Some JEOL JDFs store '13C' directly (already standard).
            % normalizeJeolNucleus must return '13C' unchanged.
            std13Dir = fullfile(testCase.SynthDir, 'nuc_a_13c_passthrough');
            mkdir(std13Dir);
            jdfStd = generateSyntheticJeol(std13Dir, ...
                'bf',        100.525303, ...
                'sw_hz',     25252.5253, ...
                'npComplex', 256, ...
                'nucleus',   '13C', ...
                'frequencies', [5000], 'amplitudes', [1.0], 'T2', [0.1]);
            d = nmr.io.loadJeol(jdfStd);
            testCase.verifyEqual(d.params.nucleus, '13C', ...
                'NUC-A: Already-standard "13C" must pass through normalizeJeolNucleus unchanged');
        end

        function testJeol13C_BF_and_SW_ValueMatch(testCase)
            % NUC-A Phase 1: bf and sw_hz for 13C JDF must match nmrglue.
            % Reference (nmrglue 0.12-dev on CCS_0037):
            %   x_freq  = 100.525303 MHz  (bf)
            %   x_sweep_clipped = 25252.5253 Hz  (sw_hz)
            % Verified 2026-04-08 (batch run: 20260408_065626, CCS_0037).
            c13ValDir = fullfile(testCase.SynthDir, 'nuc_a_13c_val');
            mkdir(c13ValDir);
            jdf13CVal = generateSyntheticJeol(c13ValDir, ...
                'bf',        100.525303, ...
                'sw_hz',     25252.5253, ...
                'npComplex', 256, ...
                'nucleus',   'Carbon13', ...
                'frequencies', [5000], 'amplitudes', [1.0], 'T2', [0.1]);
            d = nmr.io.loadJeol(jdf13CVal);
            testCase.verifyEqual(d.params.bf,    100.525303, 'AbsTol', 1e-6, ...
                'NUC-A: bf for 13C (100.525303 MHz) must match nmrglue reference');
            testCase.verifyEqual(d.params.sw_hz, 25252.5253, 'AbsTol', 1e-3, ...
                'NUC-A: sw_hz for 13C (25252.5253 Hz) must match nmrglue reference');
        end
    end

    %% --- NUC-A9: X_PRESCANS 8-byte truncation normalization ---
    % JEOL Delta stores nucleus names in the 8-byte X_PRESCANS value field.
    % Names longer than 8 chars are silently truncated by the JEOL firmware:
    %   'Phosphorus' (10 chars) -> 'Phosphor'  (discovered by chemserv JDF scan, NUC-A9 2026-04-08)
    %   'Deuterium'  (9 chars)  -> 'Deuteriu'
    % normalizeJeolNucleus must correctly map these truncated forms.
    methods (Test)
        function testNucleusNormalizationPhosphorTo31P(testCase)
            % NUC-A9: JEOL chemserv ³¹P JDF stores nucleus as 'Phosphor' in X_PRESCANS
            % (8-byte truncation of 'Phosphorus', 10 chars → 8 chars).
            % normalizeJeolNucleus must convert 'Phosphor' -> '31P'.
            % Verified by binary scan of 373 chemserv ³¹P JDF files (2026-04-08).
            pDir = fullfile(testCase.SynthDir, 'nuc_a9_phosphor_norm');
            mkdir(pDir);
            jdfP = generateSyntheticJeol(pDir, ...
                'bf',        161.9, ...
                'sw_hz',     65000.0, ...
                'npComplex', 256, ...
                'nucleus',   'Phosphor', ...
                'frequencies', [0], 'amplitudes', [1.0], 'T2', [0.05]);
            d = nmr.io.loadJeol(jdfP);
            testCase.verifyEqual(d.params.nucleus, '31P', ...
                'NUC-A9: JDF 8-byte truncated "Phosphor" must be normalized to "31P"');
        end

        function testNucleusNormalizationDeuteriuTo2H(testCase)
            % NUC-A9: 'Deuterium' (9 chars) truncated to 'Deuteriu' in JDF X_PRESCANS.
            % normalizeJeolNucleus must convert 'Deuteriu' -> '2H'.
            dDir = fullfile(testCase.SynthDir, 'nuc_a9_deuteriu_norm');
            mkdir(dDir);
            jdfD = generateSyntheticJeol(dDir, ...
                'bf',        61.4, ...
                'sw_hz',     15000.0, ...
                'npComplex', 256, ...
                'nucleus',   'Deuteriu', ...
                'frequencies', [0], 'amplitudes', [1.0], 'T2', [0.05]);
            d = nmr.io.loadJeol(jdfD);
            testCase.verifyEqual(d.params.nucleus, '2H', ...
                'NUC-A9: JDF 8-byte truncated "Deuteriu" must be normalized to "2H"');
        end
    end
end
