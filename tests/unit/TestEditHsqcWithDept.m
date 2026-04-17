classdef TestEditHsqcWithDept < matlab.unittest.TestCase
% TestEditHsqcWithDept - Unit tests for nmr.processing.editHsqcWithDept

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
        end
    end

    methods (Test)

        %% --- Error handling ---

        function testRejectsNoCorrelations(testCase)
            % makeNmrData() has no correlations field — error expected
            d = makeNmrData();
            dept = makeDeptResult({'CH'}, [30.0]);
            testCase.verifyError( ...
                @() nmr.processing.editHsqcWithDept(d, dept), ...
                'nmr:processing:editHsqcWithDept:noCorrelations');
        end

        function testRejectsEmptyCorrelations(testCase)
            d = makeNmrData();
            d.correlations = [];
            dept = makeDeptResult({'CH'}, [30.0]);
            testCase.verifyError( ...
                @() nmr.processing.editHsqcWithDept(d, dept), ...
                'nmr:processing:editHsqcWithDept:noCorrelations');
        end

        function testRejectsInvalidDeptResult(testCase)
            d = makeNmrData();
            d.correlations = makeCorrelations([3.5], [30.0]);
            testCase.verifyError( ...
                @() nmr.processing.editHsqcWithDept(d, 'not_a_struct'), ...
                'nmr:processing:editHsqcWithDept:invalidDeptResult');
        end

        function testRejectsDeptResultMissingPpmField(testCase)
            % deptResult with multiplicity only (no ppm field) → error
            d = makeNmrData();
            d.correlations = makeCorrelations([3.5], [30.0]);
            badDept.multiplicity = 'CH';   % ppm field absent
            testCase.verifyError( ...
                @() nmr.processing.editHsqcWithDept(d, badDept), ...
                'nmr:processing:editHsqcWithDept:missingDeptFields');
        end

        function testRejectsDeptResultMissingMultiplicityField(testCase)
            % deptResult with ppm only (no multiplicity field) → error
            d = makeNmrData();
            d.correlations = makeCorrelations([3.5], [30.0]);
            badDept.ppm = 30.0;            % multiplicity field absent
            testCase.verifyError( ...
                @() nmr.processing.editHsqcWithDept(d, badDept), ...
                'nmr:processing:editHsqcWithDept:missingDeptFields');
        end

        %% --- Basic assignment ---

        function testSingleMatchCH(testCase)
            d = makeNmrData();
            d.correlations = makeCorrelations([3.5], [30.0]);
            dept = makeDeptResult({'CH'}, [30.0]);
            out = nmr.processing.editHsqcWithDept(d, dept);
            testCase.verifyEqual(out.correlations(1).multiplicity, 'CH');
        end

        function testSingleMatchCH2(testCase)
            d = makeNmrData();
            d.correlations = makeCorrelations([2.1], [45.0]);
            dept = makeDeptResult({'CH2'}, [45.0]);
            out = nmr.processing.editHsqcWithDept(d, dept);
            testCase.verifyEqual(out.correlations(1).multiplicity, 'CH2');
        end

        function testSingleMatchCH3(testCase)
            d = makeNmrData();
            d.correlations = makeCorrelations([0.9], [18.0]);
            dept = makeDeptResult({'CH3'}, [18.0]);
            out = nmr.processing.editHsqcWithDept(d, dept);
            testCase.verifyEqual(out.correlations(1).multiplicity, 'CH3');
        end

        function testSingleMatchUnknown(testCase)
            d = makeNmrData();
            d.correlations = makeCorrelations([3.5], [30.0]);
            dept = makeDeptResult({'unknown'}, [30.0]);
            out = nmr.processing.editHsqcWithDept(d, dept);
            testCase.verifyEqual(out.correlations(1).multiplicity, 'unknown');
        end

        %% --- Multiple peaks ---

        function testMultiplePeaksMatched(testCase)
            % 3 HSQC correlations, all matched to DEPT
            ppmH  = [3.5, 2.1, 0.9];
            ppmC  = [30.0, 45.0, 18.0];
            mults = {'CH', 'CH2', 'CH3'};
            d = makeNmrData();
            d.correlations = makeCorrelations(ppmH, ppmC);
            dept = makeDeptResult(mults, ppmC);
            out = nmr.processing.editHsqcWithDept(d, dept);
            for k = 1:3
                testCase.verifyEqual(out.correlations(k).multiplicity, mults{k});
            end
        end

        function testUnmatchedPeakGetsEmptyString(testCase)
            % One HSQC peak at 55.0 ppm 13C, but DEPT has peak at 30.0 ppm
            d = makeNmrData();
            d.correlations = makeCorrelations([3.5], [55.0]);
            dept = makeDeptResult({'CH'}, [30.0]);
            out = nmr.processing.editHsqcWithDept(d, dept);
            testCase.verifyEqual(out.correlations(1).multiplicity, '');
        end

        function testPartialMatch(testCase)
            % 2 HSQC peaks: first matches, second does not
            ppmH = [3.5, 7.2];
            ppmC = [30.0, 128.0];
            d = makeNmrData();
            d.correlations = makeCorrelations(ppmH, ppmC);
            % DEPT only has 30.0 ppm
            dept = makeDeptResult({'CH'}, [30.0]);
            out = nmr.processing.editHsqcWithDept(d, dept);
            testCase.verifyEqual(out.correlations(1).multiplicity, 'CH');
            testCase.verifyEqual(out.correlations(2).multiplicity, '');
        end

        %% --- PpmTol ---

        function testPpmTolWithinRange(testCase)
            % Match succeeds when distance < PpmTol (0.09 < 0.10)
            d = makeNmrData();
            d.correlations = makeCorrelations([3.5], [30.09]);
            dept = makeDeptResult({'CH'}, [30.0]);
            out = nmr.processing.editHsqcWithDept(d, dept, 'PpmTol', 0.1);
            testCase.verifyEqual(out.correlations(1).multiplicity, 'CH');
        end

        function testPpmTolTooSmall(testCase)
            % Distance 0.15 ppm > PpmTol 0.1 → no match
            d = makeNmrData();
            d.correlations = makeCorrelations([3.5], [30.15]);
            dept = makeDeptResult({'CH'}, [30.0]);
            out = nmr.processing.editHsqcWithDept(d, dept, 'PpmTol', 0.1);
            testCase.verifyEqual(out.correlations(1).multiplicity, '');
        end

        function testPpmTolLarger(testCase)
            % With larger tolerance, distant peak is matched
            d = makeNmrData();
            d.correlations = makeCorrelations([3.5], [30.2]);
            dept = makeDeptResult({'CH3'}, [30.0]);
            out = nmr.processing.editHsqcWithDept(d, dept, 'PpmTol', 0.25);
            testCase.verifyEqual(out.correlations(1).multiplicity, 'CH3');
        end

        function testClosestDeptPickedAmongMultiple(testCase)
            % Two DEPT peaks both within tolerance; closest should be picked
            d = makeNmrData();
            d.correlations = makeCorrelations([3.5], [30.05]);
            dept = makeDeptResult({'CH', 'CH2'}, [30.0, 30.09]);
            out = nmr.processing.editHsqcWithDept(d, dept, 'PpmTol', 0.2);
            % distance to 30.0 = 0.05, distance to 30.09 = 0.04 → CH2
            testCase.verifyEqual(out.correlations(1).multiplicity, 'CH2');
        end

        %% --- Empty deptResult ---

        function testEmptyDeptResultAllEmpty(testCase)
            d = makeNmrData();
            d.correlations = makeCorrelations([3.5, 2.1], [30.0, 45.0]);
            out = nmr.processing.editHsqcWithDept(d, []);
            testCase.verifyEqual(out.correlations(1).multiplicity, '');
            testCase.verifyEqual(out.correlations(2).multiplicity, '');
        end

        %% --- History ---

        function testHistoryAppended(testCase)
            d = makeNmrData();
            d.correlations = makeCorrelations([3.5], [30.0]);
            dept = makeDeptResult({'CH'}, [30.0]);
            out = nmr.processing.editHsqcWithDept(d, dept);
            ops = {out.proc.history.operation};
            testCase.verifyTrue(any(strcmp(ops, 'editHsqcWithDept')));
        end

        function testHistoryMatchCount(testCase)
            d = makeNmrData();
            d.correlations = makeCorrelations([3.5, 7.2], [30.0, 200.0]);
            % DEPT only has 30.0; 200 ppm is not matched
            dept = makeDeptResult({'CH'}, [30.0]);
            out = nmr.processing.editHsqcWithDept(d, dept);
            % Find editHsqcWithDept in history
            idx = find(strcmp({out.proc.history.operation}, 'editHsqcWithDept'), 1, 'last');
            testCase.verifyEqual(out.proc.history(idx).params.nMatched, 1);
            testCase.verifyEqual(out.proc.history(idx).params.nCorr,    2);
        end

        %% --- Existing fields preserved ---

        function testExistingCorrelationFieldsPreserved(testCase)
            d = makeNmrData();
            d.correlations = makeCorrelations([3.5], [30.0]);
            dept = makeDeptResult({'CH'}, [30.0]);
            out = nmr.processing.editHsqcWithDept(d, dept);
            testCase.verifyEqual(out.correlations(1).ppm_f2,    3.5);
            testCase.verifyEqual(out.correlations(1).ppm_f1,    30.0);
            testCase.verifyEqual(out.correlations(1).type,      'HSQC');
            testCase.verifyEqual(out.correlations(1).semantic_tag, 'H-C');
        end

        %% --- Non-HSQC preservation (TEST-A1) ---

        function testNonHsqcCorrelationsUntouched(testCase)
            % COSY correlation with a pre-existing multiplicity must not be
            % overwritten. The HSQC entry must still get the correct multiplicity.
            % Use explicit field-by-field construction to guarantee consistent
            % field sets in the struct array (avoids horzcat auto-fill issues).
            d = makeNmrData();
            c(1).ppm_f2       = 3.5;     c(1).ppm_f1       = 30.0;
            c(1).intensity    = 0.8;     c(1).type         = 'HSQC';
            c(1).semantic_tag = 'H-C';   c(1).confidence   = 0.8;
            c(1).multiplicity = '';
            c(2).ppm_f2       = 2.5;     c(2).ppm_f1       = 2.5;
            c(2).intensity    = 0.5;     c(2).type         = 'COSY';
            c(2).semantic_tag = 'H-H';   c(2).confidence   = 0.7;
            c(2).multiplicity = 'existing';
            d.correlations = c;

            dept = makeDeptResult({'CH'}, [30.0]);
            out  = nmr.processing.editHsqcWithDept(d, dept);

            % HSQC must be matched and assigned
            testCase.verifyEqual(out.correlations(1).multiplicity, 'CH');
            % COSY multiplicity must remain unchanged ('existing')
            testCase.verifyEqual(out.correlations(2).multiplicity, 'existing');
            % COSY type must be preserved
            testCase.verifyEqual(out.correlations(2).type, 'COSY');
        end

    end
end

%% ====================================================================
%  Local helpers
%% ====================================================================

function d = makeNmrData()
    d.raw.fid   = zeros(64, 1);
    d.raw.dim   = 1;
    d.raw.time  = (0:63)' / 4000;
    d.spec.data = zeros(64, 1);
    d.spec.ppm  = linspace(10, 0, 64)';
    d.spec.hz   = linspace(4000, 0, 64)';
    d.params.bf      = 400.0;
    d.params.sw_hz   = 4000.0;
    d.params.npts    = 64;
    d.params.nucleus = '1H';
    d.params.ref_ppm = 0;
    d.proc.isFT     = true;
    d.proc.isPhased = false;
    d.proc.ph0      = 0;
    d.proc.ph1      = 0;
    d.proc.history  = struct([]);
    d.info.vendor      = 'Test';
    d.info.source_path = '';
    d.info.orig_header = struct();
end

function corrArr = makeCorrelations(ppmH_arr, ppmC_arr)
% Build a correlations struct array for HSQC peaks.
    n = numel(ppmH_arr);
    corrArr(n) = struct('ppm_f2', 0, 'ppm_f1', 0, 'intensity', 0, ...
        'type', 'HSQC', 'semantic_tag', 'H-C', 'confidence', 0.8);
    for k = 1:n
        corrArr(k).ppm_f2      = ppmH_arr(k);
        corrArr(k).ppm_f1      = ppmC_arr(k);
        corrArr(k).intensity   = 0.8;
        corrArr(k).type        = 'HSQC';
        corrArr(k).semantic_tag = 'H-C';
        corrArr(k).confidence  = 0.8;
    end
end

function d = makeDeptResult(mults, ppms)
% Build a deptResult struct array (compatible with classifyDeptMultiplicity output).
    n = numel(ppms);
    d(n) = struct('ppm', 0, 'multiplicity', '', ...
        'intensity_45', 0, 'intensity_90', 0, 'intensity_135', 0);
    for k = 1:n
        d(k).ppm            = ppms(k);
        d(k).multiplicity   = mults{k};
        d(k).intensity_45   = 0.8;
        d(k).intensity_90   = 0.8;
        d(k).intensity_135  = 0.8;
    end
end
