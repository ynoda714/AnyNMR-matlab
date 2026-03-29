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
            d = nmr.io.loadJeol(testCase.JdfPath);
            testCase.verifyEqual(d.params.ref_ppm, 0);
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
end
