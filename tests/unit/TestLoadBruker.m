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
            d = nmr.io.loadBruker(testCase.SynthPath);
            testCase.verifyEqual(d.params.ref_ppm, 0);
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
end
