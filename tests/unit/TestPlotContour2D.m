classdef TestPlotContour2D < matlab.unittest.TestCase
% TestPlotContour2D — Unit tests for nmr.visualization.plotContour2D
%
% All tests run headless ('Visible','off', 'Interactive',false) to avoid
% opening GUI windows. Synthetic 2D data uses QF mode (no States pairing)
% so the FFT result is straightforward and peak presence is guaranteed.

    properties
        Data2D   % nmrData after doFFT2D (QF, 64×32)
    end

    methods (TestClassSetup)
        function setupAll(testCase)
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));

            d = buildSynth2D(64, 32);   % local helper (see end of file)
            testCase.Data2D = nmr.processing.doFFT2D(d);
        end
    end

    methods (TestMethodTeardown)
        function closeFigs(~)
            close all hidden;
        end
    end

    % ==================================================================
    %  Error guards
    % ==================================================================
    methods (Test)

        function testRejectsNon2D(testCase)
            d = testCase.Data2D;
            d.raw.dim = 1;
            testCase.verifyError( ...
                @() nmr.visualization.plotContour2D(d, 'Visible','off'), ...
                'nmr:visualization:plotContour2D:not2D');
        end

        function testRejectsNotFT(testCase)
            d = testCase.Data2D;
            d.proc.isFT = false;
            testCase.verifyError( ...
                @() nmr.visualization.plotContour2D(d, 'Visible','off'), ...
                'nmr:visualization:plotContour2D:notFT');
        end

        function testRejectsMissingPpmF1(testCase)
            d = testCase.Data2D;
            d.spec = rmfield(d.spec, 'ppm_f1');
            testCase.verifyError( ...
                @() nmr.visualization.plotContour2D(d, 'Visible','off'), ...
                'nmr:visualization:plotContour2D:noPpmF1');
        end

    end

    % ==================================================================
    %  Return type
    % ==================================================================
    methods (Test)

        function testReturnsAxes(testCase)
            ax = nmr.visualization.plotContour2D(testCase.Data2D, ...
                'Visible','off', 'Interactive',false);
            testCase.verifyClass(ax, 'matlab.graphics.axis.Axes');
        end

        function testReturnsFigureAsSecondOutput(testCase)
            [~, fig] = nmr.visualization.plotContour2D(testCase.Data2D, ...
                'Visible','off', 'Interactive',false);
            testCase.verifyClass(fig, 'matlab.ui.Figure');
        end

    end

    % ==================================================================
    %  Axis conventions
    % ==================================================================
    methods (Test)

        function testXDirReverse(testCase)
            ax = nmr.visualization.plotContour2D(testCase.Data2D, ...
                'Visible','off', 'Interactive',false);
            testCase.verifyEqual(ax.XDir, 'reverse');
        end

        function testYDirReverse(testCase)
            ax = nmr.visualization.plotContour2D(testCase.Data2D, ...
                'Visible','off', 'Interactive',false);
            testCase.verifyEqual(ax.YDir, 'reverse');
        end

        function testXLabelContainsPpm(testCase)
            ax = nmr.visualization.plotContour2D(testCase.Data2D, ...
                'Visible','off', 'Interactive',false);
            testCase.verifyTrue(contains(ax.XLabel.String, 'ppm'), ...
                sprintf('XLabel should contain ''ppm'', got: "%s"', ax.XLabel.String));
        end

        function testYLabelContainsPpm(testCase)
            ax = nmr.visualization.plotContour2D(testCase.Data2D, ...
                'Visible','off', 'Interactive',false);
            testCase.verifyTrue(contains(ax.YLabel.String, 'ppm'), ...
                sprintf('YLabel should contain ''ppm'', got: "%s"', ax.YLabel.String));
        end

        function testXLimMatchesPpmF2(testCase)
            d  = testCase.Data2D;
            ax = nmr.visualization.plotContour2D(d, ...
                'Visible','off', 'Interactive',false);
            ppm = d.spec.ppm(:);
            testCase.verifyEqual(ax.XLim, [min(ppm), max(ppm)], 'AbsTol', 1e-6);
        end

        function testYLimMatchesPpmF1(testCase)
            d  = testCase.Data2D;
            ax = nmr.visualization.plotContour2D(d, ...
                'Visible','off', 'Interactive',false);
            ppm_f1 = d.spec.ppm_f1(:);
            testCase.verifyEqual(ax.YLim, [min(ppm_f1), max(ppm_f1)], 'AbsTol', 1e-6);
        end

    end

    % ==================================================================
    %  Contour content
    % ==================================================================
    methods (Test)

        function testContourObjectsExist(testCase)
            ax = nmr.visualization.plotContour2D(testCase.Data2D, ...
                'Visible','off', 'Interactive',false);
            cObjs = findobj(ax, 'Type', 'contour');
            testCase.verifyGreaterThan(numel(cObjs), 0, ...
                'At least one contour object should be drawn.');
        end

        function testNegativeContoursAreDrawnWhenShowNegTrue(testCase)
            % Force negative values into spec by subtracting a DC offset
            % Use Mode='real' so negative values are preserved (abs mode removes them)
            d = testCase.Data2D;
            d.spec.data = d.spec.data - max(abs(real(d.spec.data(:)))) * 0.5;
            ax = nmr.visualization.plotContour2D(d, ...
                'Visible','off', 'Interactive',false, 'ShowNeg',true, 'Mode','real');
            % At least one dashed contour should exist
            dashC = findobj(ax, 'Type','contour', 'LineStyle','--');
            testCase.verifyGreaterThan(numel(dashC), 0, ...
                'Dashed negative contours expected when ShowNeg=true and data has negatives.');
        end

        function testShowNegFalseProducesNoDashedContours(testCase)
            ax = nmr.visualization.plotContour2D(testCase.Data2D, ...
                'Visible','off', 'Interactive',false, 'ShowNeg',false);
            dashC = findobj(ax, 'Type','contour', 'LineStyle','--');
            testCase.verifyEmpty(dashC, ...
                'No dashed contours expected when ShowNeg=false.');
        end

    end

    % ==================================================================
    %  Color modes
    % ==================================================================
    methods (Test)

        function testColorModeStandard(testCase)
            ax = nmr.visualization.plotContour2D(testCase.Data2D, ...
                'Visible','off', 'Interactive',false, 'ColorMode','standard');
            testCase.verifyClass(ax, 'matlab.graphics.axis.Axes');
        end

        function testColorModeCbf(testCase)
            ax = nmr.visualization.plotContour2D(testCase.Data2D, ...
                'Visible','off', 'Interactive',false, 'ColorMode','cbf');
            testCase.verifyClass(ax, 'matlab.graphics.axis.Axes');
        end

        function testColorModePublication(testCase)
            ax = nmr.visualization.plotContour2D(testCase.Data2D, ...
                'Visible','off', 'Interactive',false, 'ColorMode','publication');
            testCase.verifyClass(ax, 'matlab.graphics.axis.Axes');
        end

    end

    % ==================================================================
    %  Parameter options
    % ==================================================================
    methods (Test)

        function testCustomBaseAndFactor(testCase)
            d  = testCase.Data2D;
            mx = max(abs(real(d.spec.data(:))));
            ax = nmr.visualization.plotContour2D(d, ...
                'Visible','off', 'Interactive',false, ...
                'Base', mx * 0.1, 'Factor', 1.5, 'NLevels', 6);
            testCase.verifyClass(ax, 'matlab.graphics.axis.Axes');
        end

        function testTitleOptionAppearsInFigure(testCase)
            [~, fig] = nmr.visualization.plotContour2D(testCase.Data2D, ...
                'Visible','off', 'Interactive',false, 'Title','MyTestTitle');
            allAx = findall(fig, 'Type', 'axes');
            found = false;
            for k = 1:numel(allAx)
                if contains(char(allAx(k).Title.String), 'MyTestTitle')
                    found = true;
                    break;
                end
            end
            testCase.verifyTrue(found, ...
                'Title string should appear in one of the axes.');
        end

    end

    % ==================================================================
    %  Three-panel structure
    % ==================================================================
    methods (Test)

        function testThreeAxesCreated(testCase)
            [~, fig] = nmr.visualization.plotContour2D(testCase.Data2D, ...
                'Visible','off', 'Interactive',false);
            allAx = findall(fig, 'Type', 'axes');
            testCase.verifyEqual(numel(allAx), 3, ...
                'Exactly 3 axes (contour + F2 proj + F1 proj) expected.');
        end

        function testF2ProjectionHasLines(testCase)
            [~, fig] = nmr.visualization.plotContour2D(testCase.Data2D, ...
                'Visible','off', 'Interactive',false);
            allAx = findall(fig, 'Type', 'axes');
            % F2 top projection has at least one line
            lineAxes = false;
            for k = 1:numel(allAx)
                if ~isempty(findobj(allAx(k), 'Type','line'))
                    lineAxes = true;
                    break;
                end
            end
            testCase.verifyTrue(lineAxes, ...
                'At least one projection axes should contain a line object.');
        end

    end

    % ==================================================================
    %  Interactive mode
    % ==================================================================
    methods (Test)

        function testInteractiveFalseNoCrosshairInAxC(testCase)
            ax = nmr.visualization.plotContour2D(testCase.Data2D, ...
                'Visible','off', 'Interactive',false);
            ch = findobj(ax, 'Tag', 'crosshair_v');
            testCase.verifyEmpty(ch, ...
                'No crosshair_v object expected when Interactive=false.');
        end

    end

    % ==================================================================
    %  Phase 4: publication Style
    % ==================================================================
    methods (Test)

        function testStylePublication_axesLineWidth(testCase)
            % All 3 axes should have LineWidth=1.5 in publication style
            [~, fig] = nmr.visualization.plotContour2D(testCase.Data2D, ...
                'Visible','off', 'Interactive',false, 'Style','publication');
            allAx = findall(fig, 'Type', 'axes');
            for k = 1:numel(allAx)
                testCase.verifyEqual(allAx(k).LineWidth, 1.5, 'AbsTol', 1e-9, ...
                    sprintf('Axes %d LineWidth should be 1.5 in publication style.', k));
            end
        end

        function testStylePublication_projectionLineWidth(testCase)
            % Projection line objects (direct children of axes) should be 1.0pt
            [~, fig] = nmr.visualization.plotContour2D(testCase.Data2D, ...
                'Visible','off', 'Interactive',false, 'Style','publication');
            allAx = findall(fig, 'Type', 'axes');
            found = false;
            for k = 1:numel(allAx)
                lines = findall(allAx(k), 'Type', 'line', '-depth', 1);
                for j = 1:numel(lines)
                    testCase.verifyEqual(lines(j).LineWidth, 1.0, 'AbsTol', 1e-9, ...
                        'Projection line should be 1.0pt in publication style.');
                    found = true;
                end
            end
            testCase.verifyTrue(found, 'At least one projection line must exist.');
        end

        function testStylePublication_gridOff(testCase)
            [~, fig] = nmr.visualization.plotContour2D(testCase.Data2D, ...
                'Visible','off', 'Interactive',false, 'Style','publication');
            allAx = findall(fig, 'Type', 'axes');
            for k = 1:numel(allAx)
                testCase.verifyTrue(strcmpi(char(allAx(k).XGrid), 'off'), ...
                    sprintf('Axes %d XGrid should be off in publication style.', k));
                testCase.verifyTrue(strcmpi(char(allAx(k).YGrid), 'off'), ...
                    sprintf('Axes %d YGrid should be off in publication style.', k));
            end
        end

    end

    % ==================================================================
    %  Phase 4: F1 projection background (Bug-P4-01)
    % ==================================================================
    methods (Test)

        function testF1ProjectionHasTransparentBackground(testCase)
            % Bug-P4-01 regression: axF1 must have Color='none' so that
            % the central axes (axC) Y-axis tick labels (F1 ppm values)
            % are not hidden by the projection panel's white background.
            [~, fig] = nmr.visualization.plotContour2D(testCase.Data2D, ...
                'Visible','off', 'Interactive',false);
            allAx = findall(fig, 'Type', 'axes');
            % axF1 is the only axes with both XDir='reverse' and
            % YDir='reverse' and empty XTickLabel
            f1Found = false;
            for k = 1:numel(allAx)
                ax = allAx(k);
                if strcmp(ax.XDir,'reverse') && strcmp(ax.YDir,'reverse') && ...
                        isempty(ax.XTickLabel)
                    testCase.verifyEqual(ax.Color, 'none', ...
                        'F1 projection axes Color must be ''none'' (Bug-P4-01).');
                    f1Found = true;
                end
            end
            testCase.verifyTrue(f1Found, 'F1 projection axes not found.');
        end

    end

end   % classdef


% ======================================================================
%  Local helper: build minimal 2D nmrData (QF mode)
% ======================================================================
function d = buildSynth2D(nF2, nF1)
% Synthesise a 2D time-domain FID with a single peak.
%   F2: 64 pts, sw=4000 Hz, peak at 200 Hz (0.5 ppm @ 400 MHz)
%   F1: 32 pts, sw=2000 Hz, peak at 100 Hz (0.25 ppm @ 400 MHz)

    swF2 = 4000;  swF1 = 2000;  bf = 400;
    f2hz = 200;   f1hz = 100;

    t2 = (0 : nF2-1)' / swF2;
    t1 = (0 : nF1-1)' / swF1;

    % Outer product: [nF2 x nF1] complex FID
    fid = (exp(2i*pi*f2hz*t2) .* exp(-t2 / 0.05)) * ...
          (exp(2i*pi*f1hz*t1) .* exp(-t1 / 0.03))';

    d.raw.fid   = fid;
    d.raw.dim   = 2;
    d.raw.time  = t2;
    d.raw.time2 = t1;

    d.spec.data = [];
    d.spec.ppm  = [];
    d.spec.hz   = [];

    d.params.bf       = bf;
    d.params.sw_hz    = swF2;
    d.params.npts     = nF2;
    d.params.nucleus  = '1H';
    d.params.ref_ppm  = 0;
    d.params.grpdly   = 0;

    d.params.bf_f1      = bf;
    d.params.sw_hz_f1   = swF1;
    d.params.npts_f1    = nF1;
    d.params.ni_f1      = nF1;
    d.params.nucleus_f1 = '1H';
    d.params.fnmode_f1  = 'QF';
    d.params.ref_ppm_f1 = 0;

    d.proc.isFT     = false;
    d.proc.isPhased = false;
    d.proc.ph0      = 0;
    d.proc.ph1      = 0;
    d.proc.history  = struct([]);

    d.info.vendor      = 'Synthetic';
    d.info.source_path = 'synthetic';
    d.info.orig_header = struct();
end
