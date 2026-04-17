classdef TestPrintMeta < matlab.unittest.TestCase
% TestPrintMeta - Unit tests for nmr.util.printMeta
%
% printMeta はコンソール出力専用のため、evalc() でキャプチャして
% 期待文字列が含まれることを検証する。
% エラーなく実行できることが主目的。

    properties (Constant)
        ROOT = fileparts(fileparts(fileparts(mfilename('fullpath'))))
    end

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            addpath(genpath(fullfile(TestPrintMeta.ROOT, 'src')));
            addpath(fullfile(TestPrintMeta.ROOT, 'tests', 'util'));
        end
    end

    % ------------------------------------------------------------------
    % ヘルパー
    % ------------------------------------------------------------------
    methods (Access = private, Static)
        function d = make1D(varargin)
        % 最小限の 1D nmrData を返す (TestHelpers ベース)
            d = TestHelpers.makeSyntheticSpectrum(varargin{:});
        end

        function d = make2D()
        % 最小限の 2D nmrData を返す
            d = TestHelpers.makeSyntheticSpectrum();
            d.raw.dim          = 2;
            d.params.nucleus_f1 = '13C';
            d.params.bf_f1      = 100.6;
            d.params.sw_hz_f1   = 20000;
            d.params.npts_f1    = 512;
        end
    end

    % ------------------------------------------------------------------
    % 正常系: 出力に期待フィールドが存在する
    % ------------------------------------------------------------------
    methods (Test)
        function testRunsWithoutError(testCase)
        % 最小限の 1D データで例外なく完走すること
            d = TestPrintMeta.make1D();
            testCase.verifyWarningFree(@() nmr.util.printMeta(d));
        end

        function testOutputContainsVendor(testCase)
            d = TestPrintMeta.make1D();
            out = evalc('nmr.util.printMeta(d)');
            testCase.verifyTrue(contains(out, 'Vendor'), ...
                '"Vendor" が出力に含まれること');
            testCase.verifyTrue(contains(out, 'Synthetic'), ...
                'ベンダー名 "Synthetic" が出力に含まれること');
        end

        function testOutputContainsDimension(testCase)
            d = TestPrintMeta.make1D();
            out = evalc('nmr.util.printMeta(d)');
            testCase.verifyTrue(contains(out, '1D'), ...
                '"1D" が出力に含まれること');
        end

        function testOutputContainsNucleus(testCase)
            d = TestPrintMeta.make1D('nucleus', '13C');
            out = evalc('nmr.util.printMeta(d)');
            testCase.verifyTrue(contains(out, '13C'), ...
                '核種 "13C" が出力に含まれること');
        end

        function testOutputContainsBF(testCase)
            d = TestPrintMeta.make1D('bf', 600);
            out = evalc('nmr.util.printMeta(d)');
            testCase.verifyTrue(contains(out, '600'), ...
                'BF 600 MHz が出力に含まれること');
        end

        function testOutputContainsSW(testCase)
            d = TestPrintMeta.make1D('sw', 5000);
            out = evalc('nmr.util.printMeta(d)');
            testCase.verifyTrue(contains(out, '5000'), ...
                'SW 5000 Hz が出力に含まれること');
        end

        function testSWShowsPpm(testCase)
        % SW は Hz と ppm の両方が表示されること
            d = TestPrintMeta.make1D('bf', 400, 'sw', 4000);
            out = evalc('nmr.util.printMeta(d)');
            % 4000 Hz / 400 MHz = 10.00 ppm
            testCase.verifyTrue(contains(out, '10.00'), ...
                'SW の ppm 換算値 (10.00) が出力に含まれること');
        end

        function testOutputContainsNpts(testCase)
            d = TestPrintMeta.make1D('N', 2048);
            out = evalc('nmr.util.printMeta(d)');
            testCase.verifyTrue(contains(out, '2048'), ...
                'Npts 2048 が出力に含まれること');
        end

        function testOutputContainsFTStatus(testCase)
        % isFT=false のとき FT 行に "no" が出力されること
            d = TestPrintMeta.make1D();   % doFFT=false
            out = evalc('nmr.util.printMeta(d)');
            testCase.verifyTrue(contains(out, 'FT'), ...
                '"FT" ラベルが出力に含まれること');
            % FT 行のみを行レベルで確認
            testCase.verifyTrue(~isempty(regexp(out, 'FT\s*:\s*no', 'once')), ...
                'isFT=false のとき FT 行の値が "no" であること');
        end

        function testOutputFTYesAfterFFT(testCase)
        % isFT=true のとき FT 行に "yes" が出力されること
            d = TestPrintMeta.make1D('doFFT', true);
            out = evalc('nmr.util.printMeta(d)');
            % FT 行のみを行レベルで確認（他フィールドの偶発的 "yes" と区別）
            testCase.verifyTrue(~isempty(regexp(out, 'FT\s*:\s*yes', 'once')), ...
                'FT=true のとき FT 行の値が "yes" であること');
        end

        function testOutputPhasedYesDisplayed(testCase)
        % proc.isPhased=true のとき Phased 行に "yes" が出力されること
            d = TestPrintMeta.make1D('doFFT', true);
            d.proc.isPhased = true;
            out = evalc('nmr.util.printMeta(d)');
            testCase.verifyTrue(~isempty(regexp(out, 'Phased\s*:\s*yes', 'once')), ...
                'isPhased=true のとき Phased 行の値が "yes" であること');
        end

        function testOutputPhasedNoDisplayed(testCase)
        % proc.isPhased=false のとき Phased 行に "no" が出力されること
            d = TestPrintMeta.make1D();
            out = evalc('nmr.util.printMeta(d)');
            testCase.verifyTrue(~isempty(regexp(out, 'Phased\s*:\s*no', 'once')), ...
                'isPhased=false のとき Phased 行の値が "no" であること');
        end

        function testSolventDisplayed(testCase)
        % params.solvent が設定されている場合に表示されること
            d = TestPrintMeta.make1D();
            d.params.solvent = 'CDCl3';
            out = evalc('nmr.util.printMeta(d)');
            testCase.verifyTrue(contains(out, 'Solvent'), ...
                '"Solvent" ラベルが出力に含まれること');
            testCase.verifyTrue(contains(out, 'CDCl3'), ...
                '"CDCl3" が出力に含まれること');
        end

        function testSolventNotDisplayedWhenMissing(testCase)
        % params.solvent が未設定の場合は Solvent 行が出力されないこと
            d = TestPrintMeta.make1D();
            % rmfield で明示的に存在しないことを保証
            if isfield(d.params, 'solvent')
                d.params = rmfield(d.params, 'solvent');
            end
            out = evalc('nmr.util.printMeta(d)');
            testCase.verifyFalse(contains(out, 'Solvent'), ...
                'solvent 未設定時は "Solvent" 行が出力されないこと');
        end

        function testSnrDisplayed(testCase)
        % proc.snr が設定されている場合に表示されること
            d = TestPrintMeta.make1D();
            d.proc.snr = 42.5;
            out = evalc('nmr.util.printMeta(d)');
            testCase.verifyTrue(contains(out, 'SNR'), ...
                '"SNR" ラベルが出力に含まれること');
            testCase.verifyTrue(contains(out, '42.5'), ...
                '"42.5" が出力に含まれること');
        end

        function testSnrNotDisplayedWhenMissing(testCase)
        % proc.snr 未設定時は SNR 行が出力されないこと
            d = TestPrintMeta.make1D();
            % rmfield で明示的に存在しないことを保証
            if isfield(d.proc, 'snr')
                d.proc = rmfield(d.proc, 'snr');
            end
            out = evalc('nmr.util.printMeta(d)');
            testCase.verifyFalse(contains(out, 'SNR'), ...
                'snr 未設定時は "SNR" 行が出力されないこと');
        end

        function testLongSourcePathTruncated(testCase)
        % source_path が 60 文字超の場合、先頭が "..." で切り詰められること
            d = TestPrintMeta.make1D();
            d.info.source_path = [repmat('a', 1, 50) '/very_long_path/data.fid'];
            out = evalc('nmr.util.printMeta(d)');
            testCase.verifyTrue(contains(out, 'Source'), ...
                'Source ラベルが出力に含まれること');
            testCase.verifyTrue(contains(out, '...'), ...
                '60文字超の source_path は "..." で切り詰められること');
            % 元の末尾部分は保持されること
            testCase.verifyTrue(contains(out, 'data.fid'), ...
                '切り詰め後も末尾部分は残ること');
        end

        function testShortSourcePathNotTruncated(testCase)
        % source_path が 60 文字以内の場合、切り詰めなしで表示されること
            d = TestPrintMeta.make1D();
            d.info.source_path = '/short/path/data.fid';
            out = evalc('nmr.util.printMeta(d)');
            testCase.verifyFalse(contains(out, '...'), ...
                '60文字以内の source_path は切り詰めなし');
            testCase.verifyTrue(contains(out, '/short/path/data.fid'), ...
                '短いパスはそのまま表示されること');
        end

        function testSWPpmNotShownWhenBFIsZero(testCase)
        % bf=0 のとき SW の ppm 換算値は表示されないこと（ゼロ除算防止）
            d = TestPrintMeta.make1D('sw', 4000);
            d.params.bf = 0;
            out = evalc('nmr.util.printMeta(d)');
            % SW Hz は表示されるが ppm 換算は含まれないこと
            testCase.verifyTrue(contains(out, '4000'), ...
                'bf=0 のとき SW Hz 値は表示されること');
            testCase.verifyFalse(contains(out, 'ppm'), ...
                'bf=0 のとき ppm 換算は表示されないこと');
        end

        % ------------------------------------------------------------------
        % 2D
        % ------------------------------------------------------------------
        function test2DRunsWithoutError(testCase)
            d = TestPrintMeta.make2D();
            testCase.verifyWarningFree(@() nmr.util.printMeta(d));
        end

        function test2DOutputContains2D(testCase)
            d = TestPrintMeta.make2D();
            out = evalc('nmr.util.printMeta(d)');
            testCase.verifyTrue(contains(out, '2D'), ...
                '"2D" が出力に含まれること');
        end

        function test2DOutputContainsF1Nucleus(testCase)
            d = TestPrintMeta.make2D();
            out = evalc('nmr.util.printMeta(d)');
            testCase.verifyTrue(contains(out, '13C'), ...
                'F1 核種 "13C" が出力に含まれること');
        end

        function test2DOutputContainsF1Section(testCase)
            d = TestPrintMeta.make2D();
            out = evalc('nmr.util.printMeta(d)');
            testCase.verifyTrue(contains(out, 'F1'), ...
                '"F1" セクションが出力に含まれること');
        end

        % ------------------------------------------------------------------
        % ロバスト性: フィールド欠損でもクラッシュしないこと
        % ------------------------------------------------------------------
        function testMissingParamsFieldsAreSkipped(testCase)
        % bf / sw_hz / npts が未設定でもエラーにならないこと
            d = struct();
            d.raw.dim          = 1;
            d.raw.fid          = zeros(16, 1);
            d.raw.time         = zeros(16, 1);
            d.params.ref_ppm   = 0;
            d.params.grpdly    = 0;
            d.params.nucleus   = '1H';
            d.proc.isFT        = false;
            d.proc.isPhased    = false;
            d.proc.ph0         = 0;
            d.proc.ph1         = 0;
            d.info.vendor      = 'TestVendor';
            d.info.source_path = '';
            d.info.orig_header = struct();
            testCase.verifyWarningFree(@() nmr.util.printMeta(d));
        end

        function testMinimalStructRunsWithoutError(testCase)
        % 最小限 struct（info と proc のみ）でもクラッシュしないこと
            d = struct('info', struct('vendor', 'Min'), ...
                       'raw',  struct('dim', 1), ...
                       'proc', struct('isFT', false, 'isPhased', false), ...
                       'params', struct());
            testCase.verifyWarningFree(@() nmr.util.printMeta(d));
        end

        % ------------------------------------------------------------------
        % 引数エラー
        % ------------------------------------------------------------------
        function testTooManyArgsThrows(testCase)
            d = TestPrintMeta.make1D();
            testCase.verifyError(@() nmr.util.printMeta(d, 'extra'), ...
                'MATLAB:TooManyInputs');
        end
    end
end
