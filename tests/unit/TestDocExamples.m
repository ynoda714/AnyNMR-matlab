classdef TestDocExamples < matlab.unittest.TestCase
% TestDocExamples - The MATLAB code in the README and the quick start runs.
%
%   The blocks run as written, in a temporary copy of the project that holds
%   synthetic data at the placeholder paths ("path/to/..."). The Japanese
%   documents have the same code (TestDocPairs).

    properties (Constant)
        ROOT = fileparts(fileparts(fileparts(mfilename('fullpath'))))
    end

    properties
        Project
    end

    methods (TestMethodSetup)
        function makeProject(testCase)
            import matlab.unittest.fixtures.TemporaryFolderFixture
            import matlab.unittest.fixtures.CurrentFolderFixture
            import matlab.unittest.fixtures.PathFixture
            tmp = testCase.applyFixture(TemporaryFolderFixture);
            testCase.Project = tmp.Folder;
            copyfile(fullfile(testCase.ROOT, 'src'), fullfile(tmp.Folder, 'src'));
            copyfile(fullfile(testCase.ROOT, 'data', 'sample'), fullfile(tmp.Folder, 'data', 'sample'));
            testCase.applyFixture(PathFixture(fullfile(testCase.ROOT, 'tests', 'util')));
            testCase.applyFixture(PathFixture(fullfile(tmp.Folder, 'src')));
            testCase.applyFixture(CurrentFolderFixture(tmp.Folder));
            testCase.makePlaceholderData();

            oldPath = path;
            testCase.addTeardown(@() path(oldPath));
            visible = get(groot, 'defaultFigureVisible');
            set(groot, 'defaultFigureVisible', 'off');
            testCase.addTeardown(@() set(groot, 'defaultFigureVisible', visible));
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
        end
    end

    methods (Test)
        function readmeCodeRuns(testCase)
            testCase.runBlocks('README.md');
        end

        function quickstartCodeRuns(testCase)
            testCase.runBlocks('docs/quickstart.md');
        end

        function quickSettingsMatchMainScript(testCase)
            main = settings(readText(fullfile(testCase.ROOT, 'main_nmr.m')));
            testCase.assertNotEmpty(main.keys);
            for doc = ["docs/quickstart.md", "docs/ja/quickstart.ja.md"]
                txt = readText(fullfile(testCase.ROOT, doc));
                shown = settings(txt);
                testCase.verifyNotEmpty(shown.keys, doc + ": no settings block");
                for name = string(shown.keys)
                    % The block shows a path to edit in place of the empty default.
                    if name == "NMR_DATA_PATH", continue, end
                    testCase.verifyTrue(isKey(main, name), doc + ": " + name);
                    if isKey(main, name)
                        testCase.verifyEqual(shown(name), main(name), doc + ": " + name);
                    end
                end
                rows = regexp(txt, "^\| *`(NMR_\w+)` *\|[^\n]*\| *`([^`\n]*)` *\|", ...
                    "tokens", "lineanchors");
                testCase.verifyNotEmpty(rows, doc + ": no settings table");
                for k = 1:numel(rows)
                    name = string(rows{k}{1});
                    testCase.verifyTrue(isKey(main, name), doc + ": " + name);
                    if isKey(main, name)
                        testCase.verifyEqual(string(rows{k}{2}), main(name), ...
                            doc + " table: " + name);
                    end
                end
            end
        end
    end

    methods (Access = private)
        function runBlocks(testCase, doc)
            txt = readText(fullfile(testCase.ROOT, doc));
            blocks = regexp(txt, "^```matlab\n(.*?)^```", "tokens", "lineanchors");
            testCase.assertNotEmpty(blocks, doc);
            for k = 1:numel(blocks)
                code = string(blocks{k}{1});
                % Settings to edit in main_nmr.m, not code to run.
                if contains(code, "Quick Settings"), continue, end
                % The qNMR block continues from a processed spectrum.
                if contains(code, "% After 1D processing")
                    code = "addpath(genpath('src'));" + newline + ...
                        "nmrData = nmr.io.loadAuto('data/sample/bruker_1h/1');" + newline + ...
                        "nmrData = nmr.processing.processFid(nmrData, 'em', 0.3, 2);" + newline + ...
                        "nmrData = nmr.processing.autoPhase(nmrData);" + newline + code;
                end
                before = findall(groot, 'Type', 'figure');
                try
                    evaluate(char(code));
                catch err
                    testCase.verifyFail(sprintf('%s, MATLAB block %d: %s', doc, k, err.message));
                end
                % Blocks are separate examples. An app left open also stops a
                % later interactive plot in -batch.
                drawnow
                delete(setdiff(findall(groot, 'Type', 'figure'), before));
            end
        end

        function makePlaceholderData(testCase)
            sample = fullfile(testCase.ROOT, 'data', 'sample');
            for target = ["bruker/1", "sample_A/1", "sample_B/1", "sample_C/1"]
                copyfile(fullfile(sample, 'bruker_1h', '1'), fullfile('path', 'to', target));
            end
            copyfile(fullfile(sample, 'bruker_cosy', '1'), fullfile('path', 'to', 'bruker', '2d_exp'));
            fid = generateSyntheticVarian(fullfile(testCase.Project, 'made'));
            copyfile(fid, fullfile('path', 'to', 'sample.fid'));
            copyfile(fid, fullfile('path', 'to', 'archive', 'a', 'one.fid'));
            jdf = generateSyntheticJeol(fullfile(testCase.Project, 'made'));
            copyfile(jdf, fullfile('path', 'to', 'sample.jdf'));
        end
    end
end

function evaluate(code__)
    % Each block gets its own workspace.
    evalc(code__);
end

function txt = readText(file)
    txt = string(fileread(file, Encoding="UTF-8"));
    txt = erase(txt, [string(char(65279)), string(char(13))]);
end

function map = settings(txt)
    % NMR_* assignments as written, keyed by name.
    tok = regexp(txt, "^(NMR_\w+) *= *([^;\n]*);", "tokens", "lineanchors");
    map = containers.Map('KeyType', 'char', 'ValueType', 'any');
    for k = 1:numel(tok)
        map(char(tok{k}{1})) = strip(string(tok{k}{2}));
    end
end
