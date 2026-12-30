function results = run_tests(group)
%RUN_TESTS  Runs a test suite and prints a PASS/FAIL summary.
%
%   Single entry point for verification, usable from any agent (Claude via MATLAB
%   MCP, Codex/Copilot via scripts/run_matlab_batch.ps1) and by humans.
%
%   Group names mirror the "確認モード選択ガイド" in AGENTS.md.
%
%   Usage (from MATLAB):
%     run_tests               % "quick" (default) -- unit minus TestReproduction (~5 min)
%     run_tests("full")       % all unit incl. TestReproduction (~15 min)
%     run_tests("smoke")      % tests/smoke/*.m -- requires real data under data/
%     run_tests("regression") % tests/regression/run_regression.m
%     run_tests("all")        % full + smoke
%
%   Usage (from a shell -- Codex, CI, plain terminal):
%     powershell -ExecutionPolicy Bypass -File scripts/run_matlab_batch.ps1 ^
%         -MatlabCommand "addpath('tests'); run_tests"
%
%   On failure this calls error(), so `matlab -batch` exits nonzero and callers
%   can detect it from the exit code. A passing run exits 0.
%
%   NOTE: TestReproduction lives in tests/unit/ but is really an integration test
%   (see AGENTS.md). It is excluded from "quick" and included in "full".

arguments
    group (1,1) string = "quick"
end

% ── Path setup ───────────────────────────────────────────────────────────
thisDir     = fileparts(mfilename('fullpath'));   % tests/
projectRoot = fileparts(thisDir);                 % project root
addpath(genpath(fullfile(projectRoot, 'src')));
addpath(fullfile(projectRoot, 'tests', 'smoke'));
addpath(fullfile(projectRoot, 'tests', 'regression'));

started = tic;
fprintf("\n=== run_tests: group=%s ===\n\n", group);

switch lower(group)
    case "quick"
        results = local_run_unit(projectRoot, false);
    case "full"
        results = local_run_unit(projectRoot, true);
    case "smoke"
        results = local_run_smoke(projectRoot);
    case "regression"
        results = local_run_regression();
    case "all"
        r1 = local_run_unit(projectRoot, true);
        r2 = local_run_smoke(projectRoot);
        results = struct('nPass', r1.nPass + r2.nPass, ...
                         'nFail', r1.nFail + r2.nFail, ...
                         'nTotal', r1.nTotal + r2.nTotal, ...
                         'failed', [r1.failed; r2.failed]);
    otherwise
        error("run_tests:UnknownGroup", ...
            "Unknown group '%s'. Use quick / full / smoke / regression / all.", group);
end

elapsed = toc(started);

% ── Summary ──────────────────────────────────────────────────────────────
% Incomplete = tests that neither passed nor failed (assumption filters /
% graceful skips, e.g. TestLoadJeolArrayed when its .jdf is absent).
% Report it explicitly, otherwise PASS + FAIL will not equal Total and the
% reader is left to guess where the difference went.
nIncomplete = results.nTotal - results.nPass - results.nFail;
fprintf("\n=== RESULT: %d PASS / %d FAIL / %d Incomplete / %d Total  (%.1f s) ===\n", ...
    results.nPass, results.nFail, nIncomplete, results.nTotal, elapsed);
if nIncomplete > 0
    fprintf("    (Incomplete = skipped by assumption filter -- e.g. optional data not present)\n");
end

if results.nFail > 0
    fprintf("\nFailed:\n");
    for i = 1:numel(results.failed)
        fprintf("  - %s\n", results.failed(i));
    end
    fprintf("\n");
    % error() so that `matlab -batch` exits nonzero for shell / CI callers.
    error("run_tests:Failed", "%d of %d tests failed.", results.nFail, results.nTotal);
end

fprintf("\n");
if nargout == 0
    clear results;
end
end

% =========================================================================
% Local helpers
% =========================================================================

function out = local_run_unit(projectRoot, includeReproduction)
%LOCAL_RUN_UNIT  Runs matlab.unittest suite under tests/unit.
suite = testsuite(fullfile(projectRoot, 'tests', 'unit'));
if ~includeReproduction
    keep  = ~contains(string({suite.Name}), "TestReproduction");
    suite = suite(keep);
    fprintf('  (TestReproduction excluded -- integration test, use "full" to include)\n\n');
end

runner = matlab.unittest.TestRunner.withTextOutput;
r      = runner.run(suite);

failedNames = strings(0, 1);
if any([r.Failed])
    failedNames = string({r([r.Failed]).Name})';
end
out = struct('nPass', sum([r.Passed]), 'nFail', sum([r.Failed]), ...
             'nTotal', numel(r), 'failed', failedNames);
end

function out = local_run_smoke(projectRoot)
%LOCAL_RUN_SMOKE  Runs every tests/smoke/test_*_smoke.m.
%   Discovered dynamically so the list cannot drift out of sync with the folder.
files = dir(fullfile(projectRoot, 'tests', 'smoke', 'test_*_smoke.m'));
names = string({files.name});
names = erase(names, ".m");

failedNames = strings(0, 1);
nPass = 0;
for i = 1:numel(names)
    try
        feval(char(names(i)));
        fprintf("  [PASS] %s\n", names(i));
        nPass = nPass + 1;
    catch ex
        fprintf("  [FAIL] %s -- %s\n", names(i), ex.message);
        failedNames(end+1, 1) = names(i) + ": " + string(ex.message); %#ok<AGROW>
    end
end
out = struct('nPass', nPass, 'nFail', numel(failedNames), ...
             'nTotal', numel(names), 'failed', failedNames);
end

function out = local_run_regression()
%LOCAL_RUN_REGRESSION  Runs the golden-value regression suite.
failedNames = strings(0, 1);
try
    run_regression();
    out = struct('nPass', 1, 'nFail', 0, 'nTotal', 1, 'failed', failedNames);
catch ex
    failedNames(end+1, 1) = "run_regression: " + string(ex.message);
    out = struct('nPass', 0, 'nFail', 1, 'nTotal', 1, 'failed', failedNames);
end
end
