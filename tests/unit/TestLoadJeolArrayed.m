classdef TestLoadJeolArrayed < matlab.unittest.TestCase
% TestLoadJeolArrayed - Tests for JEOL arrayed JDF loading (J-03)
%
% MRRC-J-003 (Bruker_Tir-1.jdf): old-format T1 Inversion Recovery JDF.
% All tests call assumeTrue(isfile(...)) so they are skipped gracefully
% when the real data file is absent (CI environments).

    properties (Constant)
        ArrayedPath = fullfile(fileparts(fileparts(fileparts(mfilename('fullpath')))), ...
            'data', 'external', 'MRRC_JEOL', '2D', 'Bruker_Tir-1.jdf')
    end

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
        end
    end

    methods (Test)
        function testArrayedJdfLoadsWithoutError(testCase)
            testCase.assumeTrue(isfile(testCase.ArrayedPath), ...
                'MRRC-J-003 not found; skipping (real-data test)');
            d = nmr.io.loadJeol(testCase.ArrayedPath);
            testCase.verifyClass(d, 'struct');
        end

        function testArrayedJdfDimIs1(testCase)
            testCase.assumeTrue(isfile(testCase.ArrayedPath), ...
                'MRRC-J-003 not found; skipping');
            d = nmr.io.loadJeol(testCase.ArrayedPath);
            testCase.verifyEqual(d.raw.dim, 1, 'Arrayed JDF must have dim=1');
        end

        function testArrayedJdfFidIsMatrix(testCase)
            % raw.fid must be (nF2 x nF1) complex matrix, nF1 > 1
            testCase.assumeTrue(isfile(testCase.ArrayedPath), ...
                'MRRC-J-003 not found; skipping');
            d = nmr.io.loadJeol(testCase.ArrayedPath);
            [nF2, nF1] = size(d.raw.fid);
            testCase.verifyGreaterThan(nF1, 1, 'Arrayed fid must have >1 columns (FIDs)');
            testCase.verifyGreaterThan(nF2, 1, 'Arrayed fid must have >1 rows');
            testCase.verifyTrue(~isreal(d.raw.fid), 'Arrayed fid must be complex');
        end

        function testArrayedJdfNblocksMatchesFidCols(testCase)
            % raw.nblocks must equal number of columns in raw.fid
            testCase.assumeTrue(isfile(testCase.ArrayedPath), ...
                'MRRC-J-003 not found; skipping');
            d = nmr.io.loadJeol(testCase.ArrayedPath);
            testCase.verifyEqual(d.raw.nblocks, size(d.raw.fid, 2), ...
                'raw.nblocks must equal number of FID columns');
        end

        function testArrayedJdfBfReasonable(testCase)
            % BF must be in [100, 1200] MHz for a realistic NMR instrument.
            testCase.assumeTrue(isfile(testCase.ArrayedPath), ...
                'MRRC-J-003 not found; skipping');
            d = nmr.io.loadJeol(testCase.ArrayedPath);
            testCase.verifyGreaterThan(d.params.bf, 100, 'BF > 100 MHz expected');
            testCase.verifyLessThan(d.params.bf, 1200, 'BF < 1200 MHz expected');
        end

        function testArrayedJdfSwReasonable(testCase)
            % SW for 1H T1 IR must be in [500, 50000] Hz.
            testCase.assumeTrue(isfile(testCase.ArrayedPath), ...
                'MRRC-J-003 not found; skipping');
            d = nmr.io.loadJeol(testCase.ArrayedPath);
            testCase.verifyGreaterThan(d.params.sw_hz, 500, 'SW > 500 Hz expected');
            testCase.verifyLessThan(d.params.sw_hz, 50000, 'SW < 50000 Hz expected');
        end

        function testArrayedJdfNucleusIs1H(testCase)
            testCase.assumeTrue(isfile(testCase.ArrayedPath), ...
                'MRRC-J-003 not found; skipping');
            d = nmr.io.loadJeol(testCase.ArrayedPath);
            testCase.verifyEqual(d.params.nucleus, '1H', ...
                'Expected 1H nucleus for T1 IR proton experiment');
        end

        function testArrayedJdfVendorIsJeol(testCase)
            testCase.assumeTrue(isfile(testCase.ArrayedPath), ...
                'MRRC-J-003 not found; skipping');
            d = nmr.io.loadJeol(testCase.ArrayedPath);
            testCase.verifyEqual(d.info.vendor, 'JEOL');
        end

        function testArrayedJdfIsFtFalse(testCase)
            testCase.assumeTrue(isfile(testCase.ArrayedPath), ...
                'MRRC-J-003 not found; skipping');
            d = nmr.io.loadJeol(testCase.ArrayedPath);
            testCase.verifyFalse(d.proc.isFT, 'isFT must be false (raw FID)');
        end

        function testArrayedJdfNptsMatchesFidRows(testCase)
            % params.npts must equal number of rows in raw.fid (F2 points)
            testCase.assumeTrue(isfile(testCase.ArrayedPath), ...
                'MRRC-J-003 not found; skipping');
            d = nmr.io.loadJeol(testCase.ArrayedPath);
            testCase.verifyEqual(d.params.npts, size(d.raw.fid, 1), ...
                'params.npts must equal number of FID rows');
        end

        function testArrayedJdfRawTimeIsColumn(testCase)
            % raw.time must be a column vector with length == nF2 (FID rows)
            % buildJeolArrayed sets raw.time = (0:nF2-1)' / sw_hz
            testCase.assumeTrue(isfile(testCase.ArrayedPath), ...
                'MRRC-J-003 not found; skipping');
            d = nmr.io.loadJeol(testCase.ArrayedPath);
            testCase.verifyTrue(iscolumn(d.raw.time), ...
                'raw.time must be a column vector');
            testCase.verifyEqual(numel(d.raw.time), size(d.raw.fid, 1), ...
                'raw.time length must equal number of FID rows (nF2)');
            testCase.verifyEqual(d.raw.time(1), 0.0, 'AbsTol', 1e-12, ...
                'raw.time(1) must be 0 s');
        end

        function testArrayedJdfParamsNblocksConsistency(testCase)
            % buildJeolArrayed sets both raw.nblocks and params.nblocks to nF1.
            % Both must equal the number of columns in raw.fid.
            testCase.assumeTrue(isfile(testCase.ArrayedPath), ...
                'MRRC-J-003 not found; skipping');
            d = nmr.io.loadJeol(testCase.ArrayedPath);
            testCase.verifyEqual(d.params.nblocks, d.raw.nblocks, ...
                'params.nblocks must equal raw.nblocks');
            testCase.verifyEqual(d.params.nblocks, size(d.raw.fid, 2), ...
                'params.nblocks must equal number of FID columns (nF1)');
        end

        % ------------------------------------------------------------------
        %  DOSY-D4: Gradient parameter extraction tests
        % ------------------------------------------------------------------

        function testT1irHasNoRawGrad(testCase)
            % T1 inversion recovery arrayed data must NOT have raw.grad set,
            % since no companion gradient table file is present and no
            % GRAD_AMP block exists in the T1 IR JDF header.
            testCase.assumeTrue(isfile(testCase.ArrayedPath), ...
                'MRRC-J-003 not found; skipping (DOSY-D4 real-data test)');
            d = nmr.io.loadJeol(testCase.ArrayedPath);
            testCase.verifyFalse(isfield(d.raw, 'grad'), ...
                'T1 IR arrayed JDF must not set raw.grad (no gradient experiment)');
        end

        function testT1irHasNoDosyDeltaParams(testCase)
            % T1 IR data must not set dosy_delta or dosy_Delta.
            testCase.assumeTrue(isfile(testCase.ArrayedPath), ...
                'MRRC-J-003 not found; skipping (DOSY-D4 real-data test)');
            d = nmr.io.loadJeol(testCase.ArrayedPath);
            testCase.verifyFalse(isfield(d.params, 'dosy_delta'), ...
                'T1 IR must not set params.dosy_delta');
            testCase.verifyFalse(isfield(d.params, 'dosy_Delta'), ...
                'T1 IR must not set params.dosy_Delta');
        end

        function testDosyCompanionFileActivatesGradient(testCase)
            % When a companion gradient_table.txt is present in the JDF
            % directory, attachJeolDosyParams must populate raw.grad (T/m).
            % Strategy: copy T1 IR JDF to a temp dir, create companion file,
            % load, and verify raw.grad is set.
            testCase.assumeTrue(isfile(testCase.ArrayedPath), ...
                'MRRC-J-003 not found; skipping (DOSY-D4 companion-file test)');

            % Prepare temp directory
            tmpDir = fullfile(tempdir, sprintf('jeol_dosy_test_%d', randi(1e6)));
            mkdir(tmpDir);
            cleanTmp = onCleanup(@() rmdir(tmpDir, 's'));

            % Copy JDF to temp dir
            [~, nm, ex] = fileparts(testCase.ArrayedPath);
            tmpJdf = fullfile(tmpDir, [nm ex]);
            copyfile(testCase.ArrayedPath, tmpJdf);

            % Create companion gradient_table.txt with 8 synthetic values (G/cm)
            nblocks = 8;  % X_POINTS=7 -> 8 FIDs in MRRC-J-003
            gradVals = linspace(2.0, 50.0, nblocks);
            fid = fopen(fullfile(tmpDir, 'gradient_table.txt'), 'w');
            fprintf(fid, '# synthetic gradient table for DOSY-D4 test\n');
            for k = 1:nblocks
                fprintf(fid, '%.4f\n', gradVals(k));
            end
            fclose(fid);

            % Load from temp dir
            d = nmr.io.loadJeol(tmpJdf);

            % raw.grad must be set
            testCase.verifyTrue(isfield(d.raw, 'grad'), ...
                'raw.grad must be set when companion gradient_table.txt is present');
            testCase.verifyGreaterThan(numel(d.raw.grad), 0, ...
                'raw.grad must be non-empty');
        end

        function testDosyCompanionGradValuesAreInTperM(testCase)
            % Gradient values in companion file are G/cm; raw.grad must be T/m.
            % 1 G/cm = 0.01 T/m. Verify the conversion factor.
            testCase.assumeTrue(isfile(testCase.ArrayedPath), ...
                'MRRC-J-003 not found; skipping (DOSY-D4 companion-file test)');

            tmpDir = fullfile(tempdir, sprintf('jeol_dosy_tm_%d', randi(1e6)));
            mkdir(tmpDir);
            cleanTmp = onCleanup(@() rmdir(tmpDir, 's'));

            [~, nm, ex] = fileparts(testCase.ArrayedPath);
            tmpJdf = fullfile(tmpDir, [nm ex]);
            copyfile(testCase.ArrayedPath, tmpJdf);

            % One gradient value: exactly 100 G/cm -> 1 T/m
            fid = fopen(fullfile(tmpDir, 'gradient_table.txt'), 'w');
            for k = 1:8   % 8 FIDs in MRRC-J-003
                fprintf(fid, '%.1f\n', 100.0);
            end
            fclose(fid);

            d = nmr.io.loadJeol(tmpJdf);
            testCase.assumeTrue(isfield(d.raw, 'grad'), ...
                'raw.grad not set (companion file not detected)');
            testCase.verifyEqual(d.raw.grad(1), 1.0, 'AbsTol', 1e-9, ...
                '100 G/cm must convert to 1.0 T/m');
        end

        function testDosyCompanionGradCountHint(testCase)
            % When companion file grad count differs from nF1_arr, loading
            % must still succeed (no error), and raw.grad is trimmed to
            % min(nGrad, nF1_arr).
            testCase.assumeTrue(isfile(testCase.ArrayedPath), ...
                'MRRC-J-003 not found; skipping (DOSY-D4 companion-file test)');

            tmpDir = fullfile(tempdir, sprintf('jeol_dosy_cnt_%d', randi(1e6)));
            mkdir(tmpDir);
            cleanTmp = onCleanup(@() rmdir(tmpDir, 's'));

            [~, nm, ex] = fileparts(testCase.ArrayedPath);
            tmpJdf = fullfile(tmpDir, [nm ex]);
            copyfile(testCase.ArrayedPath, tmpJdf);

            % Write 10 gradient values (more than 8 FIDs in MRRC-J-003)
            fid = fopen(fullfile(tmpDir, 'gradient_table.txt'), 'w');
            for k = 1:10
                fprintf(fid, '%.2f\n', k * 5.0);
            end
            fclose(fid);

            testCase.verifyWarningFree(@() nmr.io.loadJeol(tmpJdf));
        end
    end
end
