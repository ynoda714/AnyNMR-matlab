classdef TestNmrAnalyzerApp < matlab.unittest.TestCase
% TestNmrAnalyzerApp - State of the app after a sequence of operations
%
% The app is driven through the callbacks of its components with the
% synthetic 1-D sample data.

    properties
        App
        Sample
        Sample2D
    end

    methods (TestClassSetup)
        function setupPaths(testCase)
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(fullfile(root, 'src'));
            testCase.Sample = fullfile(root, 'data', 'sample', 'bruker_1h', '1');
            testCase.Sample2D = fullfile(root, 'data', 'sample', 'bruker_cosy', '1');
            previous = warning('off', 'MATLAB:structOnObject');
            testCase.addTeardown(@() warning(previous));
        end
    end

    methods (TestMethodSetup)
        function startApp(testCase)
            testCase.App = nmr.app.NmrAnalyzerApp;
            testCase.addTeardown(@() delete(testCase.App));
            testCase.load(testCase.Sample);
            testCase.press('AutoFftButton');
        end
    end

    methods (Test)
        function testPolynomialBaseline(testCase)
            testCase.setValue('BlDrop', 'polynomial');
            testCase.press('ApplyBlBtn');
            testCase.verifySubstring(testCase.App.StatusLabel.Text, 'Baseline corrected');
        end

        function testPhaseControlsFollowANewFft(testCase)
            testCase.setValue('Ph0Slider', 45.7);
            testCase.setValue('Ph1Slider', 259.2);
            testCase.setValue('ZfField', 4);
            testCase.verifyPhaseControlsAreZero();

            testCase.setValue('Ph0Slider', 45.7);
            testCase.press('FftOnlyButton');
            testCase.verifyPhaseControlsAreZero();

            testCase.setValue('Ph0Slider', 45.7);
            h = testCase.App.LbSlider;
            h.ValueChangingFcn(h, struct('Value', 5));
            testCase.verifyPhaseControlsAreZero();
        end

        function testBaselineAndPeaksSurviveAPhaseChange(testCase)
            fft = testCase.state().nmrData;
            testCase.press('ApplyBlBtn');
            testCase.press('PickBtn');
            testCase.setValue('Ph0Slider', 20);

            expected = nmr.processing.setPhase(fft, 20, 0);
            expected = nmr.processing.correctBaseline(expected, 'method', 'auto', 'degree', 2);
            expected = nmr.processing.pickPeaks(expected, 'minProm', 0.02);
            actual = testCase.state().nmrData;
            testCase.verifyEqual(actual.spec.data, expected.spec.data);
            testCase.verifyEqual(actual.peaks.ppm, expected.peaks.ppm);
        end

        function testAutoPhaseAfterBaselineCorrectsOnce(testCase)
            fft = testCase.state().nmrData;
            testCase.press('ApplyBlBtn');
            testCase.press('AutoPhaseBtn');
            testCase.setValue('Ph0Slider', testCase.App.Ph0Slider.Value);

            expected = nmr.processing.autoPhase(fft);
            expected = nmr.processing.correctBaseline(expected, 'method', 'auto', 'degree', 2);
            actual = testCase.state().nmrData;
            testCase.verifyEqual(actual.spec.data, expected.spec.data, 'AbsTol', 1e-6);
        end

        function testNewFftLocksExportUntilTheBaselineIsApplied(testCase)
            testCase.press('ApplyBlBtn');
            testCase.verifyTrue(testCase.state().unlockedTabs.peaks);
            testCase.press('AutoFftButton');
            testCase.verifyFalse(testCase.state().unlockedTabs.peaks);

            testCase.press('ApplyBlBtn');
            testCase.press('FftOnlyButton');
            testCase.verifyFalse(testCase.state().unlockedTabs.peaks);
        end

        function testTitleOfA2DViewDoesNotStayOnTheNext1D(testCase)
            testCase.load(testCase.Sample2D);            % title of the 2-D FID
            testCase.load(testCase.Sample);
            testCase.verifyNoTitle();
            testCase.press('AutoFftButton');
            testCase.verifyNoTitle();

            testCase.load(testCase.Sample2D);
            testCase.press('AutoFftButton');             % title of the contour plot
            testCase.load(testCase.Sample);
            testCase.verifyNoTitle();
            testCase.press('AutoFftButton');
            testCase.verifyNoTitle();
        end

        function testAxesDoNotDependOnThePreviousView(testCase)
            samples = {testCase.Sample, testCase.Sample2D};
            fresh = cell(2, 2);                          % sample x {FID, spectrum}
            for k = 1:2
                testCase.App = nmr.app.NmrAnalyzerApp;
                testCase.addTeardown(@delete, testCase.App);
                testCase.load(samples{k});
                fresh{k, 1} = testCase.axesState();
                testCase.press('AutoFftButton');
                fresh{k, 2} = testCase.axesState();
            end

            % Both samples in turn, so that each view follows the other one
            for k = [1 2 1 2]
                testCase.load(samples{k});
                testCase.verifyEqual(testCase.axesState(), fresh{k, 1}, ...
                    sprintf('FID of sample %d', k));
                testCase.press('AutoFftButton');
                testCase.verifyEqual(testCase.axesState(), fresh{k, 2}, ...
                    sprintf('spectrum of sample %d', k));
            end
        end

        function testFailedLoadClearsThePreviousData(testCase)
            testCase.load('no_such_path');
            testCase.verifyEqual(strjoin(cellstr(testCase.App.MetaArea.Value), ''), '');
            testCase.verifyEmpty(testCase.App.UIAxes.Children);
            testCase.verifyEmpty(fieldnames(testCase.state().nmrData));
            testCase.verifyEmpty(fieldnames(testCase.state().rawNmrData));
            testCase.verifySubstring(testCase.App.StatusLabel.Text, 'ERROR');
        end
    end

    methods
        function s = state(testCase)
            s = struct(testCase.App);
        end

        function press(testCase, name)
            h = testCase.App.(name);
            h.ButtonPushedFcn(h, struct());
        end

        function setValue(testCase, name, value)
            h = testCase.App.(name);
            h.Value = value;
            if ~isempty(h.ValueChangedFcn)
                h.ValueChangedFcn(h, struct('Value', value));
            end
        end

        function load(testCase, path)
            testCase.App.PathField.Value = path;
            testCase.press('LoadButton');
        end

        function verifyNoTitle(testCase)
            testCase.verifyEqual(char(testCase.App.UIAxes.Title.String), '');
        end

        function s = axesState(testCase)
            drawnow
            ax = testCase.App.UIAxes;
            for name = {'LineWidth', 'FontSize', 'Box', 'XGrid', 'YGrid', 'XDir', 'YDir', ...
                    'XLim', 'YLim', 'XLimitMethod', 'YLimitMethod', 'ZLimitMethod'}
                s.(name{1}) = ax.(name{1});
            end
            s.Title = char(ax.Title.String);
            s.XLabel = char(ax.XLabel.String);
            s.YLabel = char(ax.YLabel.String);
        end

        function verifyPhaseControlsAreZero(testCase)
            testCase.verifyEqual(testCase.App.Ph0Slider.Value, 0);
            testCase.verifyEqual(testCase.App.Ph1Slider.Value, 0);
            testCase.verifyEqual(testCase.App.Ph0Label.Text, '+0.0°');
            testCase.verifyEqual(testCase.App.Ph1Label.Text, '+0.0°');
            testCase.verifyEqual(testCase.state().nmrData.proc.ph0, 0);
        end
    end
end
