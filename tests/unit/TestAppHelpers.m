classdef TestAppHelpers < matlab.unittest.TestCase
% Tests for the app-only helpers in nmr.app (no app window is created).

    methods (TestClassSetup)
        function addSource(testCase)
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(root, 'src')));
        end
    end

    methods (Test)
        function appFileHasNoTrailingNewline(testCase)
            % App Designer refuses a plain-text app ("edited outside App
            % Designer") when a line break follows the final "end".
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            text = fileread(fullfile(root, 'src', '+nmr', '+app', ...
                'NmrAnalyzerApp.m'));
            testCase.verifyTrue(endsWith(text, 'end'));
        end

        function formatMetadataListsSixFields(testCase)
            expected = sprintf(['Vendor  : Bruker\nNucleus : 1H\nDim     : 1D\n' ...
                'npts    : 16384\nbf      : 400.0000 MHz\nsw      : 4000.00 Hz']);
            testCase.verifyEqual(nmr.app.formatMetadata(metaData()), expected);
        end

        function formatMetadataFallsBackWhenFieldsAreMissing(testCase)
            testCase.verifyEqual(nmr.app.formatMetadata(struct()), ...
                '(metadata unavailable)');
        end

        function exportBaseNameUsesDateFoldersAndAcquisition(testCase)
            name = nmr.app.exportBaseName(metaData(), 'png', datetime(2026, 1, 5));
            testCase.verifyEqual(name, ...
                '20260105_bruker_1h_1_bruker_1H_400MHz.png');
        end

        function exportBaseNameReplacesOtherCharacters(testCase)
            d = metaData();
            d.info.source_path = 'data/my sample(2).jdf';
            d.params.nucleus = '1H/13C';
            name = nmr.app.exportBaseName(d, 'json', datetime(2026, 1, 5));
            testCase.verifyEqual(name, ...
                '20260105_data_my_sample_2__jdf_bruker_1H13C_400MHz.json');
        end

        function exportBaseNameDefaultsToToday(testCase)
            before = char(datetime('now', 'Format', 'yyyyMMdd'));
            name = nmr.app.exportBaseName(metaData(), 'png');
            after = char(datetime('now', 'Format', 'yyyyMMdd'));
            testCase.verifyTrue(startsWith(name, before) || startsWith(name, after));
        end

        function downsampleKeepsSmallDataUnchanged(testCase)
            d = data2D(8, 4);
            testCase.verifyEqual(nmr.app.downsampleForDisplay(d, 4096, 256), d);
        end

        function downsampleThinsBothAxes(testCase)
            d = data2D(100, 40);
            s = nmr.app.downsampleForDisplay(d, 25, 10);
            testCase.verifyEqual(s.spec.data, d.spec.data(1:4:100, 1:4:40));
            testCase.verifyEqual(s.spec.ppm, d.spec.ppm(1:4:100));
            testCase.verifyEqual(s.spec.hz, d.spec.hz(1:4:100));
            testCase.verifyEqual(s.spec.ppm_f1, d.spec.ppm_f1(1:4:40));
            testCase.verifyEqual(s.spec.hz_f1, d.spec.hz_f1(1:4:40));
        end

        function plotFidRowDrawsFirstRowInMilliseconds(testCase)
            fig = figure('Visible', 'off');
            testCase.addTeardown(@() delete(fig));
            ax = axes(fig);
            d = struct();
            d.raw.fid = [(1:5) + 1i; (6:10) + 1i];
            d.params.sw_hz = 1000;
            nmr.app.plotFidRow(d, ax);
            line = findobj(ax, 'Type', 'line');
            testCase.verifyEqual(line.XData, 0:4, 'AbsTol', 1e-12);
            testCase.verifyEqual(line.YData, 1:5);
            testCase.verifyEqual(ax.XLabel.String, 'Time (ms)');
            testCase.verifyEqual(ax.YLabel.String, 'Intensity');
            testCase.verifyEqual(ax.Title.String, ...
                'FID — row 1 of 2 (F2 dimension)');
        end
    end
end

function d = metaData()
    d = struct();
    d.info.vendor = 'Bruker';
    d.info.source_path = 'data/sample/bruker_1h/1';
    d.params.nucleus = '1H';
    d.params.npts = 16384;
    d.params.bf = 400;
    d.params.sw_hz = 4000;
    d.raw.dim = 1;
end

function d = data2D(nF2, nF1)
    d = struct();
    d.spec.data = reshape(1:nF2 * nF1, nF2, nF1);
    d.spec.ppm = linspace(10, 0, nF2);
    d.spec.hz = linspace(4000, 0, nF2);
    d.spec.ppm_f1 = linspace(10, 0, nF1);
    d.spec.hz_f1 = linspace(4000, 0, nF1);
end
