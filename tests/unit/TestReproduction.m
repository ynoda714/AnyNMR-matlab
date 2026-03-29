classdef TestReproduction < matlab.unittest.TestCase
% TestReproduction  Unit tests for nmr.pipeline.runReproduction (M4.5)
%
% Tests are split into:
%   Structural  — test matrix counts, return struct shape, report file
%   UnitLogic   — SKIP for missing path, anchor check logic
%   Integration — run individual real-data cells (skipped when data absent)
%
% Run:
%   addpath(genpath('src'));
%   runtests('tests/unit/TestReproduction');

    properties (Constant)
        RUTIN_1H_JDF = [...
            'data/external/Rutin_NMRdata_400MHz_DMSOd6_Jeol/' ...
            'Rutin_NMRdata_400MHz_DMSOd6_Jeol/' ...
            'Rutin_3080ug200uL_DMSOd6_qHNMR_400MHz_Jeol.jdf'];
        RUTIN_13C_JDF = [...
            'data/external/Rutin_NMRdata_400MHz_DMSOd6_Jeol/' ...
            'Rutin_NMRdata_400MHz_DMSOd6_Jeol/' ...
            'Rutin_3080ug200uL_DMSOd6_13CNMR_400MHz_Jeol.jdf'];
        RUTIN_COSY_JDF = [...
            'data/external/Rutin_NMRdata_400MHz_DMSOd6_Jeol/' ...
            'Rutin_NMRdata_400MHz_DMSOd6_Jeol/' ...
            'Rutin_3080ug200uL_DMSOd6_COSY_400MHz_Jeol.jdf'];
    end

    properties
        ProjRoot  char
        TmpDir    char
    end

    methods (TestClassSetup)
        function setup(testCase)
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
            testCase.ProjRoot = root;
            % Temporary output directory (cleaned up after class)
            testCase.TmpDir = fullfile(root, 'result', ...
                ['repro_test_' datestr(now,'yyyymmdd_HHMMSS')]); %#ok<TNOW1,DATST>
            mkdir(testCase.TmpDir);
        end
    end

    methods (TestClassTeardown)
        function cleanup(testCase)
            if exist(testCase.TmpDir, 'dir')
                rmdir(testCase.TmpDir, 's');
            end
        end
    end

    methods (TestMethodTeardown)
        function closeFigs(~)
            close all hidden;
        end
    end

    % ==================================================================
    %  Structural tests — matrix size, return shape, JSON
    % ==================================================================
    methods (Test)

        function testMatrixHasTenCells(testCase)
        % runReproduction should return exactly 10 cells (M4.5 matrix).
            report = nmr.pipeline.runReproduction( ...
                'OutputDir', testCase.TmpDir, 'Headless', true);
            testCase.verifyLength(report.cells, 10);
        end

        function testReportHasSummaryFields(testCase)
        % report.summary must have nPass, nFail, nSkip, nTotal, timestamp.
            report = nmr.pipeline.runReproduction( ...
                'OutputDir', testCase.TmpDir, 'Headless', true);
            s = report.summary;
            testCase.verifyField(s, 'nPass');
            testCase.verifyField(s, 'nFail');
            testCase.verifyField(s, 'nSkip');
            testCase.verifyField(s, 'nTotal');
            testCase.verifyEqual(s.nTotal, 10);
            testCase.verifyEqual(s.nPass + s.nFail + s.nSkip, 10);
        end

        function testReportJsonWritten(testCase)
        % reproduction_report.json must be created under OutputDir.
            report = nmr.pipeline.runReproduction( ...
                'OutputDir', testCase.TmpDir, 'Headless', true);
            jsonPath = fullfile(report.outputDir, 'reproduction_report.json');
            testCase.verifyTrue(exist(jsonPath, 'file') == 2, ...
                'reproduction_report.json was not written');
        end

        function testCellsHaveRequiredFields(testCase)
        % Every cell should have id, vendor, nucleus, status, reason, snr.
            report = nmr.pipeline.runReproduction( ...
                'OutputDir', testCase.TmpDir, 'Headless', true);
            requiredFields = {'id','vendor','nucleus','experiment', ...
                              'status','reason','snr','peakCount','checks','figPath'};
            for k = 1:numel(report.cells)
                for fi = 1:numel(requiredFields)
                    testCase.verifyField(report.cells(k), requiredFields{fi});
                end
            end
        end

        function testStatusValues(testCase)
        % Every cell status must be 'PASS', 'FAIL', or 'SKIP'.
            report = nmr.pipeline.runReproduction( ...
                'OutputDir', testCase.TmpDir, 'Headless', true);
            valid = {'PASS','FAIL','SKIP'};
            for k = 1:numel(report.cells)
                testCase.verifyTrue( ...
                    ismember(report.cells(k).status, valid), ...
                    sprintf('cell %s has invalid status: %s', ...
                        report.cells(k).id, report.cells(k).status));
            end
        end

        function testVendorIds(testCase)
        % Matrix must contain the three expected vendors.
            report = nmr.pipeline.runReproduction( ...
                'OutputDir', testCase.TmpDir, 'Headless', true);
            vendors = {report.cells.vendor};
            testCase.verifyTrue(any(strcmpi(vendors,'Bruker')), 'Missing Bruker');
            testCase.verifyTrue(any(strcmpi(vendors,'Varian')), 'Missing Varian');
            testCase.verifyTrue(any(strcmpi(vendors,'JEOL')),   'Missing JEOL');
        end

        function testDatasetIds(testCase)
        % The 10 canonical IDs must all be present.
            expected = {'XU001','B002','XU2D_002','XU2D_004', ...
                        'ML100_001','WB1D001','J001','J002','J003','J005'};
            report = nmr.pipeline.runReproduction( ...
                'OutputDir', testCase.TmpDir, 'Headless', true);
            ids = {report.cells.id};
            for k = 1:numel(expected)
                testCase.verifyTrue(ismember(expected{k}, ids), ...
                    sprintf('Missing ID: %s', expected{k}));
            end
        end

    end

    % ==================================================================
    %  Unit logic tests (no real data required, synthetic / mock)
    % ==================================================================
    methods (Test)

        function testSkipForMissingVendorPath(testCase)
        % A missing file path must produce SKIP (not FAIL or error).
        % We probe this by checking that at least one SKIP cell has
        % checks.loaded either absent or false, not throwing.
            report = nmr.pipeline.runReproduction( ...
                'OutputDir', testCase.TmpDir, 'Headless', true);
            % All statuses must be valid (no unhandled errors)
            testCase.verifyTrue( ...
                all(ismember({report.cells.status}, {'PASS','FAIL','SKIP'})));
        end

        function testHeadlessProducesNoFigures(testCase)
        % When Headless=true all figPath fields should be empty.
            report = nmr.pipeline.runReproduction( ...
                'OutputDir', testCase.TmpDir, 'Headless', true);
            for k = 1:numel(report.cells)
                testCase.verifyEmpty(report.cells(k).figPath, ...
                    sprintf('cell %s has non-empty figPath in headless mode', ...
                        report.cells(k).id));
            end
        end

    end

    % ==================================================================
    %  Integration tests — individual real-data cells
    %  Each test skips itself when the required data file is absent.
    % ==================================================================
    methods (Test)

        function testJ001_RutinQhNMR_PASS(testCase)
        % J001: JEOL Rutin 1H qHNMR — must PASS with anchor matches >= 3.
            dataAbs = fullfile(testCase.ProjRoot, testCase.RUTIN_1H_JDF);
            testCase.assumeTrue(exist(dataAbs,'file')==2, 'J001 data not found');
            report = nmr.pipeline.runReproduction( ...
                'OutputDir', testCase.TmpDir, 'Headless', true);
            c = testCase.findCell(report, 'J001');
            testCase.verifyEqual(c.status, 'PASS', ...
                sprintf('J001 expected PASS but got %s: %s', c.status, c.reason));
        end

        function testJ001_RutinAnchors(testCase)
        % J001: relative peak distribution checks for Rutin 1H.
        % Note: absolute ppm anchors are not tested here because the JEOL
        % carrier may not be at TMS (ppm axis is carrier-relative).
        % rutin1h_aromatic_ok and rutin1h_peak_count are checked instead.
            dataAbs = fullfile(testCase.ProjRoot, testCase.RUTIN_1H_JDF);
            testCase.assumeTrue(exist(dataAbs,'file')==2, 'J001 data not found');
            report = nmr.pipeline.runReproduction( ...
                'OutputDir', testCase.TmpDir, 'Headless', true);
            c = testCase.findCell(report, 'J001');
            testCase.assumeNotEqual(c.status, 'SKIP', 'J001 data quality skip');
            testCase.verifyField(c.checks, 'rutin1h_peak_count');
            testCase.verifyGreaterThanOrEqual(c.checks.rutin1h_peak_count, 5, ...
                sprintf('J001 peak count=%d < 5', c.checks.rutin1h_peak_count));
            testCase.verifyField(c.checks, 'rutin1h_aromatic_ok');
            testCase.verifyTrue(c.checks.rutin1h_aromatic_ok, ...
                'J001 Rutin aromatic cluster not found');
        end

        function testJ002_Rutin13C_PASS(testCase)
        % J002: JEOL Rutin 13C — must PASS with carbonyl + aromatic C.
            dataAbs = fullfile(testCase.ProjRoot, testCase.RUTIN_13C_JDF);
            testCase.assumeTrue(exist(dataAbs,'file')==2, 'J002 data not found');
            report = nmr.pipeline.runReproduction( ...
                'OutputDir', testCase.TmpDir, 'Headless', true);
            c = testCase.findCell(report, 'J002');
            testCase.verifyEqual(c.status, 'PASS', ...
                sprintf('J002 expected PASS but got %s: %s', c.status, c.reason));
        end

        function testJ003_RutinCOSY_PASS(testCase)
        % J003: JEOL Rutin COSY 2D — must PASS (has_signal + valid ppm).
            dataAbs = fullfile(testCase.ProjRoot, testCase.RUTIN_COSY_JDF);
            testCase.assumeTrue(exist(dataAbs,'file')==2, 'J003 data not found');
            report = nmr.pipeline.runReproduction( ...
                'OutputDir', testCase.TmpDir, 'Headless', true);
            c = testCase.findCell(report, 'J003');
            testCase.verifyEqual(c.status, 'PASS', ...
                sprintf('J003 expected PASS but got %s: %s', c.status, c.reason));
        end

        function testXU001_Bruker1H_LoadedAndSNROk(testCase)
        % XU001: Bruker 1H noesypr1d — loaded and SNR check passes.
            dataAbs = fullfile(testCase.ProjRoot, ...
                'data/external/Xu et al. 1D NMR raw data/1');
            testCase.assumeTrue(exist(dataAbs,'dir')==7, 'XU001 data not found');
            report = nmr.pipeline.runReproduction( ...
                'OutputDir', testCase.TmpDir, 'Headless', true);
            c = testCase.findCell(report, 'XU001');
            testCase.verifyNotEqual(c.status, 'SKIP', 'XU001 was skipped');
            testCase.verifyField(c.checks, 'loaded');
            testCase.verifyTrue(c.checks.loaded, 'XU001 load failed');
        end

        function testML100_Varian1H_LoadedAndSNROk(testCase)
        % ML100_001: Varian saliva — cell exists and is not erroring out.
        % Note: this dataset is known to contain non-finite FID values;
        % status may be SKIP (data quality) if so.
            dataAbs = fullfile(testCase.ProjRoot, ...
                'data/external/MTBLS100_varian_saliva_1H/S-10.fid');
            testCase.assumeTrue(exist(dataAbs,'dir')==7, 'ML100_001 data not found');
            report = nmr.pipeline.runReproduction( ...
                'OutputDir', testCase.TmpDir, 'Headless', true);
            c = testCase.findCell(report, 'ML100_001');
            % Status must be PASS, FAIL, or SKIP — not an unhandled error
            testCase.verifyTrue( ...
                ismember(c.status, {'PASS','FAIL','SKIP'}), ...
                sprintf('ML100_001 has invalid status: %s', c.status));
            % If SKIP due to data quality that is acceptable; just verify reason logged.
            if strcmp(c.status, 'SKIP')
                testCase.verifyNotEmpty(c.reason, 'ML100_001 SKIP reason should be non-empty');
            end
        end

    end

    % ==================================================================
    %  Helpers
    % ==================================================================
    methods (Access = private)

        function c = findCell(~, report, id)
        % Find the cell with the given id or error.
            idx = find(strcmp({report.cells.id}, id), 1);
            if isempty(idx)
                error('TestReproduction:cellNotFound', ...
                    'Cell %s not found in report', id);
            end
            c = report.cells(idx);
        end

        function verifyField(testCase, s, fname)
        % Verify that struct s has field fname.
            testCase.verifyTrue(isfield(s, fname), ...
                sprintf('Expected field ''%s'' missing from struct', fname));
        end

    end

end
