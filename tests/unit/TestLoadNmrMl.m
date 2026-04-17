classdef TestLoadNmrMl < matlab.unittest.TestCase
% TestLoadNmrMl  Unit tests for nmr.io.loadNmrMl
%
% Tests cover NML-1 (1D FID), NML-2 (spectrum), NML-3 (CV nucleus mapping),
% and error conditions.  All test data are generated inline (no external files).
%
% Requires matlab.net.base64encode/decode (R2016b+) and Java (xmlread).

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
        function p = writeNmrMl(testCase, xmlContent)
        % Write nmrML content to a temp file and return the path.
            p = fullfile(testCase.TempDir, [num2str(randi(1e9)) '.nmrML']);
            fh = fopen(p, 'w', 'n', 'UTF-8');
            fprintf(fh, '%s', xmlContent);
            fclose(fh);
        end

        function b64 = encodeComplex128(~, reVec, imVec)
        % Interleave re/im, typecast to uint8, Base64-encode → char string.
            n    = numel(reVec);
            buf  = zeros(2*n, 1);
            buf(1:2:end) = reVec(:);
            buf(2:2:end) = imVec(:);
            b64 = matlab.net.base64encode(typecast(buf, 'uint8'));
        end

        function b64 = encodeComplex64(~, reVec, imVec)
        % Same as encodeComplex128 but with single (float32) precision.
            n    = numel(reVec);
            buf  = zeros(2*n, 1, 'single');
            buf(1:2:end) = single(reVec(:));
            buf(2:2:end) = single(imVec(:));
            b64 = matlab.net.base64encode(typecast(buf, 'uint8'));
        end

        function xml = makeFidXml(testCase, re, im, bf, sw, nucleus, byteFormat)
        % Build a minimal nmrML XML string with embedded FID.
            if strcmpi(byteFormat, 'Complex64')
                b64 = testCase.encodeComplex64(re, im);
            else
                b64 = testCase.encodeComplex128(re, im);
            end
            npts    = numel(re);
            bfStr   = sprintf('%.3f', bf);
            swStr   = sprintf('%.1f', sw);
            nptsStr = num2str(npts);
            xml = sprintf([ ...
                '<?xml version="1.0" encoding="UTF-8"?>\n' ...
                '<nmrML>\n' ...
                '  <acquisition>\n' ...
                '    <acquisition1D>\n' ...
                '      <acquisitionParameterSet\n' ...
                '        numberOfDataPoints="%s"\n' ...
                '        byteFormat="%s"\n' ...
                '        byteOrderBig="false">\n' ...
                '        <acquisitionNucleus name="%s"/>\n' ...
                '        <effectiveExcitationField value="%s" unitName="megahertz"/>\n' ...
                '        <sweepWidth value="%s" unitName="hertz"/>\n' ...
                '      </acquisitionParameterSet>\n' ...
                '      <fidData encodingType="base64">%s</fidData>\n' ...
                '    </acquisition1D>\n' ...
                '  </acquisition>\n' ...
                '</nmrML>\n'], ...
                nptsStr, byteFormat, nucleus, bfStr, swStr, b64);
        end
    end

    %% ── NML-1: 1D FID ───────────────────────────────────────────────────────

    methods (Test)
        function testFidBasicFields(testCase)
        % Verify info.vendor, proc.isFT, params.npts, bf, sw_hz
            n   = 8;
            re  = cos((0:n-1)' * 0.1);
            im  = sin((0:n-1)' * 0.1);
            xml = testCase.makeFidXml(re, im, 500.0, 5000.0, '1H', 'Complex128');
            p   = testCase.writeNmrMl(xml);
            d   = nmr.io.loadNmrMl(p);

            testCase.verifyEqual(d.info.vendor,    'nmrML');
            testCase.verifyFalse(d.proc.isFT);
            testCase.verifyEqual(d.params.npts,    n);
            testCase.verifyEqual(d.params.bf,      500.0,  'AbsTol', 0.1);
            testCase.verifyEqual(d.params.sw_hz,   5000.0, 'AbsTol', 1.0);
        end

        function testFidComplexDataRoundTrip(testCase)
        % Decoded raw.fid must match original re/im vectors
            n    = 8;
            rePt = [1.0 0.9 0.8 0.7 0.6 0.5 0.4 0.3]';
            imPt = [0.0 0.1 0.2 0.3 0.4 0.5 0.6 0.7]';
            sw   = 5000.0;
            xml  = testCase.makeFidXml(rePt, imPt, 500.0, sw, '1H', 'Complex128');
            p    = testCase.writeNmrMl(xml);
            d    = nmr.io.loadNmrMl(p);

            testCase.verifyEqual(real(d.raw.fid), rePt, 'AbsTol', 1e-10);
            testCase.verifyEqual(imag(d.raw.fid), imPt, 'AbsTol', 1e-10);
            % raw.fid must be a column vector
            testCase.verifyEqual(size(d.raw.fid, 2), 1, 'raw.fid must be a column vector');
            % raw.time: (0:n-1)' / sw_hz
            expectedTime = (0:n-1)' ./ sw;
            testCase.verifyEqual(d.raw.time, expectedTime, 'AbsTol', 1e-12, ...
                'raw.time = (0:n-1)/sw_hz');
        end

        function testFidNucleus1H(testCase)
        % acquisitionNucleus name="1H" → params.nucleus = '1H'
            re  = ones(4,1);
            im  = zeros(4,1);
            xml = testCase.makeFidXml(re, im, 400.0, 4000.0, '1H', 'Complex128');
            p   = testCase.writeNmrMl(xml);
            d   = nmr.io.loadNmrMl(p);

            testCase.verifyEqual(d.params.nucleus, '1H');
        end

        function testFidNucleus13C(testCase)
        % acquisitionNucleus name="13C" → params.nucleus = '13C'
            re  = ones(4,1);
            im  = zeros(4,1);
            xml = testCase.makeFidXml(re, im, 100.6, 25000.0, '13C', 'Complex128');
            p   = testCase.writeNmrMl(xml);
            d   = nmr.io.loadNmrMl(p);

            testCase.verifyEqual(d.params.nucleus, '13C');
        end
    end

    %% ── NML-3: CV accession nucleus mapping ──────────────────────────────────

    methods (Test)
        function testNucleusCvMapping(testCase)
        % accession="NMR:1000710" → '1H'
        % Builds XML manually with accession instead of name attribute.
            n   = 4;
            re  = ones(n,1);
            im  = zeros(n,1);
            b64 = testCase.encodeComplex128(re, im);
            xml = sprintf([ ...
                '<nmrML>\n' ...
                '  <acquisition>\n' ...
                '    <acquisition1D>\n' ...
                '      <acquisitionParameterSet numberOfDataPoints="%d"\n' ...
                '        byteFormat="Complex128" byteOrderBig="false">\n' ...
                '        <acquisitionNucleus cvRef="NMRCV" accession="NMR:1000710"/>\n' ...
                '        <effectiveExcitationField value="500.0" unitName="megahertz"/>\n' ...
                '        <sweepWidth value="5000.0" unitName="hertz"/>\n' ...
                '      </acquisitionParameterSet>\n' ...
                '      <fidData encodingType="base64">%s</fidData>\n' ...
                '    </acquisition1D>\n' ...
                '  </acquisition>\n' ...
                '</nmrML>\n'], n, b64);
            p = testCase.writeNmrMl(xml);
            d = nmr.io.loadNmrMl(p);

            testCase.verifyEqual(d.params.nucleus, '1H', ...
                'NMR:1000710 should map to 1H');
        end

        function testNucleus13CCvMapping(testCase)
        % accession="NMR:1000711" → '13C'
            n   = 4;
            re  = ones(n,1);
            im  = zeros(n,1);
            b64 = testCase.encodeComplex128(re, im);
            xml = sprintf([ ...
                '<nmrML>\n' ...
                '  <acquisition>\n' ...
                '    <acquisition1D>\n' ...
                '      <acquisitionParameterSet numberOfDataPoints="%d"\n' ...
                '        byteFormat="Complex128" byteOrderBig="false">\n' ...
                '        <acquisitionNucleus cvRef="NMRCV" accession="NMR:1000711"/>\n' ...
                '        <effectiveExcitationField value="100.6" unitName="megahertz"/>\n' ...
                '        <sweepWidth value="25000.0" unitName="hertz"/>\n' ...
                '      </acquisitionParameterSet>\n' ...
                '      <fidData encodingType="base64">%s</fidData>\n' ...
                '    </acquisition1D>\n' ...
                '  </acquisition>\n' ...
                '</nmrML>\n'], n, b64);
            p = testCase.writeNmrMl(xml);
            d = nmr.io.loadNmrMl(p);

            testCase.verifyEqual(d.params.nucleus, '13C');
        end
    end

    %% ── Complex64 decoding ───────────────────────────────────────────────────

    methods (Test)
        function testComplex64RoundTrip(testCase)
        % Complex64 (float32) FID round-trip: decoded values within float32 eps
            n    = 8;
            rePt = single([1.0 0.9 0.8 0.7 0.6 0.5 0.4 0.3]');
            imPt = single([0.0 0.1 0.2 0.3 0.4 0.5 0.6 0.7]');
            xml  = testCase.makeFidXml(double(rePt), double(imPt), ...
                500.0, 5000.0, '1H', 'Complex64');
            p    = testCase.writeNmrMl(xml);
            d    = nmr.io.loadNmrMl(p);

            % float32 precision ~1e-7
            testCase.verifyEqual(real(d.raw.fid), double(rePt), 'AbsTol', 1e-6);
            testCase.verifyEqual(imag(d.raw.fid), double(imPt), 'AbsTol', 1e-6);
        end
    end

    %% ── Error conditions ─────────────────────────────────────────────────────

    methods (Test)
        function testFileNotFound(testCase)
            testCase.verifyError( ...
                @() nmr.io.loadNmrMl('/nonexistent/path/file.nmrML'), ...
                'nmr:io:loadNmrMl:fileNotFound');
        end

        function testMissingAcqParamSet(testCase)
        % XML without acquisitionParameterSet → error
            xml = sprintf([ ...
                '<nmrML>\n' ...
                '  <acquisition/>\n' ...
                '</nmrML>\n']);
            p = testCase.writeNmrMl(xml);
            testCase.verifyError(@() nmr.io.loadNmrMl(p), ...
                'nmr:io:loadNmrMl:noAcqParams');
        end

        function testMissingDataBlock(testCase)
        % acquisitionParameterSet without fidData/spectrumData → error
            xml = sprintf([ ...
                '<nmrML>\n' ...
                '  <acquisition>\n' ...
                '    <acquisition1D>\n' ...
                '      <acquisitionParameterSet numberOfDataPoints="8"\n' ...
                '        byteFormat="Complex128" byteOrderBig="false">\n' ...
                '        <acquisitionNucleus name="1H"/>\n' ...
                '        <effectiveExcitationField value="500.0" unitName="megahertz"/>\n' ...
                '        <sweepWidth value="5000.0" unitName="hertz"/>\n' ...
                '      </acquisitionParameterSet>\n' ...
                '    </acquisition1D>\n' ...
                '  </acquisition>\n' ...
                '</nmrML>\n']);
            p = testCase.writeNmrMl(xml);
            testCase.verifyError(@() nmr.io.loadNmrMl(p), ...
                'nmr:io:loadNmrMl:noData');
        end
    end
end
