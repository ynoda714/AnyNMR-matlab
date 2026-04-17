classdef TestExportNmrMl < matlab.unittest.TestCase
% TestExportNmrMl  Unit tests for nmr.io.exportNmrMl (ADR-029)
%
% Tests cover:
%   - FID mode: file creation, XML structure, base64 data
%   - Spectrum mode: spectrumData element, XML structure
%   - Round-trip: exportNmrMl → loadNmrMl preserves parameters and data
%   - Error conditions: 2D, missing data, bad directory
%   - Metadata: nucleus accession, bf, sw_hz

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
            npts  = 32;
            sw_hz = 4000;
            bf    = 400.0;
            d.params.bf       = bf;
            d.params.sw_hz    = sw_hz;
            d.params.npts     = npts;
            d.params.nucleus  = '1H';
            d.params.ref_ppm  = 0.0;
            d.info.vendor     = 'Bruker';
            d.info.source_path = '/test/fid';
            d.info.sample_id  = 'TEST_FID_NMRML';
            d.proc.isFT       = false;
            d.proc.isPhased   = false;
            d.proc.history    = struct('operation', {}, 'params', {}, 'timestamp', {});
            dt = 1.0 / sw_hz;
            t = (0:npts-1)' * dt;
            d.raw.fid  = 50 * exp(-t / 0.3) .* exp(1i * 2 * pi * 100 * t);
            d.raw.dim  = 1;
            d.raw.time = t;
        end

        function d = makeSpecNmrData(~)
        % Minimal spectrum-mode nmrData
            npts  = 64;
            bf    = 500.0;
            sw_hz = 5000;
            d.params.bf       = bf;
            d.params.sw_hz    = sw_hz;
            d.params.npts     = npts;
            d.params.nucleus  = '13C';
            d.params.ref_ppm  = 0.0;
            d.info.vendor     = 'Varian';
            d.info.source_path = '/test/spec';
            d.info.sample_id  = 'TEST_SPEC_NMRML';
            d.proc.isFT       = true;
            d.proc.isPhased   = true;
            d.proc.history    = struct('operation', {}, 'params', {}, 'timestamp', {});
            d.raw.fid  = [];
            d.raw.dim  = 1;
            d.raw.time = [];
            ppmVec = linspace(sw_hz/(2*bf), -sw_hz/(2*bf), npts)';
            d.spec.ppm  = ppmVec;
            d.spec.hz   = ppmVec * bf;
            d.spec.data = complex(exp(-((ppmVec - 2.0).^2) / 0.3), zeros(npts, 1));
        end
    end

    %% ── FID mode tests ──────────────────────────────────────────────────────

    methods (Test)

        function testFid_fileCreated(testCase)
            d   = testCase.makeFidNmrData();
            out = fullfile(testCase.TempDir, 'test.nmrML');
            nmr.io.exportNmrMl(d, out);
            testCase.verifyTrue(isfile(out));
        end

        function testFid_xmlHeader(testCase)
            d   = testCase.makeFidNmrData();
            out = fullfile(testCase.TempDir, 'test.nmrML');
            nmr.io.exportNmrMl(d, out);
            txt = fileread(out);
            testCase.verifySubstring(txt, '<?xml version="1.0"');
            testCase.verifySubstring(txt, '<nmrML');
        end

        function testFid_fidDataElement(testCase)
            d   = testCase.makeFidNmrData();
            out = fullfile(testCase.TempDir, 'test.nmrML');
            nmr.io.exportNmrMl(d, out);
            txt = fileread(out);
            testCase.verifySubstring(txt, '<fidData encodingType="base64">');
        end

        function testFid_acquisitionParams(testCase)
            d   = testCase.makeFidNmrData();
            out = fullfile(testCase.TempDir, 'test.nmrML');
            nmr.io.exportNmrMl(d, out);
            txt = fileread(out);
            testCase.verifySubstring(txt, 'numberOfDataPoints="32"');
            testCase.verifySubstring(txt, 'byteFormat="Complex128"');
            testCase.verifySubstring(txt, 'byteOrderBig="false"');
        end

        function testFid_nucleusElement(testCase)
            d   = testCase.makeFidNmrData();
            out = fullfile(testCase.TempDir, 'test.nmrML');
            nmr.io.exportNmrMl(d, out);
            txt = fileread(out);
            testCase.verifySubstring(txt, 'acquisitionNucleus name="1H"');
            testCase.verifySubstring(txt, 'NMR:1000710');
        end

    end

    %% ── Spectrum mode tests ─────────────────────────────────────────────────

    methods (Test)

        function testSpec_fileCreated(testCase)
            d   = testCase.makeSpecNmrData();
            out = fullfile(testCase.TempDir, 'spec.nmrML');
            nmr.io.exportNmrMl(d, out);
            testCase.verifyTrue(isfile(out));
        end

        function testSpec_spectrumDataElement(testCase)
            d   = testCase.makeSpecNmrData();
            out = fullfile(testCase.TempDir, 'spec.nmrML');
            nmr.io.exportNmrMl(d, out);
            txt = fileread(out);
            testCase.verifySubstring(txt, '<spectrumData encodingType="base64">');
        end

        function testSpec_nucleusAccession(testCase)
            d   = testCase.makeSpecNmrData();
            out = fullfile(testCase.TempDir, 'spec.nmrML');
            nmr.io.exportNmrMl(d, out);
            txt = fileread(out);
            testCase.verifySubstring(txt, 'name="13C"');
            testCase.verifySubstring(txt, 'NMR:1000711');
        end

    end

    %% ── Round-trip tests ────────────────────────────────────────────────────

    methods (Test)

        function testRoundTrip_fid_params(testCase)
            % Export FID → loadNmrMl → verify params
            d   = testCase.makeFidNmrData();
            out = fullfile(testCase.TempDir, 'rt.nmrML');
            nmr.io.exportNmrMl(d, out);
            d2  = nmr.io.loadNmrMl(out);
            testCase.verifyEqual(d2.params.bf, d.params.bf, 'AbsTol', 0.01);
            testCase.verifyEqual(d2.params.sw_hz, d.params.sw_hz, 'AbsTol', 0.1);
            testCase.verifyEqual(d2.params.nucleus, d.params.nucleus);
            testCase.verifyEqual(d2.params.npts, d.params.npts);
        end

        function testRoundTrip_fid_data(testCase)
            % FID data should survive round-trip
            d   = testCase.makeFidNmrData();
            out = fullfile(testCase.TempDir, 'rt_data.nmrML');
            nmr.io.exportNmrMl(d, out);
            d2  = nmr.io.loadNmrMl(out);
            testCase.verifyEqual(real(d2.raw.fid), real(d.raw.fid), 'AbsTol', 1e-10);
            testCase.verifyEqual(imag(d2.raw.fid), imag(d.raw.fid), 'AbsTol', 1e-10);
        end

        function testRoundTrip_spec_npts(testCase)
            d   = testCase.makeSpecNmrData();
            out = fullfile(testCase.TempDir, 'rt_spec.nmrML');
            nmr.io.exportNmrMl(d, out);
            d2  = nmr.io.loadNmrMl(out);
            testCase.verifyEqual(d2.params.npts, numel(d.spec.data));
        end

    end

    %% ── Error conditions ────────────────────────────────────────────────────

    methods (Test)

        function testError_2D(testCase)
            d = testCase.makeFidNmrData();
            d.raw.dim = 2;
            out = fullfile(testCase.TempDir, 'err.nmrML');
            testCase.verifyError( ...
                @() nmr.io.exportNmrMl(d, out), ...
                'nmr:io:exportNmrMl:unsupported2D');
        end

        function testError_badDirectory(testCase)
            d   = testCase.makeFidNmrData();
            out = fullfile(testCase.TempDir, 'nonexist', 'err.nmrML');
            testCase.verifyError( ...
                @() nmr.io.exportNmrMl(d, out), ...
                'nmr:io:exportNmrMl:dirNotFound');
        end

        function testError_notStruct(testCase)
            out = fullfile(testCase.TempDir, 'err.nmrML');
            testCase.verifyError( ...
                @() nmr.io.exportNmrMl('bad', out), ...
                'nmr:io:exportNmrMl:invalidInput');
        end

    end

end
