classdef TestNusRejected < matlab.unittest.TestCase
% TestNusRejected - Non-uniformly sampled 2D data are refused
%
% AnyNMR has no reconstruction. A normal 2D transform of NUS data gives a
% wrong spectrum, so the loaders stop with an "unsupportedNus" error.

    properties
        folder
    end

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
            addpath(fullfile(root, 'tests', 'util'));
        end
    end

    methods (TestMethodSetup)
        function makeFolder(testCase)
            testCase.folder = tempname;
            mkdir(testCase.folder);
            testCase.addTeardown(@() rmdir(testCase.folder, 's'));
        end
    end

    methods (Test)
        function testBrukerFnType(testCase)
            path = generateSyntheticBruker2D(testCase.folder);
            testCase.append(fullfile(path, 'acqus'), '##$FnTYPE= 2');
            testCase.verifyError(@() nmr.io.loadBruker(path), ...
                'nmr:io:loadBruker:unsupportedNus');
        end

        function testBrukerTraditionalLoads(testCase)
            path = generateSyntheticBruker2D(testCase.folder);
            testCase.append(fullfile(path, 'acqus'), '##$FnTYPE= 0');
            testCase.verifyEqual(nmr.io.loadBruker(path).raw.dim, 2);
        end

        function testVarianSparse(testCase)
            path = char(generateSyntheticVarian2D(testCase.folder));
            testCase.appendProcpar(path, 'sampling', 'sparse');
            testCase.verifyError(@() nmr.io.loadVarian(path), ...
                'nmr:io:loadVarian:unsupportedNus');
        end

        function testVarianOtherSamplingValueLoads(testCase)
            path = char(generateSyntheticVarian2D(testCase.folder));
            testCase.appendProcpar(path, 'sampling', 's');
            testCase.verifyEqual(nmr.io.loadVarian(path).raw.dim, 2);
        end

        function testJeolNusList(testCase)
            path = testCase.makeJdf({'Y_nuslist', '1', ''});
            testCase.verifyError(@() nmr.io.loadJeol(path), ...
                'nmr:io:loadJeol:unsupportedNus');
        end

        function testJeolMethodNus(testCase)
            path = testCase.makeJdf({'method.linear_or_nus', 'Nus', ''});
            testCase.verifyError(@() nmr.io.loadJeol(path), ...
                'nmr:io:loadJeol:unsupportedNus');
        end

        function testJeolLinearLoads(testCase)
            path = testCase.makeJdf({'method.linear_or_nus', 'Linear', ''});
            testCase.verifyEqual(nmr.io.loadJeol(path).raw.dim, 2);
        end
    end

    methods
        function append(~, file, line)
            fid = fopen(file, 'a');
            fprintf(fid, '%s\n', line);
            fclose(fid);
        end

        function appendProcpar(~, path, name, value)
            fid = fopen(fullfile(path, 'procpar'), 'a');
            fprintf(fid, '%s 2 2 8 0 0 2 1 0 1 64\n1 "%s"\n0 \n', name, value);
            fclose(fid);
        end

        function path = makeJdf(testCase, marker)
            params = [{'X_FREQ', 400, 'MHz'; 'X_SWEEP', 4000, 'Hz'; 'X_DOMAIN', '1H', ''; ...
                       'Y_FREQ', 400, 'MHz'; 'Y_SWEEP', 4000, 'Hz'; 'Y_DOMAIN', '1H', ''}; marker];
            path = fullfile(testCase.folder, 'nus.jdf');
            writeSyntheticJdf(path, params, ones(32 * 32 * 2, 1), 'points', [32 32], ...
                'axisType', [4 4], 'dataFormat', 2);
        end
    end
end
