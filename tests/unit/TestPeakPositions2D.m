classdef TestPeakPositions2D < matlab.unittest.TestCase
% TestPeakPositions2D - A 2D peak appears at its chemical shift on both axes
%
% JEOL positions are tested in TestLoadJeolAxis. Here: Bruker and Varian
% States data with one signal at (+600 Hz, +300 Hz) from the carriers.

    properties (TestParameter)
        vendor = struct('bruker', 'bruker', 'varian', 'varian')
    end

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
            addpath(fullfile(root, 'tests', 'util'));
        end
    end

    methods (Test)
        function testPeakPosition(testCase, vendor)
            folder = tempname;
            mkdir(folder);
            testCase.addTeardown(@() rmdir(folder, 's'));
            if strcmp(vendor, 'bruker')
                path = generateSyntheticBruker2D(folder, 'frequencies', [600 300], ...
                    'npF1', 128, 'FnMODE', 4);
                d = nmr.io.loadBruker(path);
            else
                path = generateSyntheticVarian2D(folder, frequencies=[600 300], ni=64);
                d = nmr.io.loadVarian(char(path));
            end
            d = nmr.processing.doFFT2D(d);
            [~, index] = max(abs(d.spec.data(:)));
            [i2, i1] = ind2sub(size(d.spec.data), index);
            testCase.verifyEqual(d.spec.ppm(i2), d.params.ref_ppm + 600 / 600, 'AbsTol', 0.05);
            testCase.verifyEqual(d.spec.ppm_f1(i1), d.params.ref_ppm_f1 + 300 / 600, 'AbsTol', 0.2);
        end
    end
end
