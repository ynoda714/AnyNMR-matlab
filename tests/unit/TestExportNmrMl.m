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
            testCase.verifySubstring(txt, ...
                '<acquisitionNucleus cvRef="CHEBI" accession="CHEBI_49637" name="hydrogen atom"/>');
            testCase.verifySubstring(txt, '<cv id="CHEBI"');
            testCase.verifyFalse(contains(txt, 'NMR:100071'));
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
            testCase.verifySubstring(txt, 'name="carbon-13 atom"');
            testCase.verifySubstring(txt, 'accession="CHEBI_36928"');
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

    %% ── Nucleus, axis and group delay (ADR-029 rev.3) ───────────────────────

    methods (Test)

        function testRoundTrip_everyNucleus(testCase)
            % A nucleus without a ChEBI term keeps its name
            for nucleus = ["1H" "2H" "11B" "13C" "15N" "19F" "29Si" "31P" "7Li"]
                d = testCase.makeFidNmrData();
                d.params.nucleus = char(nucleus);
                out = fullfile(testCase.TempDir, 'nuc.nmrML');
                nmr.io.exportNmrMl(d, out);
                d2 = nmr.io.loadNmrMl(out);
                testCase.verifyEqual(d2.params.nucleus, char(nucleus));
            end
        end

        function testLoad_nucleusFromAccession(testCase)
            % Official examples name the ChEBI term, not the nucleus; files of
            % earlier AnyNMR versions have an nmrCV number and the nucleus name
            cases = { ...
                'cvRef="CHEBI" accession="CHEBI_49637" name="hydrogen atom"', '1H'; ...
                'cvRef="CHEBI" accession="CHEBI:29236" name="protium atom"',  '1H'; ...
                'cvRef="CHEBI" accession="CHEBI_36928" name="carbon-13 atom"', '13C'; ...
                'name="13C" accession="NMR:1000711"',                          '13C'};
            for k = 1:size(cases, 1)
                out = testCase.exportWithNucleus(cases{k, 1});
                d = nmr.io.loadNmrMl(out);
                testCase.verifyEqual(d.params.nucleus, cases{k, 2}, cases{k, 1});
            end
        end

        function testRoundTrip_croppedSpectrumKeepsItsAxis(testCase)
            d = testCase.makeSpecNmrData();
            d.params.ref_ppm = 1.5;
            d.spec.ppm = d.spec.ppm(11:30) + 1.5;
            d.spec.hz = (d.spec.ppm - 1.5) * d.params.bf;
            d.spec.data = d.spec.data(11:30);
            out = fullfile(testCase.TempDir, 'crop.nmrML');
            nmr.io.exportNmrMl(d, out);
            d2 = nmr.io.loadNmrMl(out);
            testCase.verifyEqual(d2.spec.ppm, d.spec.ppm, 'AbsTol', 1e-9);
            testCase.verifyEqual(d2.spec.hz, d.spec.hz, 'AbsTol', 1e-6);
        end

        function testLoad_uncorrectedGroupDelayWarns(testCase)
            d = testCase.makeFidNmrData();
            out = fullfile(testCase.TempDir, 'gd.nmrML');
            nmr.io.exportNmrMl(d, out);
            txt = strrep(fileread(out), 'byteOrderBig="false"', ...
                'byteOrderBig="false" groupDelay="67.98"');
            testCase.writeText(out, txt);
            testCase.verifyWarning(@() nmr.io.loadNmrMl(out), ...
                'nmr:io:loadNmrMl:groupDelayNotCorrected');
        end

        function testLoad_correctedGroupDelayDoesNotWarn(testCase)
            d = testCase.makeFidNmrData();
            d.params.grpdly = 67.98;
            d.proc.grpdly_corrected = true;
            out = fullfile(testCase.TempDir, 'gd.nmrML');
            nmr.io.exportNmrMl(d, out);
            testCase.verifyWarningFree(@() nmr.io.loadNmrMl(out));
        end

    end

    methods (Access = private)
        function out = exportWithNucleus(testCase, attributes)
            d = testCase.makeFidNmrData();
            out = fullfile(testCase.TempDir, 'acc.nmrML');
            nmr.io.exportNmrMl(d, out);
            txt = regexprep(fileread(out), '<acquisitionNucleus [^>]*/>', ...
                ['<acquisitionNucleus ' attributes '/>']);
            testCase.writeText(out, txt);
        end

        function writeText(~, path, txt)
            f = fopen(path, 'w', 'n', 'UTF-8');
            fwrite(f, unicode2native(txt, 'UTF-8'), 'uint8');
            fclose(f);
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
