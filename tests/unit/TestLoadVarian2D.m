classdef TestLoadVarian2D < matlab.unittest.TestCase
% TestLoadVarian2D - Unit tests for nmr.io.loadVarian with 2D FID data

    properties
        SynthDir  string
        SynthPath string
    end

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
            addpath(fullfile(root, 'tests', 'util'));
        end

        function createSyntheticData(testCase)
            testCase.SynthDir = string(tempname);
            mkdir(testCase.SynthDir);
            testCase.addTeardown(@() rmdir(testCase.SynthDir, 's'));

            % States mode (phaseMode=2), homonuclear 1H/1H COSY-like
            testCase.SynthPath = generateSyntheticVarian2D( ...
                testCase.SynthDir,   ...
                sfrq=600.0,           ...
                sw=6000.0,            ...
                npF2=128,             ...
                sw1=6000.0,           ...
                ni=16,                ...
                frequencies=[300, 200], ...
                amplitudes=[1.0],     ...
                T2=[0.1],             ...
                T1=[0.05],            ...
                phaseMode=2);         % States
        end
    end

    %% --- Structure checks ---
    methods (Test)
        function testStructureCreated(testCase)
            d = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyClass(d, 'struct');
        end

        function testDimIs2(testCase)
            d = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyEqual(d.raw.dim, 2, ...
                'raw.dim should be 2 for 2D data');
        end

        function testFidIs2DMatrix(testCase)
            d = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyEqual(ndims(d.raw.fid), 2);
            [nF2, nF1] = size(d.raw.fid);
            testCase.verifyGreaterThan(nF2, 0);
            testCase.verifyGreaterThan(nF1, 0);
        end

        function testFidIsComplex(testCase)
            d = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyTrue(~isreal(d.raw.fid));
        end

        function testRequiredParamFields(testCase)
            d = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyTrue(isfield(d.params, 'bf'));
            testCase.verifyTrue(isfield(d.params, 'sw_hz'));
            testCase.verifyTrue(isfield(d.params, 'npts'));
            testCase.verifyTrue(isfield(d.params, 'nucleus'));
            testCase.verifyTrue(isfield(d.params, 'ref_ppm'));
        end

        function testF1FieldsPresent(testCase)
            d = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyTrue(isfield(d.params, 'bf_f1'), ...
                'params.bf_f1 must exist for 2D data');
            testCase.verifyTrue(isfield(d.params, 'sw_hz_f1'));
            testCase.verifyTrue(isfield(d.params, 'ni_f1'));
            testCase.verifyTrue(isfield(d.params, 'fnmode_f1'));
            testCase.verifyTrue(isfield(d.params, 'nucleus_f1'));
            testCase.verifyTrue(isfield(d.params, 'ref_ppm_f1'));
        end

        function testFnModeIsStates(testCase)
            d = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyEqual(d.params.fnmode_f1, 'States', ...
                'phaseMode=2 should give fnmode_f1=States');
        end

        function testParamValueBF(testCase)
            d = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyEqual(d.params.bf, 600.0, 'AbsTol', 0.01);
        end

        function testParamValueSW(testCase)
            d = nmr.io.loadVarian(testCase.SynthPath);
            % sw_hz: procpar の sw フィールドを %.10g テキスト→float 変換。
            % 合成値は完全一致のはずだが、Varian procpar の有効桁数差を考慮して ±1 Hz を許容。
            testCase.verifyEqual(d.params.sw_hz, 6000.0, 'AbsTol', 1.0);
        end

        function testF1ParamValues(testCase)
            % isfield テストに対応する具体値テスト (M5.5 isfield 昇格)
            d = nmr.io.loadVarian(testCase.SynthPath);
            % bf_f1: ホモ核 COSY なので F2 と同じ sfrq (600.0 MHz)
            testCase.verifyEqual(d.params.bf_f1, 600.0, 'AbsTol', 0.01, ...
                'bf_f1 は F2 と同じ基本周波数 (600.0 MHz)');
            % sw_hz_f1: sw1=6000.0 Hz。procpar テキスト変換で ±1 Hz を許容
            testCase.verifyEqual(d.params.sw_hz_f1, 6000.0, 'AbsTol', 1.0, ...
                'sw_hz_f1 は sw1=6000.0 Hz から変換される');
            % npts_f1: States モード(phaseMode=2)では nblocks = ni*2 = 32 を格納する
            % (loadVarian: npts_f1 = nblocks, hypercomplex ペア込みの FID 行列列数)
            % ni_f1 フィールドが実インクリメント数 16 を保持する
            testCase.verifyEqual(d.params.npts_f1, 32, ...
                'States モード: npts_f1 = nblocks = ni*2 = 32');
            testCase.verifyEqual(d.params.ni_f1,  16, ...
                'ni_f1 は固有インクリメント数 = 16');
            % nucleus_f1: ホモ核 COSY → F2 と同じ '1H'
            testCase.verifyEqual(d.params.nucleus_f1, '1H', ...
                'ホモ核 COSY なので nucleus_f1 は 1H');
        end

        function testTimeAxesPresent(testCase)
            d = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyTrue(isfield(d.raw, 'time'));
            testCase.verifyTrue(isfield(d.raw, 'time2'));
            testCase.verifyGreaterThan(numel(d.raw.time), 0);
            testCase.verifyGreaterThan(numel(d.raw.time2), 0);
        end

        function testInfoVendorIsVarian(testCase)
            d = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyEqual(d.info.vendor, 'Varian');
        end

        function testProcFlagsInitialized(testCase)
            d = nmr.io.loadVarian(testCase.SynthPath);
            testCase.verifyFalse(d.proc.isFT);
        end
    end

    %% --- QF mode variant ---
    methods (Test)
        function testQFMode(testCase)
            tmpDir = string(tempname);
            mkdir(tmpDir);
            testCase.addTeardown(@() rmdir(tmpDir, 's'));

            p = generateSyntheticVarian2D(tmpDir, ...
                npF2=64, ni=8, phaseMode=1);   % QF
            d = nmr.io.loadVarian(p);
            testCase.verifyEqual(d.raw.dim, 2);
            testCase.verifyEqual(d.params.fnmode_f1, 'QF');
        end
    end
end
