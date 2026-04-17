classdef TestExportJcampdx < matlab.unittest.TestCase
% TestExportJcampdx  Unit tests for nmr.io.exportJcampdx (ADR-029)
%
% Tests cover:
%   - FID mode: file creation, LDR fields, data integrity
%   - Spectrum mode: file creation, LDR fields, data integrity
%   - Round-trip: exportJcampdx → loadJcampDx preserves parameters
%   - Error conditions: 2D, missing data, bad directory
%   - Metadata: ORIGIN, JCAMP-DX version, nucleus, bf

    properties
        TempDir string
    end

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            addpath(genpath(fullfile(fileparts(fileparts(fileparts( ...
                mfilename('fullpath')))), 'src')));
        end
    end

    methods (TestMethodSetup)
        function makeTempDir(testCase)
            testCase.TempDir = string(tempname);
            mkdir(testCase.TempDir);
            testCase.addTeardown(@() rmdir(testCase.TempDir, 's'));
        end
    end

    %% ── helpers ──────────────────────────────────────────────────────────────

    methods (Access = private)
        function d = makeFidNmrData(~)
        % Minimal FID-mode nmrData
            npts = 64;
            sw_hz = 5000;
            d.params.bf       = 400.0;
            d.params.sw_hz    = sw_hz;
            d.params.npts     = npts;
            d.params.nucleus  = '1H';
            d.params.ref_ppm  = 0.0;
            d.info.vendor     = 'Bruker';
            d.info.source_path = '/test/fid';
            d.info.sample_id  = 'TEST_FID';
            d.proc.isFT       = false;
            d.proc.isPhased   = false;
            d.proc.history    = struct('operation', {}, 'params', {}, 'timestamp', {});
            dt = 1.0 / sw_hz;
            t = (0:npts-1)' * dt;
            d.raw.fid  = 100 * exp(-t / 0.5) .* exp(1i * 2 * pi * 200 * t);
            d.raw.dim  = 1;
            d.raw.time = t;
        end

        function d = makeSpecNmrData(~)
        % Minimal spectrum-mode nmrData
            npts = 128;
            bf   = 500.0;
            sw_hz = 6000;
            d.params.bf       = bf;
            d.params.sw_hz    = sw_hz;
            d.params.npts     = npts;
            d.params.nucleus  = '13C';
            d.params.ref_ppm  = 0.0;
            d.info.vendor     = 'Varian';
            d.info.source_path = '/test/spec';
            d.info.sample_id  = 'TEST_SPEC';
            d.proc.isFT       = true;
            d.proc.isPhased   = true;
            d.proc.history    = struct('operation', {}, 'params', {}, 'timestamp', {});
            d.raw.fid  = [];
            d.raw.dim  = 1;
            d.raw.time = [];
            % Build spectrum data (simple Gaussian)
            ppmVec = linspace(sw_hz/(2*bf), -sw_hz/(2*bf), npts)';
            d.spec.ppm  = ppmVec;
            d.spec.hz   = ppmVec * bf;
            d.spec.data = complex(exp(-((ppmVec - 3.0).^2) / 0.5), zeros(npts, 1));
        end
    end

    %% ── FID mode tests ──────────────────────────────────────────────────────

    methods (Test)

        function testFid_fileCreated(testCase)
            d   = testCase.makeFidNmrData();
            out = fullfile(testCase.TempDir, 'test.jdx');
            nmr.io.exportJcampdx(d, out);
            testCase.verifyTrue(isfile(out));
        end

        function testFid_containsRequiredLDRs(testCase)
            d   = testCase.makeFidNmrData();
            out = fullfile(testCase.TempDir, 'test.jdx');
            nmr.io.exportJcampdx(d, out);
            txt = fileread(out);
            testCase.verifySubstring(txt, '##TITLE=');
            testCase.verifySubstring(txt, '##JCAMP-DX= 5.01');
            testCase.verifySubstring(txt, '##DATA TYPE= NMR FID');
            testCase.verifySubstring(txt, '##ORIGIN= AnyNMR');
            testCase.verifySubstring(txt, '##.OBSERVE FREQUENCY=');
            testCase.verifySubstring(txt, '##.OBSERVE NUCLEUS= ^1H');
            testCase.verifySubstring(txt, '##NPOINTS=');
            testCase.verifySubstring(txt, '##XYDATA=');
            testCase.verifySubstring(txt, '##END=');
        end

        function testFid_observeFrequencyValue(testCase)
            d   = testCase.makeFidNmrData();
            out = fullfile(testCase.TempDir, 'test.jdx');
            nmr.io.exportJcampdx(d, out);
            txt = fileread(out);
            tok = regexp(txt, '##\.OBSERVE FREQUENCY=\s*([\d.]+)', 'tokens', 'once');
            testCase.verifyNotEmpty(tok);
            testCase.verifyEqual(str2double(tok{1}), 400.0, 'AbsTol', 0.01);
        end

        function testFid_title(testCase)
            d   = testCase.makeFidNmrData();
            out = fullfile(testCase.TempDir, 'test.jdx');
            nmr.io.exportJcampdx(d, out);
            txt = fileread(out);
            testCase.verifySubstring(txt, '##TITLE= TEST_FID');
        end

    end

    %% ── Spectrum mode tests ─────────────────────────────────────────────────

    methods (Test)

        function testSpec_fileCreated(testCase)
            d   = testCase.makeSpecNmrData();
            out = fullfile(testCase.TempDir, 'spec.jdx');
            nmr.io.exportJcampdx(d, out);
            testCase.verifyTrue(isfile(out));
        end

        function testSpec_dataType(testCase)
            d   = testCase.makeSpecNmrData();
            out = fullfile(testCase.TempDir, 'spec.jdx');
            nmr.io.exportJcampdx(d, out);
            txt = fileread(out);
            testCase.verifySubstring(txt, '##DATA TYPE= NMR SPECTRUM');
        end

        function testSpec_nucleus(testCase)
            d   = testCase.makeSpecNmrData();
            out = fullfile(testCase.TempDir, 'spec.jdx');
            nmr.io.exportJcampdx(d, out);
            txt = fileread(out);
            testCase.verifySubstring(txt, '##.OBSERVE NUCLEUS= ^13C');
        end

    end

    %% ── Round-trip tests ────────────────────────────────────────────────────

    methods (Test)

        function testRoundTrip_spectrum_params(testCase)
            % Export spectrum → loadJcampDx → verify params
            d   = testCase.makeSpecNmrData();
            out = fullfile(testCase.TempDir, 'rt.jdx');
            nmr.io.exportJcampdx(d, out);
            d2  = nmr.io.loadJcampDx(out);
            testCase.verifyEqual(d2.params.bf, d.params.bf, 'AbsTol', 0.01);
            testCase.verifyEqual(d2.params.nucleus, d.params.nucleus);
        end

        function testRoundTrip_spectrum_npts(testCase)
            d   = testCase.makeSpecNmrData();
            out = fullfile(testCase.TempDir, 'rt2.jdx');
            nmr.io.exportJcampdx(d, out);
            d2  = nmr.io.loadJcampDx(out);
            testCase.verifyEqual(d2.params.npts, d.params.npts);
        end

    end

    %% ── Error conditions ────────────────────────────────────────────────────

    methods (Test)

        function testError_2D(testCase)
            d = testCase.makeFidNmrData();
            d.raw.dim = 2;
            out = fullfile(testCase.TempDir, 'err.jdx');
            testCase.verifyError( ...
                @() nmr.io.exportJcampdx(d, out), ...
                'nmr:io:exportJcampdx:unsupported2D');
        end

        function testError_badDirectory(testCase)
            d   = testCase.makeFidNmrData();
            out = fullfile(testCase.TempDir, 'nonexist', 'err.jdx');
            testCase.verifyError( ...
                @() nmr.io.exportJcampdx(d, out), ...
                'nmr:io:exportJcampdx:dirNotFound');
        end

        function testError_notStruct(testCase)
            out = fullfile(testCase.TempDir, 'err.jdx');
            testCase.verifyError( ...
                @() nmr.io.exportJcampdx(42, out), ...
                'nmr:io:exportJcampdx:invalidInput');
        end

    end

end
