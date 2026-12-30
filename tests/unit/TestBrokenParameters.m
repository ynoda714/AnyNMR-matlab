classdef TestBrokenParameters < matlab.unittest.TestCase
% TestBrokenParameters - A missing parameter is reported by name

    properties (TestParameter)
        brukerName = {'BF1', 'SW_h', 'TD', 'NUC1'}
        varianName = {'sfrq', 'sw', 'np', 'tn', 'at'}
    end

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
            addpath(fullfile(root, 'tests', 'util'));
        end
    end

    methods (Test)
        function testBruker(testCase, brukerName)
            path = char(generateSyntheticBruker(testCase.makeFolder()));
            testCase.drop(fullfile(path, 'acqus'), ['##$' brukerName '=']);
            testCase.verifyNamed(@() nmr.io.loadBruker(path), ...
                'nmr:io:loadBruker:missingParameter', brukerName);
        end

        function testBruker2DSecondAxis(testCase)
            path = char(generateSyntheticBruker2D(testCase.makeFolder()));
            testCase.drop(fullfile(path, 'acqu2s'), '##$SW_h=');
            testCase.verifyNamed(@() nmr.io.loadBruker(path), ...
                'nmr:io:loadBruker:missingParameter', 'SW_h');
        end

        function testVarian(testCase, varianName)
            path = char(generateSyntheticVarian(testCase.makeFolder()));
            testCase.drop(fullfile(path, 'procpar'), [varianName ' ']);
            testCase.verifyNamed(@() nmr.io.loadVarian(path), ...
                'nmr:io:loadVarian:missingParameter', varianName);
        end
    end

    methods
        function folder = makeFolder(testCase)
            folder = tempname;
            mkdir(folder);
            testCase.addTeardown(@() rmdir(folder, 's'));
        end

        function drop(testCase, file, prefix)
            % Remove the line that starts with prefix (a procpar entry is
            % found by its name line; without it the entry is ignored)
            lines = readlines(file);
            index = startsWith(lines, prefix);
            testCase.assertEqual(sum(index), 1, ['No single line: ' prefix]);
            writelines(lines(~index), file);
        end

        function verifyNamed(testCase, action, id, name)
            try
                action();
                testCase.verifyFail('No error');
            catch err
                testCase.verifyEqual(err.identifier, id);
                testCase.verifySubstring(err.message, name);
            end
        end
    end
end
