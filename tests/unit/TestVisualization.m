classdef TestVisualization < matlab.unittest.TestCase
% TestVisualization - Unit tests for nmr.visualization.plotSpectrum1D / plotFid
%
% All tests run headless ('Visible','off') to avoid opening windows.
% Synthetic 1H data: 400 MHz, sw=4000 Hz, N=1024, single Lorentzian at 0.5 ppm.

    properties
        RawData      % synthetic nmrData, pre-FFT
        FTData       % synthetic nmrData, post-FFT
        PeakedData   % synthetic nmrData, post-FFT + post-pickPeaks
        QNMRData     % synthetic nmrData, post-FFT + quant.regions (for plotQNMR)
        MultiPeakData % 5峰・幅間隔・高さ降順 — PeakAnnotMaxN/MinSpacing テスト用 (VIS-1)
    end

    methods (TestClassSetup)
        function initAll(testCase)
            %% Path setup
            root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
            addpath(genpath(fullfile(root, 'src')));

            %% Build synthetic nmrData
            sw  = 4000;     % Hz
            N   = 1024;
            bf  = 400;      % MHz
            f0  = 200;      % peak at 0.5 ppm
            T2  = 0.1;

            dt = 1 / sw;
            t  = (0:N-1)' * dt;
            fid = exp(2i*pi*f0 .* t) .* exp(-t ./ T2);

            d = struct();
            d.raw.fid   = fid;
            d.raw.dim   = 1;
            d.raw.time  = t;
            d.spec.data = [];
            d.spec.ppm  = [];
            d.spec.hz   = [];
            d.params.bf       = bf;
            d.params.sw_hz    = sw;
            d.params.npts     = N;
            d.params.nucleus  = '1H';
            d.params.ref_ppm  = 0;
            d.params.grpdly   = 0;
            d.proc.isFT     = false;
            d.proc.isPhased = false;
            d.proc.ph0      = 0;
            d.proc.ph1      = 0;
            d.info.vendor      = 'Synthetic';
            d.info.source_path = 'synthetic';
            d.info.orig_header = struct();

            testCase.RawData    = d;
            testCase.FTData     = nmr.processing.doFFT(d);
            testCase.PeakedData = nmr.processing.pickPeaks(testCase.FTData);
            % peak at 0.5 ppm: integrate [0.3, 0.7] ppm
            testCase.QNMRData = nmr.processing.integrate(testCase.FTData, [0.3, 0.7]);

            % MultiPeakData: 5峰が全てで2 ppm 以上離れ、高さ降順に並ぶ。
            % PeakAnnotMaxN / PeakAnnotMinSpacing フィルタを単独検証するために峰構造を手動設定する。
            mp = testCase.FTData;
            mp.peaks.ppm    = [1.0; 3.0; 5.0; 7.0; 9.0];
            mp.peaks.hz     = [1.0; 3.0; 5.0; 7.0; 9.0] * bf;
            mp.peaks.height = [100; 80; 60; 40; 20];
            mp.peaks.width  = repmat(0.01, 5, 1);
            testCase.MultiPeakData = mp;
        end
    end

    methods (TestMethodTeardown)
        function closeFigures(~)
            close all hidden;
        end
    end

    % ==============================================================
    %  plotSpectrum1D
    % ==============================================================
    methods (Test)
        function testSpectrum_returnsAxes(testCase)
            ax = nmr.visualization.plotSpectrum1D(testCase.FTData, 'Visible', 'off');
            testCase.verifyClass(ax, 'matlab.graphics.axis.Axes');
        end

        function testSpectrum_xDirReverse(testCase)
            ax = nmr.visualization.plotSpectrum1D(testCase.FTData, 'Visible', 'off');
            testCase.verifyEqual(ax.XDir, 'reverse');
        end

        function testSpectrum_xLabelContainsPpm(testCase)
            ax = nmr.visualization.plotSpectrum1D(testCase.FTData, 'Visible', 'off');
            testCase.verifyTrue(contains(ax.XLabel.String, 'ppm'), ...
                sprintf('XLabel should contain ''ppm'', got: ''%s''', ax.XLabel.String));
        end

        function testSpectrum_xlimMatchesPpmRange(testCase)
            d  = testCase.FTData;
            ax = nmr.visualization.plotSpectrum1D(d, 'Visible', 'off');
            ppm = d.spec.ppm(:);
            testCase.verifyEqual(ax.XLim, [min(ppm), max(ppm)], 'AbsTol', 1e-6);
        end

        function testSpectrum_yDataMatchesRealSpec(testCase)
            d  = testCase.FTData;
            ax = nmr.visualization.plotSpectrum1D(d, 'Visible', 'off');
            lines = findall(ax, 'Type', 'line');
            testCase.verifyEqual(double(lines(1).YData(:)), real(d.spec.data(:)), ...
                'AbsTol', 1e-12);
        end

        function testSpectrum_peakAnnotCountMatchesPeaks(testCase)
            d  = testCase.PeakedData;
            ax = nmr.visualization.plotSpectrum1D(d, 'Visible', 'off');
            labels = findall(ax, 'Type', 'text', 'Tag', 'peakLabel');
            testCase.verifyEqual(numel(labels), numel(d.peaks.ppm));
        end

        function testSpectrum_noPeakAnnotWhenNoPeaksField(testCase)
            % FTData has no peaks field, so no annotations expected
            d  = testCase.FTData;
            ax = nmr.visualization.plotSpectrum1D(d, 'Visible', 'off');
            labels = findall(ax, 'Type', 'text', 'Tag', 'peakLabel');
            testCase.verifyEmpty(labels);
        end

        function testSpectrum_peakAnnotSuppressedByFlag(testCase)
            d  = testCase.PeakedData;
            ax = nmr.visualization.plotSpectrum1D(d, 'Visible', 'off', 'PeakAnnot', false);
            labels = findall(ax, 'Type', 'text', 'Tag', 'peakLabel');
            testCase.verifyEmpty(labels);
        end

        function testSpectrum_parentOptionReusesAxes(testCase)
            fig = figure('Visible', 'off');
            hAx = axes(fig);
            ax  = nmr.visualization.plotSpectrum1D(testCase.FTData, 'Parent', hAx);
            testCase.verifyEqual(ax, hAx);
        end

        function testSpectrum_errorIfNotFT(testCase)
            testCase.verifyError( ...
                @() nmr.visualization.plotSpectrum1D(testCase.RawData, 'Visible', 'off'), ...
                'nmr:visualization:plotSpectrum1D:notFT');
        end

        function testSpectrum_titleSetCorrectly(testCase)
            ax = nmr.visualization.plotSpectrum1D(testCase.FTData, ...
                'Visible', 'off', 'Title', 'Test Spectrum');
            testCase.verifyEqual(ax.Title.String, 'Test Spectrum');
        end

        function testSpectrum_xlimOverrideApplied(testCase)
            ax = nmr.visualization.plotSpectrum1D(testCase.FTData, ...
                'Visible', 'off', 'XLim', [0, 5]);
            testCase.verifyEqual(ax.XLim, [0, 5], 'AbsTol', 1e-6);
        end

        function testSpectrum_xlimOverrideNmrConvention(testCase)
            % User may pass [hi, lo] NMR style — should still produce [lo, hi]
            ax = nmr.visualization.plotSpectrum1D(testCase.FTData, ...
                'Visible', 'off', 'XLim', [10, 0]);
            testCase.verifyEqual(ax.XLim, [0, 10], 'AbsTol', 1e-6);
        end

        % ----------------------------------------------------------
        %  PeakAnnot フィルタ: PeakAnnotMaxN / PeakAnnotMinSpacing (VIS-1)
        % ----------------------------------------------------------
        function testSpectrum_peakAnnotMaxN_limitsLabelCount(testCase)
        % PeakAnnotMaxN=3 のときで5峰から3峰に絞られること
            d  = testCase.MultiPeakData;
            ax = nmr.visualization.plotSpectrum1D(d, 'Visible', 'off', 'PeakAnnotMaxN', 3);
            labels = findall(ax, 'Type', 'text', 'Tag', 'peakLabel');
            testCase.verifyEqual(numel(labels), 3, ...
                'PeakAnnotMaxN=3 のとき表示ラベル数は 3 であること');
        end

        function testSpectrum_peakAnnotMaxN_picksTopByHeight(testCase)
        % PeakAnnotMaxN=3: 高さTop-3 (1.0/3.0/5.0 ppm) が選ばれること
        % PeakAnnotMinSpacing=0 で spacing フィルタの干溉を排除する
            d  = testCase.MultiPeakData;
            ax = nmr.visualization.plotSpectrum1D(d, 'Visible', 'off', ...
                'PeakAnnotMaxN', 3, 'PeakAnnotMinSpacing', 0);
            labels = findall(ax, 'Type', 'text', 'Tag', 'peakLabel');
            shownPpm = sort(arrayfun(@(t) str2double(t.String), labels(:)'));
            testCase.verifyEqual(shownPpm, [1.00 3.00 5.00], 'AbsTol', 0.01, ...
                'PeakAnnotMaxN=3 のとき高さTop-3 (1.0/3.0/5.0 ppm) が選ばれること');
        end

        function testSpectrum_peakAnnotMaxN_zeroShowsNoLabels(testCase)
        % PeakAnnotMaxN=0 のとき一切ラベルが表示されないこと
            d  = testCase.MultiPeakData;
            ax = nmr.visualization.plotSpectrum1D(d, 'Visible', 'off', 'PeakAnnotMaxN', 0);
            labels = findall(ax, 'Type', 'text', 'Tag', 'peakLabel');
            testCase.verifyEmpty(labels, 'PeakAnnotMaxN=0 のとき peakLabel は 0 件であること');
        end

        function testSpectrum_peakAnnotMinSpacing_suppressesCloseLabels(testCase)
        % 0.03 ppm 間隔の 2峰: spacing=0.05 のとき高さの低い方が抑制され 1件になること
            d = testCase.FTData;
            d.peaks.ppm    = [1.00; 1.03];
            d.peaks.hz     = [400;  412];
            d.peaks.height = [100;  80];
            d.peaks.width  = [0.01; 0.01];
            ax = nmr.visualization.plotSpectrum1D(d, 'Visible', 'off', ...
                'PeakAnnotMinSpacing', 0.05);
            labels = findall(ax, 'Type', 'text', 'Tag', 'peakLabel');
            testCase.verifyEqual(numel(labels), 1, ...
                '0.03 ppm 間隔では spacing=0.05 で1件に抑制されること');
        end

        function testSpectrum_peakAnnotMinSpacing_keepsTallerWhenClose(testCase)
        % 0.03 ppm 間隔の 2峰: 高い方 (1.03 ppm, height=100) が残ること
            d = testCase.FTData;
            d.peaks.ppm    = [1.00; 1.03];
            d.peaks.hz     = [400;  412];
            d.peaks.height = [80;   100];   % 1.03 の方が高い
            d.peaks.width  = [0.01; 0.01];
            ax = nmr.visualization.plotSpectrum1D(d, 'Visible', 'off', ...
                'PeakAnnotMinSpacing', 0.05);
            labels = findall(ax, 'Type', 'text', 'Tag', 'peakLabel');
            testCase.verifyEqual(numel(labels), 1, '1件のラベルが残ること');
            testCase.verifyEqual(str2double(labels.String), 1.03, 'AbsTol', 0.01, ...
                '高い方のピーク (1.03 ppm) が残ること');
        end

        function testSpectrum_peakAnnotMinSpacing_keepsFarPeaks(testCase)
        % 2.0 ppm 離れたピーク 2本は spacing=0.05 で1件も抑制されないこと
            d = testCase.FTData;
            d.peaks.ppm    = [1.00; 3.00];
            d.peaks.hz     = [400;  1200];
            d.peaks.height = [100;  80];
            d.peaks.width  = [0.01; 0.01];
            ax = nmr.visualization.plotSpectrum1D(d, 'Visible', 'off', ...
                'PeakAnnotMinSpacing', 0.05);
            labels = findall(ax, 'Type', 'text', 'Tag', 'peakLabel');
            testCase.verifyEqual(numel(labels), 2, ...
                '2.0 ppm 離れたピークは spacing=0.05 で両方表示されること');
        end

        % ----------------------------------------------------------
        %  YLimFraction / YLimExcludeRegions (S01-T4)
        % ----------------------------------------------------------
        function testSpectrum_ylimFraction_completesWithoutError(testCase)
        % YLimFraction を渡してもエラーにならないこと
            ax = nmr.visualization.plotSpectrum1D(testCase.FTData, ...
                'Visible', 'off', 'YLimFraction', 0.99);
            testCase.verifyClass(ax, 'matlab.graphics.axis.Axes');
        end

        function testSpectrum_ylimFraction_reducesUpperBound(testCase)
        % YLimFraction=0.99 を設定するとデフォルトより y 軸上限が小さくなること
        % (シャープなロレンツ峰: 99パーセンタイル ≪ 最大値)
            d = testCase.FTData;
            ax_free  = nmr.visualization.plotSpectrum1D(d, 'Visible', 'off');
            ax_clamp = nmr.visualization.plotSpectrum1D(d, 'Visible', 'off', ...
                'YLimFraction', 0.99);
            testCase.verifyLessThan(ax_clamp.YLim(2), ax_free.YLim(2), ...
                'YLimFraction=0.99 はデフォルトより y 軸上限を小さくすること');
        end

        function testSpectrum_ylimFraction_withExcludeRegions_completesSuccessfully(testCase)
        % YLimFraction + YLimExcludeRegions の組み合わせでエラーにならないこと
            ax = nmr.visualization.plotSpectrum1D(testCase.FTData, ...
                'Visible', 'off', ...
                'YLimFraction',        0.99, ...
                'YLimExcludeRegions',  [0.4 0.6]);
            testCase.verifyClass(ax, 'matlab.graphics.axis.Axes');
        end
    end

    % ==============================================================
    %  plotFid
    % ==============================================================
    methods (Test)
        function testFid_returnsAxes(testCase)
            ax = nmr.visualization.plotFid(testCase.RawData, 'Visible', 'off');
            testCase.verifyClass(ax, 'matlab.graphics.axis.Axes');
        end

        function testFid_xLabelContainsTime(testCase)
            ax = nmr.visualization.plotFid(testCase.RawData, 'Visible', 'off');
            testCase.verifyTrue(contains(ax.XLabel.String, 'Time'), ...
                sprintf('XLabel should contain ''Time'', got: ''%s''', ax.XLabel.String));
        end

        function testFid_yDataMatchesRealFid(testCase)
            d  = testCase.RawData;
            ax = nmr.visualization.plotFid(d, 'Visible', 'off');
            lines = findall(ax, 'Type', 'line');
            testCase.verifyEqual(double(lines(1).YData(:)), real(d.raw.fid(:)), ...
                'AbsTol', 1e-12);
        end

        function testFid_partImagYData(testCase)
            d  = testCase.RawData;
            ax = nmr.visualization.plotFid(d, 'Visible', 'off', 'Part', 'imag');
            lines = findall(ax, 'Type', 'line');
            testCase.verifyEqual(double(lines(1).YData(:)), imag(d.raw.fid(:)), ...
                'AbsTol', 1e-12);
        end

        function testFid_partAbsYData(testCase)
            d  = testCase.RawData;
            ax = nmr.visualization.plotFid(d, 'Visible', 'off', 'Part', 'abs');
            lines = findall(ax, 'Type', 'line');
            testCase.verifyEqual(double(lines(1).YData(:)), abs(d.raw.fid(:)), ...
                'AbsTol', 1e-12);
        end

        function testFid_partBothCreatesTwoLines(testCase)
            ax = nmr.visualization.plotFid(testCase.RawData, 'Visible', 'off', 'Part', 'both');
            lines = findall(ax, 'Type', 'line');
            testCase.verifyEqual(numel(lines), 2);
        end

        function testFid_parentOptionReusesAxes(testCase)
            fig = figure('Visible', 'off');
            hAx = axes(fig);
            ax  = nmr.visualization.plotFid(testCase.RawData, 'Parent', hAx);
            testCase.verifyEqual(ax, hAx);
        end

        function testFid_titleSetCorrectly(testCase)
            ax = nmr.visualization.plotFid(testCase.RawData, ...
                'Visible', 'off', 'Title', 'Test FID');
            testCase.verifyEqual(ax.Title.String, 'Test FID');
        end

        function testFid_usesProcFidWhenPresent(testCase)
            % proc.fid (e.g. after applyWindow) should be plotted in preference to raw.fid
            d          = testCase.RawData;
            d.proc.fid = d.raw.fid * 0.5;
            ax  = nmr.visualization.plotFid(d, 'Visible', 'off');
            lines = findall(ax, 'Type', 'line');
            testCase.verifyEqual(double(lines(1).YData(:)), real(d.proc.fid(:)), ...
                'AbsTol', 1e-12);
        end

        function testFid_zeroFilledProcFid_noSizeMismatch(testCase)
            % After zeroFill, proc.fid is longer than raw.time.
            % plotFid must extend the time axis and not throw an error.
            d          = testCase.RawData;
            N          = numel(d.raw.fid);
            d.proc.fid = [d.raw.fid; zeros(N, 1)];  % simulate 2x zero-fill
            ax  = nmr.visualization.plotFid(d, 'Visible', 'off');
            lines = findall(ax, 'Type', 'line');
            testCase.verifyEqual(numel(lines(1).YData), 2*N, ...
                'plotFid should plot all 2N points of the zero-filled FID');
            testCase.verifyEqual(numel(lines(1).XData), 2*N, ...
                'Time axis must match the zero-filled FID length');
        end
    end

    % ==============================================================
    %  overlaySpectra
    % ==============================================================
    methods (Test)
        function testOverlay_returnsAxes(testCase)
            arr = {testCase.FTData, testCase.FTData};
            ax = nmr.visualization.overlaySpectra(arr, 'Visible', 'off');
            testCase.verifyClass(ax, 'matlab.graphics.axis.Axes');
        end

        function testOverlay_xDirReverse(testCase)
            arr = {testCase.FTData, testCase.FTData};
            ax = nmr.visualization.overlaySpectra(arr, 'Visible', 'off');
            testCase.verifyEqual(ax.XDir, 'reverse');
        end

        function testOverlay_xLabelContainsPpm(testCase)
            arr = {testCase.FTData, testCase.FTData};
            ax = nmr.visualization.overlaySpectra(arr, 'Visible', 'off');
            testCase.verifyTrue(contains(ax.XLabel.String, 'ppm'), ...
                sprintf('XLabel should contain ''ppm'', got: ''%s''', ax.XLabel.String));
        end

        function testOverlay_lineCountMatchesInput(testCase)
            arr = {testCase.FTData, testCase.FTData, testCase.FTData};
            ax  = nmr.visualization.overlaySpectra(arr, 'Visible', 'off');
            lines = findall(ax, 'Type', 'line');
            testCase.verifyEqual(numel(lines), 3);
        end

        function testOverlay_defaultLabelsAreNumeric(testCase)
            arr = {testCase.FTData, testCase.FTData};
            ax  = nmr.visualization.overlaySpectra(arr, 'Visible', 'off');
            lines = findall(ax, 'Type', 'line');
            dispNames = {lines.DisplayName};
            testCase.verifyTrue(any(strcmp(dispNames, '1')));
            testCase.verifyTrue(any(strcmp(dispNames, '2')));
        end

        function testOverlay_customLabelsApplied(testCase)
            arr    = {testCase.FTData, testCase.FTData};
            labels = {'SpecA', 'SpecB'};
            ax     = nmr.visualization.overlaySpectra(arr, 'Visible', 'off', 'Labels', labels);
            lines  = findall(ax, 'Type', 'line');
            dispNames = {lines.DisplayName};
            testCase.verifyTrue(any(strcmp(dispNames, 'SpecA')));
            testCase.verifyTrue(any(strcmp(dispNames, 'SpecB')));
        end

        function testOverlay_normalizeScalesEachSpectrumToOne(testCase)
            arr = {testCase.FTData, testCase.FTData};
            ax  = nmr.visualization.overlaySpectra(arr, 'Visible', 'off', 'Normalize', true);
            lines = findall(ax, 'Type', 'line');
            for k = 1:numel(lines)
                % Normalization uses 99th-percentile peak, so exactly the
                % 99th-pct point = 1.  The strict max may exceed 1 slightly,
                % but the 99th-pct value must be <= 1 + small tolerance.
                sorted_y = sort(abs(lines(k).YData), 'descend');
                idx99 = max(1, round(numel(sorted_y) * 0.01));
                testCase.verifyLessThanOrEqual(sorted_y(idx99), 1 + 1e-6);
            end
        end

        function testOverlay_parentOptionReusesAxes(testCase)
            fig = figure('Visible', 'off');
            hAx = axes(fig);
            arr = {testCase.FTData};
            ax  = nmr.visualization.overlaySpectra(arr, 'Parent', hAx);
            testCase.verifyEqual(ax, hAx);
        end

        function testOverlay_errorIfNotFT(testCase)
            arr = {testCase.FTData, testCase.RawData};
            testCase.verifyError( ...
                @() nmr.visualization.overlaySpectra(arr, 'Visible', 'off'), ...
                'nmr:visualization:overlaySpectra:notFT');
        end

        function testOverlay_errorIfNotCellArray(testCase)
            testCase.verifyError( ...
                @() nmr.visualization.overlaySpectra(testCase.FTData, 'Visible', 'off'), ...
                'nmr:visualization:overlaySpectra:badInput');
        end

        function testOverlay_xlimOverrideApplied(testCase)
            arr = {testCase.FTData};
            ax  = nmr.visualization.overlaySpectra(arr, 'Visible', 'off', 'XLim', [0, 5]);
            testCase.verifyEqual(ax.XLim, [0, 5], 'AbsTol', 1e-6);
        end

        function testOverlay_normExclude_doesNotError(testCase)
            % NormExclude オプションをつけても正常終了すること (P4 新オプション)
            arr = {testCase.FTData, testCase.FTData};
            testCase.verifyWarningFree( ...
                @() nmr.visualization.overlaySpectra(arr, 'Visible', 'off', ...
                    'Normalize', true, 'NormExclude', [4.2 5.2]));
        end

        function testOverlay_ylimFraction_clipsAxis(testCase)
            % YLimFraction=0.5 → Y 軸上限が指定前より小さくなること (P4 新オプション)
            arr = {testCase.FTData, testCase.FTData};
            ax_noclip = nmr.visualization.overlaySpectra(arr, 'Visible', 'off', 'Normalize', true);
            yl_full   = ax_noclip.YLim(2);
            close(ax_noclip.Parent);
            ax_clip = nmr.visualization.overlaySpectra(arr, 'Visible', 'off', ...
                'Normalize', true, 'YLimFraction', 0.5);
            yl_clip = ax_clip.YLim(2);
            testCase.verifyLessThan(yl_clip, yl_full + 1e-9);
            close(ax_clip.Parent);
        end
    end

    % ==============================================================
    %  exportFigure
    % ==============================================================
    methods (Test)
        function testExport_pngFileCreated(testCase)
            ax  = nmr.visualization.plotSpectrum1D(testCase.FTData, 'Visible', 'off');
            fig = ancestor(ax, 'figure');
            dir_ = tempdir;
            out  = nmr.visualization.exportFigure(fig, fullfile(dir_, 'test_export_unit.png'));
            info = dir(out);
            testCase.verifyNotEmpty(info, 'PNG file should exist after export');
            testCase.verifyGreaterThan(info.bytes, 0, 'PNG file should not be empty');
            delete(out);
        end

        function testExport_returnsCorrectPath(testCase)
            ax   = nmr.visualization.plotSpectrum1D(testCase.FTData, 'Visible', 'off');
            fig  = ancestor(ax, 'figure');
            dir_ = tempdir;
            base = fullfile(dir_, 'test_export_path');
            out  = nmr.visualization.exportFigure(fig, base, 'Format', 'png');
            testCase.verifyEqual(out, [base '.png']);
            delete(out);
        end

        function testExport_formatOverridesPng(testCase)
            ax  = nmr.visualization.plotSpectrum1D(testCase.FTData, 'Visible', 'off');
            fig = ancestor(ax, 'figure');
            dir_ = tempdir;
            % Pass a .png path but override to csv — result should be .csv
            out = nmr.visualization.exportFigure(fig, ...
                fullfile(dir_, 'test_override'), 'Format', 'csv');
            testCase.verifyTrue(endsWith(out, '.csv'), ...
                'Output should have .csv extension when Format=''csv''');
            info = dir(out);
            testCase.verifyNotEmpty(info);
            delete(out);
        end

        function testExport_csvContainsHeader(testCase)
            ax  = nmr.visualization.plotSpectrum1D(testCase.FTData, 'Visible', 'off');
            dir_ = tempdir;
            out  = nmr.visualization.exportFigure(ax, ...
                fullfile(dir_, 'test_spectrum.csv'), 'Format', 'csv');
            fid_ = fopen(out, 'r');
            firstLine = fgetl(fid_);
            fclose(fid_);
            testCase.verifyTrue(contains(firstLine, 'ppm'), ...
                'CSV header should contain ''ppm''');
            delete(out);
        end

        function testExport_csvRowCountMatchesData(testCase)
            d   = testCase.FTData;
            ax  = nmr.visualization.plotSpectrum1D(d, 'Visible', 'off');
            dir_ = tempdir;
            out  = nmr.visualization.exportFigure(ax, ...
                fullfile(dir_, 'test_rows.csv'), 'Format', 'csv');
            T = readtable(out);
            testCase.verifyEqual(size(T, 1), numel(d.spec.ppm));
            delete(out);
        end

        function testExport_pdfFileCreated(testCase)
            ax  = nmr.visualization.plotSpectrum1D(testCase.FTData, 'Visible', 'off');
            fig = ancestor(ax, 'figure');
            dir_ = tempdir;
            out  = nmr.visualization.exportFigure(fig, ...
                fullfile(dir_, 'test_export_unit.pdf'), 'Format', 'pdf');
            info = dir(out);
            testCase.verifyNotEmpty(info, 'PDF file should exist after export');
            testCase.verifyGreaterThan(info.bytes, 0, 'PDF file should not be empty');
            delete(out);
        end

        function testExport_axesHandleAccepted(testCase)
            ax   = nmr.visualization.plotSpectrum1D(testCase.FTData, 'Visible', 'off');
            dir_ = tempdir;
            out  = nmr.visualization.exportFigure(ax, fullfile(dir_, 'test_ax_handle.png'));
            info = dir(out);
            testCase.verifyNotEmpty(info);
            delete(out);
        end

        function testExport_errorOnBadHandle(testCase)
            testCase.verifyError( ...
                @() nmr.visualization.exportFigure(999, tempname), ...
                'nmr:visualization:exportFigure:badHandle');
        end
    end

    % ==============================================================
    %  Phase 4: publication Style
    % ==============================================================
    methods (Test)
        function testSpectrum_publicationAxesLineWidth(testCase)
            % Style='publication' must set axes LineWidth to 1.5
            ax = nmr.visualization.plotSpectrum1D(testCase.FTData, ...
                'Visible', 'off', 'Style', 'publication');
            testCase.verifyEqual(ax.LineWidth, 1.5, 'AbsTol', 1e-9, ...
                'Axes LineWidth should be 1.5 in publication style.');
        end

        function testSpectrum_publicationSpectrumLineWidth(testCase)
            % Spectrum line should be 1.0pt in publication style
            ax    = nmr.visualization.plotSpectrum1D(testCase.FTData, ...
                'Visible', 'off', 'Style', 'publication');
            lines = findall(ax, 'Type', 'line');
            lw    = lines(end).LineWidth;   % lines stored newest-first
            testCase.verifyEqual(lw, 1.0, 'AbsTol', 1e-9, ...
                'Spectrum line LineWidth should be 1.0 in publication style.');
        end

        function testSpectrum_publicationGridOff(testCase)
            ax = nmr.visualization.plotSpectrum1D(testCase.FTData, ...
                'Visible', 'off', 'Style', 'publication');
            testCase.verifyTrue(strcmpi(char(ax.XGrid), 'off'), ...
                'XGrid should be off in publication style.');
            testCase.verifyTrue(strcmpi(char(ax.YGrid), 'off'), ...
                'YGrid should be off in publication style.');
        end

        function testExport_publicationStyleModifiesAxes(testCase)
            % exportFigure Style='publication' should set axes LineWidth=1.5
            ax  = nmr.visualization.plotSpectrum1D(testCase.FTData, 'Visible', 'off');
            fig = ancestor(ax, 'figure');
            dir_ = tempdir;
            out  = nmr.visualization.exportFigure(fig, ...
                fullfile(dir_, 'test_pub.png'), 'Style', 'publication');
            info = dir(out);
            testCase.verifyNotEmpty(info, 'PNG should be created with publication style.');
            testCase.verifyEqual(ax.LineWidth, 1.5, 'AbsTol', 1e-9, ...
                'Axes LineWidth should be 1.5 after publication export.');
            delete(out);
        end
    end

    % ==============================================================
    %  interactivePhase: error guards (headless)
    % ==============================================================
    methods (Test)
        function testInteractivePhase_errorIfNotFT(testCase)
            testCase.verifyError( ...
                @() nmr.processing.interactivePhase(testCase.RawData), ...
                'nmr:processing:interactivePhase:notFT');
        end
    end

    % ==============================================================
    %  plotQNMR
    % ==============================================================
    methods (Test)

        function testQNMR_returnsFigure(testCase)
            % plotQNMR は figure handle を返すこと
            fig = nmr.visualization.plotQNMR(testCase.QNMRData, 'Visible', 'off');
            testCase.verifyClass(fig, 'matlab.ui.Figure');
        end

        function testQNMR_errorIfNotFT(testCase)
            % FT 未済みデータはエラーになること
            testCase.verifyError( ...
                @() nmr.visualization.plotQNMR(testCase.RawData, 'Visible', 'off'), ...
                'nmr:visualization:plotQNMR:notFT');
        end

        function testQNMR_errorIfNoRegions(testCase)
            % quant.regions がない場合はエラーになること
            testCase.verifyError( ...
                @() nmr.visualization.plotQNMR(testCase.FTData, 'Visible', 'off'), ...
                'nmr:visualization:plotQNMR:noRegions');
        end

        function testQNMR_visibleOff(testCase)
            % Visible='off' 指定時に figure が非表示であること
            fig = nmr.visualization.plotQNMR(testCase.QNMRData, 'Visible', 'off');
            testCase.verifyEqual(lower(char(fig.Visible)), 'off');
        end

        function testQNMR_showIntCurveFalse_noError(testCase)
            % ShowIntCurve=false でもエラーなく動作すること
            fig = nmr.visualization.plotQNMR(testCase.QNMRData, ...
                'Visible', 'off', 'ShowIntCurve', false);
            testCase.verifyClass(fig, 'matlab.ui.Figure');
        end

    end
end
