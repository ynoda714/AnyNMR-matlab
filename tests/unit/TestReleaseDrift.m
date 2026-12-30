classdef TestReleaseDrift < matlab.unittest.TestCase
% TestReleaseDrift - Keep the supported release and requirements consistent.

    properties (Constant)
        ROOT = fileparts(fileparts(fileparts(mfilename('fullpath'))))
        % Kept in the development repository only (config/publish_manifest.json)
        NOT_PUBLISHED = {'AGENTS.md', '.vscode/mcp.json', 'scripts/run_matlab_batch.ps1'}
    end

    properties (TestParameter)
        releaseFile = {'README.md', 'docs/ja/README.ja.md', ...
            'docs/quickstart.md', 'docs/ja/quickstart.ja.md', 'AGENTS.md', ...
            'CONTRIBUTING.md', ...
            '.github/ISSUE_TEMPLATE/bug_report.yml', '.vscode/mcp.json', ...
            'scripts/run_matlab_batch.ps1'}
        requirementFile = {'README.md', 'docs/ja/README.ja.md', ...
            'docs/quickstart.md', 'docs/ja/quickstart.ja.md', 'AGENTS.md'}
        entryScript = {'main_nmr.m', 'scripts/quick_look.m'}
        versionFile = {'docs/quickstart.md', 'docs/ja/quickstart.ja.md', ...
            'docs/function_catalog.md', 'docs/ja/function_catalog.ja.md'}
        changelog = {'CHANGELOG.md', 'docs/ja/CHANGELOG.ja.md'}
    end

    methods (Test)
        function namesSupportedReleaseOnly(testCase, releaseFile)
            txt = testCase.readProjectFile(releaseFile);
            testCase.verifySubstring(txt, 'R2026b');
            testCase.verifyFalse(contains(txt, 'R2025b'), ...
                'Old release is still named.');
        end

        function listsAllToolboxes(testCase, requirementFile)
            txt = testCase.readProjectFile(requirementFile);
            testCase.verifySubstring(txt, 'Signal Processing Toolbox');
            testCase.verifySubstring(txt, 'Curve Fitting Toolbox');
            testCase.verifySubstring(txt, 'Statistics and Machine Learning Toolbox');
        end

        function statesTheReleasedVersion(testCase, versionFile)
            txt = testCase.readProjectFile(versionFile);
            found = regexp(txt, '\<v\d+\.\d+\.\d+', 'match');
            testCase.verifyNotEmpty(found, 'No version is stated.');
            testCase.verifyEqual(unique(found), {'v2.0.0'});
        end

        function latestChangelogEntryIsThisVersion(testCase, changelog)
            txt = testCase.readProjectFile(changelog);
            found = regexp(txt, '^## \[(v\d+\.\d+\.\d+)\]', 'tokens', ...
                'once', 'lineanchors');
            testCase.verifyEqual(found, {'v2.0.0'});
        end

        function entryScriptCanSelectJdfFile(testCase, entryScript)
            txt = fileread(fullfile(testCase.ROOT, entryScript));
            testCase.verifySubstring(txt, 'uigetfile');
            testCase.verifySubstring(txt, '*.jdf');
            testCase.verifySubstring(txt, 'uigetdir');
        end
    end

    methods (Access = private)
        function txt = readProjectFile(testCase, name)
            file = fullfile(testCase.ROOT, name);
            if ismember(name, testCase.NOT_PUBLISHED)
                testCase.assumeTrue(isfile(file), [name ' is not published (skip)']);
            end
            txt = fileread(file);
        end
    end
end
