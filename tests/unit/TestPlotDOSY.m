classdef TestPlotDOSY < matlab.unittest.TestCase
% TestPlotDOSY  nmr.visualization.plotDOSY の単体テスト (ADR-030, DOSY-V1)
%
% All tests run headless ('Visible','off') and close figures after each test.

    properties
        NmrData   % synthetic nmrData with dosy fields (two species)
    end

    methods (TestClassSetup)
        function setupPaths(testCase) %#ok<MANU>
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));
            addpath(genpath(fullfile(root, 'tests', 'util')));
        end
    end

    methods (TestClassSetup)
        function buildSyntheticData(testCase)
            % Build synthetic DOSY nmrData with two diffusion species:
            %   Species 1: D = 1e-9 m^2/s (small molecule), ppm~8.5
            %   Species 2: D = 5e-10 m^2/s (larger molecule), ppm~2.5
            nPts  = 256;
            nGrad = 16;
            sp(1).ppmIdx = 55;   I0_1 = 1.0;  D_1 = 1e-9;
            sp(2).ppmIdx = 195;  I0_2 = 0.8;  D_2 = 5e-10;
            sp(1).I0 = I0_1;  sp(1).D = D_1;
            sp(2).I0 = I0_2;  sp(2).D = D_2;

            synth = generateSyntheticDosyData( ...
                'nPts', nPts, 'nGrad', nGrad, ...
                'noiseAmp', 0.005, 'species', sp);

            % Fit DOSY
            result = nmr.relax.fitDOSY(synth.bValues, synth.specMatrix, 'MinSNR', 3);

            % Build minimal nmrData
            ppm = linspace(10, 0, nPts)';
            d = struct();
            d.spec.ppm  = ppm;
            d.spec.data = synth.specMatrix(:, end);  % arbitrary spectrum slice
            d.params.bf      = 400;
            d.params.nucleus = '1H';
            d.info.vendor    = 'Synthetic';

            d = nmr.relax.attachDosy(d, result);
            testCase.NmrData = d;
        end
    end

    methods (TestMethodTeardown)
        function closeFigs(~)
            close all;
        end
    end

    % =========================================================================
    %  正常系: 基本描画
    % =========================================================================
    methods (Test)
        function testPlotDosyReturnsFigHandle(testCase)
            fig = nmr.visualization.plotDOSY(testCase.NmrData, 'Visible', 'off');
            testCase.verifyClass(fig, 'matlab.ui.Figure', ...
                'plotDOSY must return a figure handle');
        end

        function testPlotDosyReturnsTwoOutputs(testCase)
            [fig, ax] = nmr.visualization.plotDOSY(testCase.NmrData, 'Visible', 'off');
            testCase.verifyClass(fig, 'matlab.ui.Figure');
            testCase.verifyClass(ax, 'matlab.graphics.axis.Axes', ...
                'Second output must be an axes handle');
        end

        function testAxesXDirIsReverse(testCase)
            % NMR convention: high ppm on left -> XDir must be 'reverse'
            [~, ax] = nmr.visualization.plotDOSY(testCase.NmrData, 'Visible', 'off');
            testCase.verifyEqual(ax.XDir, 'reverse', ...
                'X axis must be reversed (high ppm on left)');
        end

        function testAxesXLimCoversFullPpmRange(testCase)
            % Axes X limits must span the full ppm range of the spectrum
            [~, ax] = nmr.visualization.plotDOSY(testCase.NmrData, 'Visible', 'off');
            ppm = testCase.NmrData.spec.ppm;
            testCase.verifyLessThanOrEqual(ax.XLim(1), min(ppm) + 0.5, ...
                'XLim lower bound must be near min ppm');
            testCase.verifyGreaterThanOrEqual(ax.XLim(2), max(ppm) - 0.5, ...
                'XLim upper bound must be near max ppm');
        end

        function testAxesHasXLabel(testCase)
            [~, ax] = nmr.visualization.plotDOSY(testCase.NmrData, 'Visible', 'off');
            testCase.verifyNotEmpty(ax.XLabel.String, 'X axis label must be set');
            % xlabel は '\delta (ppm)' 等、'ppm' を含むこと
            testCase.verifyTrue(contains(ax.XLabel.String, 'ppm'), ...
                'X axis label must contain ''ppm''');
        end

        function testAxesHasYLabel(testCase)
            [~, ax] = nmr.visualization.plotDOSY(testCase.NmrData, 'Visible', 'off');
            testCase.verifyNotEmpty(ax.YLabel.String, 'Y axis label must be set');
            % ylabel は 'D (m^2 s^{-1})' 等、拡散係数 'D' を含むこと
            testCase.verifyTrue(contains(ax.YLabel.String, 'D'), ...
                'Y axis label must contain ''D''');
        end

        function testCustomTitleIsApplied(testCase)
            title_str = 'My Test DOSY Map';
            [~, ax] = nmr.visualization.plotDOSY(testCase.NmrData, ...
                'Visible', 'off', 'Title', title_str);
            testCase.verifyEqual(ax.Title.String, title_str, ...
                'Custom title must be applied to axes');
        end

        function testParentAxesIsUsed(testCase)
            % When 'Parent' axes is given, plotDOSY must draw in that axes
            fig0 = figure('Visible', 'off');
            ax0  = axes(fig0); %#ok<LAXES>
            [fig_out, ax_out] = nmr.visualization.plotDOSY(testCase.NmrData, ...
                'Parent', ax0);
            testCase.verifySameHandle(ax_out, ax0, ...
                'Returned axes must be the supplied Parent axes');
            testCase.verifySameHandle(fig_out, fig0, ...
                'Returned figure must be parent of supplied axes');
        end
    end

    % =========================================================================
    %  Name-Value オプション
    % =========================================================================
    methods (Test)
        function testCustomDRangeIsRespected(testCase)
            % DRange = [1e-10, 1e-9] -> logD in [-10, -9]
            dRange = [1e-10, 1e-9];
            [~, ax] = nmr.visualization.plotDOSY(testCase.NmrData, ...
                'Visible', 'off', 'DRange', dRange);
            testCase.verifyLessThanOrEqual(ax.YLim(1), -10 + 0.01, ...
                'YLim lower must be <= log10(DRange(1))');
            testCase.verifyGreaterThanOrEqual(ax.YLim(2), -9 - 0.01, ...
                'YLim upper must be >= log10(DRange(2))');
        end

        function testNLogDAffectsImageResolution(testCase)
            % When nLogD differs, the image height (number of Y pixels) must differ
            [~, ax1] = nmr.visualization.plotDOSY(testCase.NmrData, ...
                'Visible', 'off', 'nLogD', 64);
            [~, ax2] = nmr.visualization.plotDOSY(testCase.NmrData, ...
                'Visible', 'off', 'nLogD', 128);
            % Get image YData size
            img1 = findobj(ax1, 'Type', 'image');
            img2 = findobj(ax2, 'Type', 'image');
            if ~isempty(img1) && ~isempty(img2)
                sz1 = size(img1.CData, 1);
                sz2 = size(img2.CData, 1);
                testCase.verifyNotEqual(sz1, sz2, ...
                    'nLogD=64 and nLogD=128 must produce different image heights');
            end
        end
    end

    % =========================================================================
    %  エラーハンドリング
    % =========================================================================
    methods (Test)
        function testErrorOnNonStruct(testCase)
            testCase.verifyError( ...
                @() nmr.visualization.plotDOSY('notAStruct', 'Visible', 'off'), ...
                'nmr:visualization:plotDOSY:badInput');
        end

        function testErrorOnMissingDosyField(testCase)
            nd = rmfield(testCase.NmrData, 'dosy');
            testCase.verifyError( ...
                @() nmr.visualization.plotDOSY(nd, 'Visible', 'off'), ...
                'nmr:visualization:plotDOSY:noDosyResult');
        end

        function testErrorOnMissingDosyDField(testCase)
            % nmrData.dosy は存在するが .D サブフィールドが欠如した場合のエラー
            nd = testCase.NmrData;
            nd.dosy = rmfield(nd.dosy, 'D');
            testCase.verifyError( ...
                @() nmr.visualization.plotDOSY(nd, 'Visible', 'off'), ...
                'nmr:visualization:plotDOSY:noDosyResult');
        end

        function testErrorOnMissingPpmField(testCase)
            nd = testCase.NmrData;
            nd.spec = rmfield(nd.spec, 'ppm');
            testCase.verifyError( ...
                @() nmr.visualization.plotDOSY(nd, 'Visible', 'off'), ...
                'nmr:visualization:plotDOSY:noPpm');
        end

        function testErrorWhenAllDvaluesNaN(testCase)
            % Build nmrData where all D values are NaN (no valid fits)
            nd = testCase.NmrData;
            nd.dosy.D(:) = NaN;
            nd.dosy.signalMask(:) = false;
            testCase.verifyError( ...
                @() nmr.visualization.plotDOSY(nd, 'Visible', 'off'), ...
                'nmr:visualization:plotDOSY:noDvalues');
        end

        function testErrorOnSizeMismatch(testCase)
            % dosy.D has wrong number of elements relative to spec.ppm
            nd = testCase.NmrData;
            nd.dosy.D = nd.dosy.D(1:end-5);
            testCase.verifyError( ...
                @() nmr.visualization.plotDOSY(nd, 'Visible', 'off'), ...
                'nmr:visualization:plotDOSY:sizeMismatch');
        end
    end
end
