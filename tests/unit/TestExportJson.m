classdef TestExportJson < matlab.unittest.TestCase
% TestExportJson  Unit tests for nmr.io.exportJson
%
% Tests cover:
%   - Default export (params/info/proc fields present; no fid/spec.data)
%   - IncludeData=true (raw_fid_real and spec.data embedded)
%   - IncludeData=true with empty fid (spectrum mode): raw_fid_real absent
%   - Axis-only spec (ppm/hz present; first/last values verified)
%   - spec absent when nmrData has no spec field
%   - Peaks (all values) and quant fields included when present
%   - peaks/quant absent when not set
%   - orig_header excluded by default; included when IncludeData=true
%   - Sanitisation: complex -> real, NaN -> 0, Inf/-Inf -> +-1e308
%   - Non-empty proc.history (struct array) sanitised without error (regression)
%   - generated_at format verified as yyyy-mm-ddTHH:MM:SS
%   - filePath parent directory does not exist (error)
%   - JSON is valid (jsondecode roundtrip)
%   - correlations (ADR-023) included when present; absent when not set/empty
%   - correlations: NaN/Inf in numeric fields sanitised to 0/1e308
%   - correlations: multiplicity absent from JSON when not set in input
%   - correlations: multiplicity preserved when set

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
        function d = minimalNmrData(~)
        % Minimal nmrData with params/info/proc required for all tests.
            d.params.bf       = 300.0;
            d.params.sw_hz    = 3600.0;
            d.params.npts     = 16;
            d.params.nucleus  = '1H';
            d.params.ref_ppm  = 0.0;
            d.info.vendor     = 'Bruker';
            d.info.source_path = '/test/path';
            d.info.sample_id  = '';
            d.proc.isFT       = false;
            d.proc.isPhased   = false;
            d.proc.history    = struct('operation', {}, 'params', {}, 'timestamp', {});
            d.raw.fid         = complex((1:16)', zeros(16, 1));
            d.raw.dim         = 1;
            d.raw.time        = (0:15)' ./ 3600;
        end

        function p = outPath(testCase, name)
            p = fullfile(testCase.TempDir, name);
        end

        function s = readJson(~, p)
            fh  = fopen(p, 'r', 'n', 'UTF-8');
            raw = fread(fh, '*char')';
            fclose(fh);
            s = jsondecode(raw);
        end
    end

    %% ── Basic structure ──────────────────────────────────────────────────────

    methods (Test)
        function testFileIsCreated(testCase)
        % exportJson must create the file at the specified path.
            d = testCase.minimalNmrData();
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            testCase.verifyTrue(isfile(p), 'output file should exist');
        end

        function testJsonIsDecodable(testCase)
        % Output must be valid JSON (jsondecode must not throw).
            d = testCase.minimalNmrData();
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);     % throws if invalid JSON
            testCase.verifyTrue(isstruct(s));
        end

        function testMetadataFields(testCase)
        % generated_by / generated_at / format_version must be present.
        % generated_at must be a non-empty char matching yyyy-mm-ddTHH:MM:SS.
            d = testCase.minimalNmrData();
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyEqual(s.generated_by,    'AnyNMR');
            testCase.verifyEqual(s.format_version,  '1.0');
            testCase.verifyTrue(isfield(s, 'generated_at'), 'generated_at missing');
            testCase.verifyTrue(ischar(s.generated_at) && ~isempty(s.generated_at), ...
                'generated_at must be a non-empty char');
            % Format: yyyy-mm-ddTHH:MM:SS  (19 chars)
            testCase.verifyTrue(~isempty(regexp(s.generated_at, ...  
                '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}$', 'once')), ...
                ['generated_at format invalid: ' s.generated_at]);
        end

        function testParamsPresent(testCase)
        % params struct must be in the output with key acquisition fields.
            d = testCase.minimalNmrData();
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyTrue(isfield(s, 'params'), 'params field missing');
            testCase.verifyEqual(s.params.bf,      300.0);
            testCase.verifyEqual(s.params.sw_hz,  3600.0);
            testCase.verifyEqual(s.params.npts,    16);
            testCase.verifyEqual(s.params.nucleus, '1H');
        end

        function testInfoPresent(testCase)
        % info struct must appear; orig_header excluded by default.
            d             = testCase.minimalNmrData();
            d.info.orig_header = struct('raw', 'big');
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyTrue(isfield(s, 'info'), 'info field missing');
            testCase.verifyEqual(s.info.vendor, 'Bruker');
            testCase.verifyFalse(isfield(s.info, 'orig_header'), ...
                'orig_header should be excluded by default');
        end

        function testProcPresent(testCase)
        % proc struct must appear with isFT and isPhased flags.
            d = testCase.minimalNmrData();
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyTrue(isfield(s, 'proc'), 'proc field missing');
            testCase.verifyFalse(logical(s.proc.isFT));
            testCase.verifyFalse(logical(s.proc.isPhased));
        end

        function testRawFidAbsentByDefault(testCase)
        % raw_fid_real must NOT appear unless IncludeData=true.
            d = testCase.minimalNmrData();
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyFalse(isfield(s, 'raw_fid_real'), ...
                'raw_fid_real should be absent by default');
        end

        %% ── Peaks and Quant ────────────────────────────────────────────────

        function testPeaksPresentWhenSet(testCase)
        % peaks struct must be exported; all ppm and height values preserved.
            d = testCase.minimalNmrData();
            d.peaks.ppm    = [2.1; 3.5];
            d.peaks.height = [1000; 800];
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyTrue(isfield(s, 'peaks'), 'peaks field missing');
            testCase.verifyEqual(numel(s.peaks.ppm), 2, 'peaks.ppm length');
            testCase.verifyEqual(s.peaks.ppm(1), 2.1,  'AbsTol', 1e-10);
            testCase.verifyEqual(s.peaks.ppm(2), 3.5,  'AbsTol', 1e-10);
            testCase.verifyEqual(s.peaks.height(1), 1000, 'AbsTol', 1e-10);
            testCase.verifyEqual(s.peaks.height(2),  800, 'AbsTol', 1e-10);
        end

        function testPeaksAbsentWhenEmpty(testCase)
        % peaks field must be absent when nmrData has no peaks.
            d = testCase.minimalNmrData();   % no peaks field
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyFalse(isfield(s, 'peaks'), ...
                'peaks should be absent when not set');
        end

        function testQuantPresentWhenSet(testCase)
        % quant struct must be exported when set.
            d = testCase.minimalNmrData();
            d.quant.method = 'ERETIC';
            d.quant.results.concentration = 5.3;
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyTrue(isfield(s, 'quant'), 'quant field missing');
            testCase.verifyEqual(s.quant.method, 'ERETIC');
            testCase.verifyEqual(s.quant.results.concentration, 5.3, 'AbsTol', 1e-10);
        end

        function testQuantAbsentWhenEmpty(testCase)
        % quant field must be absent when nmrData has no quant.
            d = testCase.minimalNmrData();   % no quant field
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyFalse(isfield(s, 'quant'), ...
                'quant should be absent when not set');
        end

        %% ── Spec axes ──────────────────────────────────────────────────────

        function testSpecAxesPresent(testCase)
        % spec.ppm and spec.hz must appear even without IncludeData.
            d         = testCase.minimalNmrData();
            N         = 16;
            d.spec.ppm  = linspace(10, 0, N)';
            d.spec.hz   = d.spec.ppm .* 300.0;
            d.spec.data = complex(randn(N, 1), randn(N, 1));
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyTrue(isfield(s, 'spec'),         'spec missing');
            testCase.verifyTrue(isfield(s.spec, 'ppm'),     'spec.ppm missing');
            testCase.verifyTrue(isfield(s.spec, 'hz'),      'spec.hz missing');
            testCase.verifyFalse(isfield(s.spec, 'data'),   ...
                'spec.data should be absent without IncludeData');
            testCase.verifyEqual(numel(s.spec.ppm), N);
            % Verify axis values are preserved (first and last points)
            testCase.verifyEqual(s.spec.ppm(1),  10.0, 'AbsTol', 1e-10);
            testCase.verifyEqual(s.spec.ppm(end), 0.0, 'AbsTol', 1e-10);
        end

        function testSpecAbsentWhenNotSet(testCase)
        % spec field must be absent from JSON when nmrData has no spec.
            d = testCase.minimalNmrData();   % no spec field
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyFalse(isfield(s, 'spec'), ...
                'spec should be absent when nmrData has no spec field');
        end

        %% ── IncludeData=true ───────────────────────────────────────────────

        function testIncludeDataFid(testCase)
        % With IncludeData=true, raw_fid_real must appear as double array.
            d = testCase.minimalNmrData();
            p = testCase.outPath('out_data.json');
            nmr.io.exportJson(d, p, 'IncludeData', true);
            s = testCase.readJson(p);
            testCase.verifyTrue(isfield(s, 'raw_fid_real'), ...
                'raw_fid_real must appear with IncludeData=true');
            testCase.verifyEqual(numel(s.raw_fid_real), 16);
            % Values must be real part of the original FID
            expected = real(d.raw.fid);
            testCase.verifyEqual(s.raw_fid_real(:), expected, 'AbsTol', 1e-10);
        end

        function testIncludeDataSpec(testCase)
        % With IncludeData=true, spec.data (real part) must appear.
            d           = testCase.minimalNmrData();
            N           = 16;
            d.spec.ppm  = linspace(10, 0, N)';
            d.spec.hz   = d.spec.ppm .* 300.0;
            d.spec.data = complex(randn(N, 1), randn(N, 1));
            p = testCase.outPath('out_data.json');
            nmr.io.exportJson(d, p, 'IncludeData', true);
            s = testCase.readJson(p);
            testCase.verifyTrue(isfield(s.spec, 'data'), ...
                'spec.data must appear with IncludeData=true');
            testCase.verifyEqual(numel(s.spec.data), N);
            expected = real(d.spec.data);
            testCase.verifyEqual(s.spec.data(:), expected, 'AbsTol', 1e-10);
        end

        function testIncludeDataOrigHeader(testCase)
        % With IncludeData=true, orig_header must be included in info.
            d                    = testCase.minimalNmrData();
            d.info.orig_header   = struct('BF1', 300.0, 'TD', 16);
            p = testCase.outPath('out_data.json');
            nmr.io.exportJson(d, p, 'IncludeData', true);
            s = testCase.readJson(p);
            testCase.verifyTrue(isfield(s.info, 'orig_header'), ...
                'orig_header must be included with IncludeData=true');
            testCase.verifyEqual(s.info.orig_header.BF1, 300.0);
        end

        function testIncludeDataEmptyFid(testCase)
        % IncludeData=true with empty raw.fid (spectrum mode) must NOT emit raw_fid_real.
            d           = testCase.minimalNmrData();
            d.raw.fid   = [];           % spectrum input mode (ADR-025)
            d.proc.isFT = true;
            N           = 16;
            d.spec.ppm  = linspace(10, 0, N)';
            d.spec.hz   = d.spec.ppm .* 300.0;
            d.spec.data = randn(N, 1);  % real spectrum
            p = testCase.outPath('out_data.json');
            nmr.io.exportJson(d, p, 'IncludeData', true);
            s = testCase.readJson(p);
            testCase.verifyFalse(isfield(s, 'raw_fid_real'), ...
                'raw_fid_real must be absent when fid is empty, even with IncludeData=true');
            % spec.data should still appear
            testCase.verifyTrue(isfield(s.spec, 'data'), 'spec.data must appear');
        end

        %% ── Sanitisation ───────────────────────────────────────────────────

        function testNonEmptyHistorySanitised(testCase)
        % proc.history with actual entries (struct array) must be sanitised
        % without error.  Regression test for struct-array handling bug.
            d = testCase.minimalNmrData();
            d.proc.history(1).operation = 'applyWindow';
            d.proc.history(1).params    = struct('lb', 0.5);
            d.proc.history(1).timestamp = '2026-01-01T00:00:00';
            d.proc.history(2).operation = 'doFFT';
            d.proc.history(2).params    = struct();
            d.proc.history(2).timestamp = '2026-01-01T00:00:01';
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);   % must not throw
            s = testCase.readJson(p);
            testCase.verifyTrue(isfield(s, 'proc'), 'proc missing');
            % history is a struct array; jsondecode returns it as struct array
            testCase.verifyEqual(numel(s.proc.history), 2, ...
                'proc.history should have 2 entries');
            testCase.verifyEqual(s.proc.history(1).operation, 'applyWindow');
            testCase.verifyEqual(s.proc.history(2).operation, 'doFFT');
        end

        function testSanitiseComplexParam(testCase)
        % A complex-valued param field must be sanitised to its real part.
            d               = testCase.minimalNmrData();
            d.params.bf     = complex(300.0, 2.5);   % injected complex
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyEqual(s.params.bf, 300.0, 'AbsTol', 1e-10, ...
                'complex bf should become real part only');
        end

        function testSanitiseNaN(testCase)
        % NaN in params must be replaced with 0 for valid JSON output.
            d            = testCase.minimalNmrData();
            d.params.bf  = NaN;
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyEqual(s.params.bf, 0, ...
                'NaN should be sanitised to 0');
        end

        function testSanitiseInf(testCase)
        % Inf in params must be replaced with 1e308 for valid JSON output.
            d            = testCase.minimalNmrData();
            d.params.bf  = Inf;
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyEqual(s.params.bf, 1e308, ...
                'Inf should be sanitised to 1e308');
        end

        function testSanitiseNegInf(testCase)
        % -Inf in params must be replaced with -1e308 for valid JSON output.
            d            = testCase.minimalNmrData();
            d.params.bf  = -Inf;
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyEqual(s.params.bf, -1e308, ...
                '-Inf should be sanitised to -1e308');
        end

        %% ── Error handling ─────────────────────────────────────────────────

        function testErrorNonexistentDir(testCase)
        % Writing to a path whose parent directory does not exist must error.
            d = testCase.minimalNmrData();
            p = fullfile(testCase.TempDir, 'nonexistent_subdir', 'out.json');
            testCase.verifyError( ...
                @() nmr.io.exportJson(d, p), ...
                'nmr:io:exportJson:openFailed');
        end

        %% ── Spectrum input mode (ADR-025) ──────────────────────────────────

        function testSpectrumInputMode(testCase)
        % nmrData with raw.fid=[] (spectrum input mode) must export without error.
            d              = testCase.minimalNmrData();
            d.raw.fid      = [];          % spectrum input mode
            d.proc.isFT    = true;
            N              = 16;
            d.spec.ppm     = linspace(10, 0, N)';
            d.spec.hz      = d.spec.ppm .* 300.0;
            d.spec.data    = complex(randn(N,1), randn(N,1));
            p = testCase.outPath('out_spectrum.json');
            nmr.io.exportJson(d, p);   % must not throw
            s = testCase.readJson(p);
            testCase.verifyTrue(logical(s.proc.isFT));
            testCase.verifyFalse(isfield(s, 'raw_fid_real'), ...
                'raw_fid_real absent when fid is empty');
        end

        %% ── JCAMP-DX / nmrML vendor round-trip (ADR-026) ───────────────────

        function testJcampDxVendorExported(testCase)
        % nmrData from JCAMP-DX (ADR-026) must preserve vendor in JSON.
            d                   = testCase.minimalNmrData();
            d.info.vendor       = 'JCAMP-DX';
            d.info.orig_vendor  = '';
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyEqual(s.info.vendor, 'JCAMP-DX');
        end

        function testNmrMlVendorExported(testCase)
        % nmrData from nmrML (ADR-026) must preserve vendor in JSON.
            d                   = testCase.minimalNmrData();
            d.info.vendor       = 'nmrML';
            d.info.orig_vendor  = '';
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyEqual(s.info.vendor, 'nmrML');
        end

        %% ── correlations (ADR-023) ──────────────────────────────────────────

        function testCorrelationsPresentWhenSet(testCase)
        % Single correlations entry: all required ADR-023 rev.1 fields must appear.
            d = testCase.minimalNmrData();
            d.correlations(1).ppm_f2       = 7.2;
            d.correlations(1).ppm_f1       = 7.2;
            d.correlations(1).intensity    = 0.8;
            d.correlations(1).type         = 'COSY';
            d.correlations(1).semantic_tag = 'H-H_bond';
            d.correlations(1).confidence   = 0.8;
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyTrue(isfield(s, 'correlations'), 'correlations field missing');
            c = s.correlations;
            testCase.verifyEqual(c.ppm_f2,       7.2,         'AbsTol', 1e-10);
            testCase.verifyEqual(c.ppm_f1,       7.2,         'AbsTol', 1e-10);
            testCase.verifyEqual(c.intensity,    0.8,         'AbsTol', 1e-10);
            testCase.verifyEqual(c.type,         'COSY');
            testCase.verifyEqual(c.semantic_tag, 'H-H_bond');
            testCase.verifyEqual(c.confidence,   0.8,         'AbsTol', 1e-10);
        end

        function testCorrelationsAbsentWhenNotSet(testCase)
        % correlations field must be absent when nmrData has no correlations.
            d = testCase.minimalNmrData();
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyFalse(isfield(s, 'correlations'), ...
                'correlations should be absent when not set');
        end

        function testCorrelationsEmptyArrayAbsent(testCase)
        % Empty correlations struct array must NOT appear in JSON.
            d = testCase.minimalNmrData();
            d.correlations = struct('ppm_f2', {}, 'ppm_f1', {}, 'intensity', {}, ...
                'type', {}, 'semantic_tag', {}, 'confidence', {});
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyFalse(isfield(s, 'correlations'), ...
                'empty correlations array should be absent from JSON');
        end

        function testCorrelationsMultipleEntries(testCase)
        % Multiple correlations entries must all be exported as an array.
            d = testCase.minimalNmrData();
            d.correlations(1).ppm_f2       = 7.2;
            d.correlations(1).ppm_f1       = 7.2;
            d.correlations(1).intensity    = 0.8;
            d.correlations(1).type         = 'COSY';
            d.correlations(1).semantic_tag = 'H-H_bond';
            d.correlations(1).confidence   = 0.8;
            d.correlations(2).ppm_f2       = 3.5;
            d.correlations(2).ppm_f1       = 45.0;
            d.correlations(2).intensity    = 0.6;
            d.correlations(2).type         = 'HSQC';
            d.correlations(2).semantic_tag = 'H-C_1bond';
            d.correlations(2).confidence   = 0.6;
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyTrue(isfield(s, 'correlations'), 'correlations field missing');
            testCase.verifyEqual(numel(s.correlations), 2, 'should have 2 entries');
            testCase.verifyEqual(s.correlations(1).type,   'COSY');
            testCase.verifyEqual(s.correlations(2).type,   'HSQC');
            testCase.verifyEqual(s.correlations(1).ppm_f2,  7.2, 'AbsTol', 1e-10);
            testCase.verifyEqual(s.correlations(2).ppm_f1, 45.0, 'AbsTol', 1e-10);
        end

        function testCorrelationsMultiplicityOptional(testCase)
        % Optional multiplicity field (ADR-023 rev.2) must be exported when set.
            d = testCase.minimalNmrData();
            d.correlations(1).ppm_f2       = 3.5;
            d.correlations(1).ppm_f1       = 45.0;
            d.correlations(1).intensity    = 0.9;
            d.correlations(1).type         = 'HSQC';
            d.correlations(1).semantic_tag = 'H-C_1bond';
            d.correlations(1).confidence   = 0.9;
            d.correlations(1).multiplicity = 'CH';
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyTrue(isfield(s, 'correlations'), 'correlations field missing');
            testCase.verifyTrue(isfield(s.correlations, 'multiplicity'), ...
                'multiplicity field must appear when set');
            testCase.verifyEqual(s.correlations.multiplicity, 'CH');
        end

        function testCorrelationsNoMultiplicityWhenNotSet(testCase)
        % When no multiplicity is set on the input entry, it must NOT appear in JSON.
            d = testCase.minimalNmrData();
            d.correlations(1).ppm_f2       = 7.2;
            d.correlations(1).ppm_f1       = 7.2;
            d.correlations(1).intensity    = 0.8;
            d.correlations(1).type         = 'COSY';
            d.correlations(1).semantic_tag = 'H-H_bond';
            d.correlations(1).confidence   = 0.8;
            % no multiplicity field added
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);
            s = testCase.readJson(p);
            testCase.verifyTrue(isfield(s, 'correlations'), 'correlations field missing');
            testCase.verifyFalse(isfield(s.correlations, 'multiplicity'), ...
                'multiplicity must be absent in JSON when not set in input');
        end

        function testCorrelationsNanIntensitySanitised(testCase)
        % NaN in correlations.intensity / .confidence must be sanitised to 0
        % so that the JSON remains valid (sanitiseForJson must descend into correlations).
            d = testCase.minimalNmrData();
            d.correlations(1).ppm_f2       = 3.5;
            d.correlations(1).ppm_f1       = 45.0;
            d.correlations(1).intensity    = NaN;    % injected NaN
            d.correlations(1).type         = 'HSQC';
            d.correlations(1).semantic_tag = 'H-C_1bond';
            d.correlations(1).confidence   = NaN;    % injected NaN
            p = testCase.outPath('out.json');
            nmr.io.exportJson(d, p);   % must not throw
            s = testCase.readJson(p);
            testCase.verifyTrue(isfield(s, 'correlations'), 'correlations field missing');
            testCase.verifyEqual(s.correlations.intensity,   0, ...
                'NaN intensity must be sanitised to 0');
            testCase.verifyEqual(s.correlations.confidence,  0, ...
                'NaN confidence must be sanitised to 0');
        end

    end
end
