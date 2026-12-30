classdef TestExportRoundTrip < matlab.unittest.TestCase
% TestExportRoundTrip - Export to JCAMP-DX / nmrML and read back
%
% The ppm reference and the first-point setting are AnyNMR values that the
% formats have no standard place for. A round trip must keep them, so that
% the axis and the processed spectrum do not change (ADR-029 rev.2).

    properties (TestParameter)
        format = struct('jcampdx', 'jcampdx', 'nmrml', 'nmrml')
    end

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
        end
    end

    methods (Test)
        function testFidKeepsReference(testCase, format)
            original = testCase.makeFid();
            restored = testCase.roundTrip(original, format);
            testCase.verifyEqual(restored.params.ref_ppm, 4.7, 'AbsTol', 1e-9);
        end

        function testFidGivesSameSpectrum(testCase, format)
            original = testCase.makeFid();
            restored = testCase.roundTrip(original, format);
            a = nmr.processing.doFFT(original);
            b = nmr.processing.doFFT(restored);
            testCase.verifyEqual(b.spec.ppm, a.spec.ppm, 'AbsTol', 1e-6);
            testCase.verifyEqual(b.spec.data, a.spec.data, 'AbsTol', 1e-6);
        end

        function testSpectrumKeepsAxis(testCase, format)
            original = nmr.processing.doFFT(testCase.makeFid());
            restored = testCase.roundTrip(original, format);
            testCase.verifyEqual(restored.spec.ppm, original.spec.ppm, 'AbsTol', 0.01);
            testCase.verifyEqual(restored.spec.hz, original.spec.hz, 'AbsTol', 1e-6);
            testCase.verifyEqual(restored.params.ref_ppm, 4.7, 'AbsTol', 1e-9);
        end

        function testFidKeepsGroupDelay(testCase, format)
            original = testCase.makeFid();
            original.params.grpdly = 19.65625;
            original.proc.grpdly_corrected = true;
            restored = testCase.roundTrip(original, format);
            testCase.verifyEqual(restored.params.grpdly, 19.65625);
            testCase.verifyTrue(restored.proc.grpdly_corrected);
        end

        function testJcampSpectrumAxisIsInReferencedHz(testCase)
            % Other software reads the X values as ppm * frequency
            d = nmr.processing.doFFT(testCase.makeFid());
            file = [tempname '.jdx'];
            testCase.addTeardown(@() delete(file));
            nmr.io.exportJcampdx(d, file);
            first = regexp(fileread(file), '##FIRSTX= (\S+)', 'tokens', 'once');
            testCase.verifyEqual(str2double(first{1}), d.spec.ppm(1) * 400, 'AbsTol', 1e-6);
        end
    end

    methods
        function d = makeFid(~)
            % JEOL-like data: referenced axis, first point not to be halved
            n = 256; sw = 4000;
            t = (0:n-1)' / sw;
            d.raw.fid  = exp(2i*pi*500*t) .* exp(-t/0.02);
            d.raw.dim  = 1;
            d.raw.time = t;
            d.spec = struct();
            d.params = struct('bf', 400, 'sw_hz', sw, 'npts', n, ...
                'nucleus', '1H', 'ref_ppm', 4.7);
            d.proc = struct('isFT', false, 'isPhased', false, 'ph0', 0, 'ph1', 0, ...
                'first_point_corr_skip', true);
            d.info = struct('vendor', 'JEOL', 'source_path', 'synthetic', 'sample_id', 'rt');
        end

        function d = roundTrip(testCase, d, format)
            folder = string(tempname);
            mkdir(folder);
            testCase.addTeardown(@() rmdir(folder, 's'));
            if strcmp(format, 'jcampdx')
                file = char(fullfile(folder, 'out.jdx'));
                nmr.io.exportJcampdx(d, file);
                d = nmr.io.loadJcampDx(file);
            else
                file = char(fullfile(folder, 'out.nmrML'));
                nmr.io.exportNmrMl(d, file);
                d = nmr.io.loadNmrMl(file);
            end
        end
    end
end
