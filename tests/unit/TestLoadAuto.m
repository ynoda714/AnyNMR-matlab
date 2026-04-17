classdef TestLoadAuto < matlab.unittest.TestCase
% TestLoadAuto - Unit tests for nmr.io.loadAuto
%
% Verifies routing logic: loadAuto delegates to the correct vendor parser
% based on nmr.util.detectVendor, and raises nmr:io:loadAuto:unknownVendor
% for unrecognized paths.
%
% Routing tests for Bruker/Varian/JEOL require binary data and are covered
% by TestLoadBruker/TestLoadVarian/TestLoadJeol. This suite focuses on:
%   - Error behaviour for undetectable paths
%   - End-to-end routing for JCAMP-DX (easily synthesised inline)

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

    methods (Access = private)
        function p = writeJdx(testCase, content)
            p = fullfile(testCase.TempDir, [num2str(randi(1e9)) '.jdx']);
            fh = fopen(p, 'w', 'n', 'UTF-8');
            fprintf(fh, '%s', content);
            fclose(fh);
        end
    end

    methods (Test)
        %% --- Error conditions ---

        function testUnknownFolderThrows(testCase)
        % Empty folder has no recognised NMR signature → unknownVendor error
            d = fullfile(testCase.TempDir, 'empty_folder');
            mkdir(d);
            testCase.verifyError(@() nmr.io.loadAuto(d), ...
                'nmr:io:loadAuto:unknownVendor');
        end

        function testNonexistentPathThrows(testCase)
        % Path that does not exist → detectVendor returns '' → unknownVendor error
            p = fullfile(testCase.TempDir, 'does_not_exist', 'data.fid');
            testCase.verifyError(@() nmr.io.loadAuto(p), ...
                'nmr:io:loadAuto:unknownVendor');
        end

        function testRandomFileExtensionThrows(testCase)
        % A file with an unrecognised extension → unknownVendor error
            p = fullfile(testCase.TempDir, 'data.xyz');
            fclose(fopen(p, 'w'));
            testCase.verifyError(@() nmr.io.loadAuto(p), ...
                'nmr:io:loadAuto:unknownVendor');
        end

        %% --- JCAMP-DX routing (end-to-end, inline data) ---

        function testJcampDxJdxRouting(testCase)
        % .jdx file is routed to loadJcampDx and returns a valid nmrData.
        % Minimal AFFN NMR SPECTRUM with 8 points.
            jdx = sprintf([ ...
                '##TITLE= AutoRouteTest\r\n' ...
                '##JCAMP-DX= 5.01\r\n' ...
                '##DATA TYPE= NMR SPECTRUM\r\n' ...
                '##.OBSERVE FREQUENCY= 500.0\r\n' ...
                '##.OBSERVE NUCLEUS= 1H\r\n' ...
                '##XUNITS= PPM\r\n' ...
                '##FIRSTX= 10.0\r\n' ...
                '##LASTX= 0.0\r\n' ...
                '##NPOINTS= 4\r\n' ...
                '##XFACTOR= 1\r\n' ...
                '##YFACTOR= 1\r\n' ...
                '##XYDATA= (X++(Y..Y))\r\n' ...
                '10.0 1 2\r\n' ...
                '3.333 3 4\r\n' ...
                '##END=\r\n']);
            p = testCase.writeJdx(jdx);
            nmrData = nmr.io.loadAuto(p);
            testCase.verifyEqual(nmrData.info.vendor, 'JCAMP-DX');
            testCase.verifyTrue(nmrData.proc.isFT);
        end

        function testJcampDxDxExtensionRouting(testCase)
        % .dx extension is also routed correctly to loadJcampDx.
            jdx = sprintf([ ...
                '##TITLE= DxRouteTest\r\n' ...
                '##JCAMP-DX= 5.01\r\n' ...
                '##DATA TYPE= NMR SPECTRUM\r\n' ...
                '##.OBSERVE FREQUENCY= 300.0\r\n' ...
                '##.OBSERVE NUCLEUS= 1H\r\n' ...
                '##XUNITS= PPM\r\n' ...
                '##FIRSTX= 12.0\r\n' ...
                '##LASTX= -2.0\r\n' ...
                '##NPOINTS= 4\r\n' ...
                '##XFACTOR= 1\r\n' ...
                '##YFACTOR= 1\r\n' ...
                '##XYDATA= (X++(Y..Y))\r\n' ...
                '12.0 5 3\r\n' ...
                '-0.667 1 0\r\n' ...
                '##END=\r\n']);
            p = fullfile(testCase.TempDir, 'spectrum.dx');
            fh = fopen(p, 'w', 'n', 'UTF-8');
            fprintf(fh, '%s', jdx);
            fclose(fh);
            nmrData = nmr.io.loadAuto(p);
            testCase.verifyEqual(nmrData.info.vendor, 'JCAMP-DX');
        end
    end
end
