classdef TestAttachRelax < matlab.unittest.TestCase
% TestAttachRelax — Unit tests for nmr.relax.attachRelax (ADR-020)
%
% 実行方法:
%   addpath(genpath('src'));
%   results = runtests('tests/unit/TestAttachRelax.m');
%   disp(results);

    methods (TestClassSetup)
        function setupPaths(~) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
        end
    end

    % =========================================================================
    % 基本格納テスト
    % =========================================================================
    methods (Test)

        function testAttachFirst_T1IR(tc)
            d = tc.makeMinimalNmrData();
            r = tc.makeFakeRelaxResult('T1_IR');
            d = nmr.relax.attachRelax(d, r);
            tc.verifyTrue(isfield(d, 'relax'));
            tc.verifyEqual(numel(d.relax), 1);
            tc.verifyEqual(d.relax(1).experiment, 'T1_IR');
        end

        function testAttachFirst_T1SR(tc)
            d = tc.makeMinimalNmrData();
            r = tc.makeFakeRelaxResult('T1_SR');
            d = nmr.relax.attachRelax(d, r);
            tc.verifyEqual(d.relax(1).experiment, 'T1_SR');
        end

        function testAttachFirst_T2CPMG(tc)
            d = tc.makeMinimalNmrData();
            r = tc.makeFakeRelaxResult('T2_CPMG');
            d = nmr.relax.attachRelax(d, r);
            tc.verifyEqual(d.relax(1).experiment, 'T2_CPMG');
        end

        function testAllExperimentTypes(tc)
            types = {'T1_IR', 'T1_SR', 'T2_CPMG'};
            for i = 1 : numel(types)
                d = tc.makeMinimalNmrData();
                r = tc.makeFakeRelaxResult(types{i});
                d = nmr.relax.attachRelax(d, r);
                tc.verifyEqual(d.relax(1).experiment, types{i});
            end
        end

    end

    % =========================================================================
    % struct array への追加テスト
    % =========================================================================
    methods (Test)

        function testAppendSecondResult(tc)
            d = tc.makeMinimalNmrData();
            r1 = tc.makeFakeRelaxResult('T1_IR');
            r2 = tc.makeFakeRelaxResult('T2_CPMG');
            d = nmr.relax.attachRelax(d, r1);
            d = nmr.relax.attachRelax(d, r2);
            tc.verifyEqual(numel(d.relax), 2);
            tc.verifyEqual(d.relax(1).experiment, 'T1_IR');
            tc.verifyEqual(d.relax(2).experiment, 'T2_CPMG');
        end

        function testAppendThreeResults(tc)
            d = tc.makeMinimalNmrData();
            types = {'T1_IR', 'T1_SR', 'T2_CPMG'};
            for i = 1 : numel(types)
                d = nmr.relax.attachRelax(d, tc.makeFakeRelaxResult(types{i}));
            end
            tc.verifyEqual(numel(d.relax), 3);
            for i = 1 : numel(types)
                tc.verifyEqual(d.relax(i).experiment, types{i});
            end
        end

        function testAppendPreservesFirstElement(tc)
            d = tc.makeMinimalNmrData();
            r1 = tc.makeFakeRelaxResult('T1_IR');
            r1.fits(1).T_value = 0.8;
            r2 = tc.makeFakeRelaxResult('T2_CPMG');
            r2.fits(1).T_value = 0.15;
            d = nmr.relax.attachRelax(d, r1);
            d = nmr.relax.attachRelax(d, r2);
            tc.verifyEqual(d.relax(1).fits(1).T_value, 0.8, 'AbsTol', 1e-12);
            tc.verifyEqual(d.relax(2).fits(1).T_value, 0.15, 'AbsTol', 1e-12);
        end

    end

    % =========================================================================
    % データ保持テスト
    % =========================================================================
    methods (Test)

        function testFitsPreserved(tc)
            d = tc.makeMinimalNmrData();
            r = tc.makeFakeRelaxResult('T2_CPMG');
            r.fits(1).T_value = 0.3;
            d = nmr.relax.attachRelax(d, r);
            tc.verifyEqual(d.relax(1).fits(1).T_value, 0.3, 'AbsTol', 1e-12);
        end

        function testDelaysPreserved(tc)
            d = tc.makeMinimalNmrData();
            r = tc.makeFakeRelaxResult('T1_SR');
            r.delays = [0.1; 0.3; 1.0; 3.0];
            d = nmr.relax.attachRelax(d, r);
            tc.verifyEqual(d.relax(1).delays, [0.1; 0.3; 1.0; 3.0]);
        end

        function testNRegionsPreserved(tc)
            d = tc.makeMinimalNmrData();
            r = tc.makeFakeRelaxResult('T1_IR');
            r.nRegions = 3;
            d = nmr.relax.attachRelax(d, r);
            tc.verifyEqual(d.relax(1).nRegions, 3);
        end

        function testTimestampPreserved(tc)
            d = tc.makeMinimalNmrData();
            r = tc.makeFakeRelaxResult('T1_IR');
            r.timestamp = '2026-03-26 12:00:00';
            d = nmr.relax.attachRelax(d, r);
            tc.verifyEqual(d.relax(1).timestamp, '2026-03-26 12:00:00');
        end

        function testConvergedFlagPreserved(tc)
            d = tc.makeMinimalNmrData();
            r = tc.makeFakeRelaxResult('T2_CPMG');
            r.fits(1).converged = true;
            d = nmr.relax.attachRelax(d, r);
            tc.verifyTrue(d.relax(1).fits(1).converged);
        end

        function testRSquaredPreserved(tc)
            d = tc.makeMinimalNmrData();
            r = tc.makeFakeRelaxResult('T1_IR');
            r.fits(1).r_squared = 0.9987;
            d = nmr.relax.attachRelax(d, r);
            tc.verifyEqual(d.relax(1).fits(1).r_squared, 0.9987, 'AbsTol', 1e-12);
        end

        function testConfidenceIntervalPreserved(tc)
            d = tc.makeMinimalNmrData();
            r = tc.makeFakeRelaxResult('T1_IR');
            r.fits(1).T_ci = [1.05, 1.35];
            d = nmr.relax.attachRelax(d, r);
            tc.verifyEqual(d.relax(1).fits(1).T_ci, [1.05, 1.35], 'AbsTol', 1e-12);
        end

    end

    % =========================================================================
    % 非破壊テスト
    % =========================================================================
    methods (Test)

        function testDoesNotModifyParams(tc)
            d = tc.makeMinimalNmrData();
            origBf = d.params.bf;
            r = tc.makeFakeRelaxResult('T1_IR');
            d = nmr.relax.attachRelax(d, r);
            tc.verifyEqual(d.params.bf, origBf);
        end

        function testDoesNotModifyProc(tc)
            d = tc.makeMinimalNmrData();
            r = tc.makeFakeRelaxResult('T1_IR');
            d = nmr.relax.attachRelax(d, r);
            tc.verifyFalse(d.proc.isFT);
        end

        function testDoesNotModifyRawFid(tc)
            d = tc.makeMinimalNmrData();
            origFid = d.raw.fid;
            r = tc.makeFakeRelaxResult('T2_CPMG');
            d = nmr.relax.attachRelax(d, r);
            tc.verifyEqual(d.raw.fid, origFid);
        end

    end

    % =========================================================================
    % エラーテスト
    % =========================================================================
    methods (Test)

        function testError_invalidNmrData_char(tc)
            r = tc.makeFakeRelaxResult('T1_IR');
            tc.verifyError(@() nmr.relax.attachRelax('notStruct', r), ...
                           'nmr:relax:attachRelax:invalidInput');
        end

        function testError_invalidNmrData_numeric(tc)
            r = tc.makeFakeRelaxResult('T1_IR');
            tc.verifyError(@() nmr.relax.attachRelax(42, r), ...
                           'nmr:relax:attachRelax:invalidInput');
        end

        function testError_invalidResult_notStruct(tc)
            d = tc.makeMinimalNmrData();
            tc.verifyError(@() nmr.relax.attachRelax(d, 'notStruct'), ...
                           'nmr:relax:attachRelax:invalidResult');
        end

        function testError_invalidResult_numeric(tc)
            d = tc.makeMinimalNmrData();
            tc.verifyError(@() nmr.relax.attachRelax(d, [1, 2, 3]), ...
                           'nmr:relax:attachRelax:invalidResult');
        end

        function testError_missingExperiment(tc)
            d = tc.makeMinimalNmrData();
            r = struct('delays', [0.1; 0.3], 'fits', struct('T_value', 1.0));
            tc.verifyError(@() nmr.relax.attachRelax(d, r), ...
                           'nmr:relax:attachRelax:missingField');
        end

        function testError_missingDelays(tc)
            d = tc.makeMinimalNmrData();
            r = struct('experiment', 'T1_IR', 'fits', struct('T_value', 1.0));
            tc.verifyError(@() nmr.relax.attachRelax(d, r), ...
                           'nmr:relax:attachRelax:missingField');
        end

        function testError_missingFits(tc)
            d = tc.makeMinimalNmrData();
            r = struct('experiment', 'T1_IR', 'delays', [0.1; 0.3]);
            tc.verifyError(@() nmr.relax.attachRelax(d, r), ...
                           'nmr:relax:attachRelax:missingField');
        end

    end

    % =========================================================================
    % ヘルパー
    % =========================================================================
    methods (Access = private)

        function d = makeMinimalNmrData(~)
            d.raw.fid          = complex(randn(64, 1), randn(64, 1));
            d.raw.dim          = 1;
            d.raw.time         = linspace(0, 1, 64)';
            d.params.bf        = 400.13;
            d.params.sw_hz     = 8000;
            d.params.npts      = 64;
            d.params.nucleus   = '1H';
            d.params.ref_ppm   = 0;
            d.proc.isFT        = false;
            d.proc.isPhased    = false;
            d.info.vendor      = 'Varian';
            d.info.source_path = '/test/path.fid';
        end

        function r = makeFakeRelaxResult(~, experiment)
            r.experiment = experiment;
            r.delays     = [0.01; 0.1; 0.5; 1.0; 2.0];
            r.nRegions   = 1;
            r.nPoints    = 5;
            r.model      = sprintf('%s model', experiment);
            r.fitOptions = struct('MaxIter', 1000, 'TolFun', 1e-9);
            r.timestamp  = datestr(now, 'yyyy-mm-dd HH:MM:SS');  %#ok<TNOW1,DATST>
            fit.T_value         = 1.0;
            fit.T_ci            = [0.9, 1.1];
            fit.M0              = 100.0;
            fit.M0_ci           = [90.0, 110.0];
            fit.c               = 2.0;
            fit.c_ci            = [1.8, 2.2];
            fit.intensities_obs = [-100, 0, 60, 80, 90];
            fit.intensities_fit = [-98,  2, 58, 81, 91];
            fit.residuals       = fit.intensities_obs - fit.intensities_fit;
            fit.r_squared       = 0.999;
            fit.rmse            = 1.5;
            fit.converged       = true;
            r.fits = fit;
        end

    end

end
