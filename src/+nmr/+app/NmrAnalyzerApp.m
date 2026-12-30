classdef NmrAnalyzerApp < matlab.apps.App

    % Used to locate and load the app's XML configuration file
    properties (Access = public, Constant)
        AppConfigFilename = './NmrAnalyzerApp.xml'; % File path to the app configuration file containing component layout and settings
    end

    % Properties that correspond to app components
    properties (Access = public)
        NMRAnalyzerApp                  matlab.ui.Figure
        StatusLabel                     matlab.ui.control.Label
        NmrTabGroup                     matlab.ui.container.TabGroup
        LoadTab                         matlab.ui.container.Tab
        PathField                       matlab.ui.control.TextArea
        BrowseButton                    matlab.ui.control.Button
        LoadButton                      matlab.ui.control.Button
        ReloadButton                    matlab.ui.control.Button
        MetaArea                        matlab.ui.control.TextArea
        MetadataLabel                   matlab.ui.control.Label
        PathLabel                       matlab.ui.control.Label
        FidTab                          matlab.ui.container.Tab
        ZfField                         matlab.ui.control.NumericEditField
        AutoFftButton                   matlab.ui.control.Button
        FftOnlyButton                   matlab.ui.control.Button
        ZerofillfactorLabel             matlab.ui.control.Label
        LbSlider                        matlab.ui.control.Slider
        LbLabel                         matlab.ui.control.Label
        LinebroadeningHzLabel           matlab.ui.control.Label
        WinDrop                         matlab.ui.control.DropDown
        WindowfunctionLabel             matlab.ui.control.Label
        SpectrumPhaseTab                matlab.ui.container.Tab
        AutoPhaseBtn                    matlab.ui.control.Button
        Ph1Slider                       matlab.ui.control.Slider
        ph1firstorderphaseLabel         matlab.ui.control.Label
        Ph1Label                        matlab.ui.control.Label
        Ph0Slider                       matlab.ui.control.Slider
        Ph0Label                        matlab.ui.control.Label
        ph0zeroorderphaseLabel          matlab.ui.control.Label
        BaselineTab                     matlab.ui.container.Tab
        ApplyBlBtn                      matlab.ui.control.Button
        DegField                        matlab.ui.control.NumericEditField
        DegreeLabel                     matlab.ui.control.Label
        BlDrop                          matlab.ui.control.DropDown
        CorrectionmethodLabel           matlab.ui.control.Label
        PeaksExportTab                  matlab.ui.container.Tab
        ExpJsonBtn                      matlab.ui.control.Button
        ExpPngBtn                       matlab.ui.control.Button
        ExportLabel                     matlab.ui.control.Label
        PickBtn                         matlab.ui.control.Button
        PromField                       matlab.ui.control.NumericEditField
        Minprominencefraction01Label    matlab.ui.control.Label
        UIAxes                          matlab.ui.control.UIAxes
    end

    properties (Access = private)
        nmrData      struct = struct()
        rawNmrData   struct = struct()
        phaseRef     struct = struct()
        analysisSteps cell = {}   % baseline and peak steps applied after phaseRef
        unlockedTabs struct = struct('load',true,'fid',false,'spectrum',false,'baseline',false,'peaks',false)
    end
    methods (Access = private)
        % ── Tab guard ──────────────────────────────────────────────────────────────
        function key = tabTitleToKey(~, title)
            switch title
                case 'Load',           key = 'load';
                case 'FID',            key = 'fid';
                case 'Spectrum/Phase', key = 'spectrum';
                case 'Baseline',       key = 'baseline';
                case 'Peaks/Export',   key = 'peaks';
                otherwise,             key = '';
            end
        end

        function setTabUnlocked(app, tabName, tf)
            app.unlockedTabs.(tabName) = tf;
        end

        % ── Status bar ─────────────────────────────────────────────────────────────
        function setStatus(app, msg, isError)
            if nargin < 3, isError = false; end
            app.StatusLabel.Text = msg;
            if isError
                app.StatusLabel.FontColor = [0.8 0.1 0.1];
            else
                app.StatusLabel.FontColor = [0.2 0.2 0.2];
            end
            drawnow;
        end

        % ── Error handler ──────────────────────────────────────────────────────────
        function handleError(app, ME, severity)
            if nargin < 3, severity = 'fatal'; end
            setStatus(app, ['ERROR: ' ME.message], true);
            nmr.util.log.err('%s: %s', ME.identifier, ME.message);
            if strcmp(severity, 'fatal')
                % Lock all tabs after Load
                tabs = {'fid','spectrum','baseline','peaks'};
                for i = 1:numel(tabs)
                    app.unlockedTabs.(tabs{i}) = false;
                end
            end
        end

        % ── UI reset after load ────────────────────────────────────────────────────
        function resetUI(app, nmrData)
            nucleus = '';
            if isfield(nmrData, 'params') && isfield(nmrData.params, 'nucleus')
                nucleus = nmrData.params.nucleus;
            end
            lb = nmr.processing.defaultLineBroadening(nucleus);
            app.WinDrop.Value    = 'em';
            app.LbSlider.Value   = lb;
            app.LbLabel.Text     = sprintf('%.2f Hz', lb);
            app.ZfField.Value    = 2;
            resetPhaseControls(app);
            % Only the 2-D plots set a title, so the last one would stay
            title(app.UIAxes, '');
        end

        % ── Axes settings that a plot changes and cla keeps ────────────────────────
        function resetAxesStyle(app)
            ax = app.UIAxes;
            ax.LineWidth    = 0.5;            % the 1-D spectrum draws it thicker
            ax.XLimitMethod = 'tickaligned';  % contour switches all three to tight
            ax.YLimitMethod = 'tickaligned';
            ax.ZLimitMethod = 'tickaligned';
        end

        % ── Clear after a failed load ──────────────────────────────────────────────
        function clearData(app)
            app.nmrData       = struct();
            app.rawNmrData    = struct();
            app.phaseRef      = struct();
            app.analysisSteps = {};
            app.MetaArea.Value = {''};
            ax = app.UIAxes;
            cla(ax);
            resetAxesStyle(app);
            title(ax, '');
            xlabel(ax, '');
            ylabel(ax, '');
            ax.XDir     = 'normal';
            ax.YDir     = 'normal';
            ax.XLimMode = 'auto';
            ax.YLimMode = 'auto';
        end

        % ── Phase controls ─────────────────────────────────────────────────────────
        function resetPhaseControls(app)
            % A new FFT starts from zero phase
            app.Ph0Slider.Value  = 0;
            app.Ph1Slider.Value  = 0;
            app.Ph0Label.Text    = '+0.0°';
            app.Ph1Label.Text    = '+0.0°';
        end

        % ── 2D gray-out ────────────────────────────────────────────────────────────
        function apply2DGrayOut(app, nmrData)
            is2D = isfield(nmrData,'raw') && nmrData.raw.dim == 2;
            onOff2D = 'on';
            if is2D, onOff2D = 'off'; end

            app.Ph0Slider.Enable = onOff2D;
            app.Ph1Slider.Enable = onOff2D;

            if is2D
                autoOk = nmr.util.isVerified2D(nmrData);
            else
                autoOk = true;
            end
            app.AutoPhaseBtn.Enable  = 'on';
            app.AutoPhaseBtn.Tooltip = '';
            if ~autoOk
                app.AutoPhaseBtn.Enable  = 'off';
                app.AutoPhaseBtn.Tooltip = 'Not verified for this experiment type (see compatibility_matrix.md)';
            end

            app.BlDrop.Enable     = onOff2D;
            app.ApplyBlBtn.Enable = onOff2D;
            app.PickBtn.Enable    = onOff2D;
        end
        % ── FID tab: render FID ────────────────────────────────────────────
        function renderFid(app, nmrData)
            ax = app.UIAxes;
            cla(ax);
            resetAxesStyle(app);
            ax.XDir     = 'normal';
            ax.YDir     = 'normal';
            ax.XLimMode = 'auto';
            ax.YLimMode = 'auto';
            if nmrData.raw.dim == 1
                nmr.visualization.plotFid(nmrData, 'Parent', ax);
            else
                nmr.app.plotFidRow(nmrData, ax);
            end
        end

        % ── FID tab: shared post-FFT update ───────────────────────────────
        function onAutoApply(app)
            if isempty(fieldnames(app.rawNmrData)), return; end
            winFunc = app.WinDrop.Value;
            lb      = app.LbSlider.Value;
            zf      = app.ZfField.Value;
            try
                nmrData = nmr.processing.processFid(app.rawNmrData, winFunc, lb, zf);
                app.nmrData  = nmrData;
                app.analysisSteps = {};
                app.phaseRef = nmrData;
                resetPhaseControls(app);
                setTabUnlocked(app, 'spectrum', true);
                setTabUnlocked(app, 'baseline', true);
                setTabUnlocked(app, 'peaks', nmrData.raw.dim == 2);
                apply2DGrayOut(app, nmrData);
                renderSpectrum(app, nmrData);
                if nmrData.raw.dim == 2
                    setStatus(app, sprintf('2D FFT done — win=%s lb=%.2fHz ZF×%d (F2)', ...
                        winFunc, lb, zf));
                else
                    setStatus(app, sprintf('FFT done — win=%s lb=%.2fHz ZF×%d', ...
                        winFunc, lb, zf));
                end
            catch ME
                handleError(app, ME, 'fatal');
            end
        end

        % ── Spectrum render helper ─────────────────────────────────────────
        function renderSpectrum(app, nmrData)
            ax = app.UIAxes;
            resetAxesStyle(app);
            if nmrData.raw.dim == 1
                hasPeaks = isfield(nmrData,'peaks') && isfield(nmrData.peaks,'ppm') && ...
                    ~isempty(nmrData.peaks.ppm);
                nmr.visualization.plotSpectrum1D(nmrData, 'Parent', ax, ...
                    'PeakAnnot', hasPeaks, ...
                    'PeakAnnotMinSpacing', 0.15, ...
                    'PeakAnnotMaxN', 8);
            else
                % 2D: downsample for display speed, full data kept in app.nmrData (M6-8)
                dispData = nmr.app.downsampleForDisplay(nmrData, 4096, 256);
                nmr.visualization.plotContour2D(dispData, 'Parent', ax);
            end
        end

        % ── WinDrop changed ────────────────────────────────────────────────
        function WinDropValueChanged(app, event)
            if isempty(fieldnames(app.rawNmrData)), return; end
            onAutoApply(app);
        end

        % ── LbSlider: live preview (dragging) ─────────────────────────────
        function LbSliderValueChanging(app, event)
            if isempty(fieldnames(app.rawNmrData)), return; end
            lb = event.Value;
            app.LbLabel.Text = sprintf('%.2f Hz', lb);
            if ~isfield(app.rawNmrData,'raw') || app.rawNmrData.raw.dim ~= 1, return; end
            try
                nmrData = nmr.processing.processFid(app.rawNmrData, app.WinDrop.Value, lb, app.ZfField.Value);
                app.nmrData  = nmrData;
                app.analysisSteps = {};
                app.phaseRef = nmrData;
                resetPhaseControls(app);
                setTabUnlocked(app, 'peaks', false);
                renderSpectrum(app, nmrData);
            catch
                % silently ignore during drag
            end
        end

        % ── LbSlider: commit (released) ───────────────────────────────────
        function LbSliderValueChanged(app, event)
            if isempty(fieldnames(app.rawNmrData)), return; end
            app.LbLabel.Text = sprintf('%.2f Hz', app.LbSlider.Value);
            onAutoApply(app);
        end

        % ── ZfField changed ───────────────────────────────────────────────
        function ZfFieldValueChanged(app, event)
            if isempty(fieldnames(app.rawNmrData)), return; end
            onAutoApply(app);
        end

        % ── FFT only button ───────────────────────────────────────────────
        function FftOnlyButtonPushed(app, event)
            if isempty(fieldnames(app.rawNmrData)), return; end
            try
                nmrData = nmr.processing.transformFid(app.rawNmrData);
                app.nmrData  = nmrData;
                app.analysisSteps = {};
                app.phaseRef = nmrData;
                resetPhaseControls(app);
                setTabUnlocked(app, 'spectrum', true);
                setTabUnlocked(app, 'baseline', true);
                setTabUnlocked(app, 'peaks', nmrData.raw.dim == 2);
                apply2DGrayOut(app, nmrData);
                renderSpectrum(app, nmrData);
                if nmrData.raw.dim == 2
                    setStatus(app, '2D FFT done (F2+F1, no apodization)');
                else
                    setStatus(app, 'FFT only (no window applied)');
                end
            catch ME
                handleError(app, ME, 'fatal');
            end
        end

        % ── Auto FFT defaults button ──────────────────────────────────────
        function AutoFftButtonPushed(app, event)
            if isempty(fieldnames(app.rawNmrData)), return; end
            nucleus = '';
            if isfield(app.rawNmrData,'params') && isfield(app.rawNmrData.params,'nucleus')
                nucleus = app.rawNmrData.params.nucleus;
            end
            lb = nmr.processing.defaultLineBroadening(nucleus);
            app.WinDrop.Value   = 'em';
            app.LbSlider.Value  = lb;
            app.LbLabel.Text    = sprintf('%.2f Hz', lb);
            app.ZfField.Value   = 2;
            onAutoApply(app);
        end
        % ── [Spectrum/Phase] ph0 live preview ────────────────────────────────────
        function Ph0SliderValueChanging(app, event)
            app.Ph0Label.Text = sprintf('%+.1f°', event.Value);
            if isempty(fieldnames(app.nmrData)), return; end
            if ~isfield(app.nmrData,'raw') || app.nmrData.raw.dim ~= 1, return; end
            if ~app.nmrData.proc.isFT, return; end
            if isempty(fieldnames(app.phaseRef)), return; end
            try
                tmp = nmr.processing.setPhase(app.phaseRef, event.Value, app.Ph1Slider.Value);
                tmp = nmr.app.replayAnalysis(tmp, app.analysisSteps);
                xlimBefore = app.UIAxes.XLim;
                renderSpectrum(app, tmp);
                app.UIAxes.XLim = xlimBefore;   
            catch
                % Silently skip live-update errors during drag
            end
        end

        % ── [Spectrum/Phase] ph0 commit ───────────────────────────────────────────
        function Ph0SliderValueChanged(app, event)
            app.Ph0Label.Text = sprintf('%+.1f°', event.Value);
            commitPhase(app);
        end

        % ── [Spectrum/Phase] ph1 live preview ────────────────────────────────────
        function Ph1SliderValueChanging(app, event)
            app.Ph1Label.Text = sprintf('%+.1f°', event.Value);
            if isempty(fieldnames(app.nmrData)), return; end
            if ~isfield(app.nmrData,'raw') || app.nmrData.raw.dim ~= 1, return; end
            if ~app.nmrData.proc.isFT, return; end
            if isempty(fieldnames(app.phaseRef)), return; end
            try
                tmp = nmr.processing.setPhase(app.phaseRef, app.Ph0Slider.Value, event.Value);
                tmp = nmr.app.replayAnalysis(tmp, app.analysisSteps);
                xlimBefore = app.UIAxes.XLim;
                renderSpectrum(app, tmp);
                app.UIAxes.XLim = xlimBefore;   
            catch
            end
        end

        % ── [Spectrum/Phase] ph1 commit ───────────────────────────────────────────
        function Ph1SliderValueChanged(app, event)
            app.Ph1Label.Text = sprintf('%+.1f°', event.Value);
            commitPhase(app);
        end

        % ── [Spectrum/Phase] commit phase to nmrData ──────────────────────────────
        function commitPhase(app)
            if isempty(fieldnames(app.nmrData)), return; end
            if ~app.nmrData.proc.isFT, return; end
            if isempty(fieldnames(app.phaseRef)), return; end
            try
                nmrData = nmr.processing.setPhase(app.phaseRef, app.Ph0Slider.Value, app.Ph1Slider.Value);
                app.phaseRef = nmrData;   % new base for next drag session
                nmrData = nmr.app.replayAnalysis(nmrData, app.analysisSteps);
                app.nmrData  = nmrData;
                renderSpectrum(app, nmrData);
            catch ME
                handleError(app, ME, 'warning');
            end
        end

        % ── [Spectrum/Phase] Auto Phase button ────────────────────────────────────
        function AutoPhaseBtnButtonPushed(app, event)
            if isempty(fieldnames(app.nmrData)), return; end
            if ~app.nmrData.proc.isFT, return; end
            setStatus(app, 'Running auto phase ...');
            drawnow;
            try
                nmrData = nmr.processing.autoPhase(app.phaseRef);
                app.Ph0Slider.Value = nmrData.proc.ph0;
                app.Ph1Slider.Value = nmrData.proc.ph1;
                app.Ph0Label.Text   = sprintf('%+.1f°', nmrData.proc.ph0);
                app.Ph1Label.Text   = sprintf('%+.1f°', nmrData.proc.ph1);
                app.phaseRef = nmrData;   % update base after autoPhase
                nmrData = nmr.app.replayAnalysis(nmrData, app.analysisSteps);
                app.nmrData  = nmrData;
                renderSpectrum(app, nmrData);
                setStatus(app, sprintf('Auto phase done: ph0=%.1f°  ph1=%.1f°', ...
                    nmrData.proc.ph0, nmrData.proc.ph1));
            catch ME
                handleError(app, ME, 'warning');
            end
        end
        % ── [Baseline] ────────────────────────────────────────────────────────
        function ApplyBlBtnButtonPushed(app, event)
            % Apply baseline correction with current settings.
            nmrData = app.nmrData;
            if isempty(fieldnames(nmrData)), return; end
            if ~isfield(nmrData,'proc') || ~nmrData.proc.isFT, return; end

            method = app.BlDrop.Value;
            degree = round(app.DegField.Value);
            % correctBaseline names the polynomial method 'poly'
            internalMethod = strrep(method, 'polynomial', 'poly');

            setStatus(app, sprintf('Applying baseline correction (%s) ...', method));
            drawnow;
            try
                nmrData = nmr.processing.correctBaseline(nmrData, ...
                    'method', internalMethod, 'degree', degree);
                app.nmrData = nmrData;
                app.analysisSteps{end+1} = {'correctBaseline', ...
                    'method', internalMethod, 'degree', degree};

                setTabUnlocked(app, 'peaks', true);

                renderSpectrum(app, nmrData);
                setStatus(app, sprintf('Baseline corrected (method=%s)', method));
            catch ME
                handleError(app, ME, 'warning');
            end
        end
        % ── [Peaks/Export] ────────────────────────────────────────────────────────
        function onPickPeaks(app, event)          
            nmrData = app.nmrData;
            if isempty(fieldnames(nmrData)), return; end
            if ~isfield(nmrData,'proc') || ~nmrData.proc.isFT, return; end
            prom = app.PromField.Value;
            setStatus(app, 'Picking peaks ...');
            drawnow;
            try
                nmrData = nmr.processing.pickPeaks(nmrData, 'minProm', prom);
                app.nmrData = nmrData;
                app.analysisSteps{end+1} = {'pickPeaks', 'minProm', prom};
                renderSpectrum(app, nmrData);
                nPeaks = numel(nmrData.peaks.ppm);
                setStatus(app, sprintf('Peak picking done: %d peaks found', nPeaks));
            catch ME
                handleError(app, ME, 'warning');
            end
        end

        function onExportPng(app, event)          
            nmrData = app.nmrData;
            if isempty(fieldnames(nmrData)), return; end
            defName = nmr.app.exportBaseName(nmrData, 'png');
            [f, p] = uiputfile({'*.png','PNG Image (*.png)'}, ...
                'Export spectrum PNG', defName);
            if isequal(f, 0), return; end
            try
                exportgraphics(app.UIAxes, fullfile(p, f), 'Resolution', 300);
                setStatus(app, sprintf('PNG exported: %s', fullfile(p, f)));
            catch ME
                handleError(app, ME, 'warning');
            end
        end

        function onExportJson(app, event)         
            nmrData = app.nmrData;
            if isempty(fieldnames(nmrData)), return; end
            defName = nmr.app.exportBaseName(nmrData, 'json');
            [f, p] = uiputfile({'*.json','JSON File (*.json)'}, ...
                'Export nmrData JSON', defName);
            if isequal(f, 0), return; end
            try
                nmr.io.exportJson(nmrData, fullfile(p, f));
                setStatus(app, sprintf('JSON exported: %s', fullfile(p, f)));
            catch ME
                handleError(app, ME, 'warning');
            end
        end

    end

    % Callbacks that handle component events
    methods

        % Code that executes after component creation
        function startupFcn(app)
            % Initialise tab guard state (all tabs except Load are locked)
            app.unlockedTabs = struct('load', true, 'fid', false, ...
                'spectrum', false, 'baseline', false, 'peaks', false);
            % Apply 2D gray-out for initial state (no data)
            % Tab group SelectionChanged is handled by NmrTabGroupSelectionChanged
        end

        % Selection change function: NmrTabGroup
        function NmrTabGroupSelectionChanged(app, event)
            key = tabTitleToKey(app, event.NewValue.Title);
            if ~isempty(key) && ~strcmp(key, 'load')
                if ~app.unlockedTabs.(key)
                    if ~isempty(event.OldValue)
                        app.NmrTabGroup.SelectedTab = event.OldValue;
                    else
                        app.NmrTabGroup.SelectedTab = app.LoadTab;
                    end
                    setStatus(app, ...
                        sprintf('Complete previous steps before accessing [%s].', ...
                        event.NewValue.Title), true);
                    return;
                end
            end
    % Re-render when switching tabs
    if isempty(fieldnames(app.nmrData)), return; end
    switch event.NewValue.Title
        case 'FID'
            renderFid(app, app.nmrData);
        case {'Spectrum/Phase', 'Baseline', 'Peaks/Export'}
            if isfield(app.nmrData,'proc') && isfield(app.nmrData.proc,'isFT') ...
                    && app.nmrData.proc.isFT
                renderSpectrum(app, app.nmrData);
            end
    end
        end

        % Button pushed function: BrowseButton
        function BrowseButtonPushed(app, event)
                choice = questdlg('Select data source type:', 'Browse NMR data', ...
                    'File (.jdf / .jdx)', 'Folder (Bruker / Varian)', 'File (.jdf / .jdx)');
                if isempty(choice), return; end
                if strcmp(choice, 'File (.jdf / .jdx)')
                    [f, p] = uigetfile( ...
                        {'*.jdf;*.jdx;*.dx', 'NMR Files (*.jdf,*.jdx,*.dx)'; ...
                        '*.*', 'All Files (*.*)'}, 'Select NMR file');
                    if ~isequal(f, 0)
                        app.PathField.Value = fullfile(p, f);
                    end
                else
                    p = uigetdir('', 'Select NMR data folder (Bruker / Varian)');
                    if ~isequal(p, 0)
                        app.PathField.Value = p;
                    end
                end
        end

        % Button pushed function: LoadButton
        function LoadButtonPushed(app, event)
            val = app.PathField.Value;
            if iscell(val), val = strjoin(val, ''); end
            dataPath = strtrim(val);
            if isempty(dataPath)
                setStatus(app, 'Please enter or browse to a data path.', true);
                return;
            end
            setStatus(app, sprintf('Loading: %s ...', dataPath));
            try
                nmrData = nmr.io.loadAuto(dataPath);
                app.rawNmrData = nmrData;
                app.nmrData    = nmrData;
                app.phaseRef   = struct();
                app.analysisSteps = {};

                resetUI(app, nmrData);
                setTabUnlocked(app, 'spectrum', false);
                setTabUnlocked(app, 'baseline', false);
                setTabUnlocked(app, 'peaks',    false);
                apply2DGrayOut(app, nmrData);
                app.MetaArea.Value = {nmr.app.formatMetadata(nmrData)};

                setTabUnlocked(app, 'fid', true);
                renderFid(app, nmrData);
                setStatus(app, sprintf('Loaded: %s [%s %s %dD]', ...
                    dataPath, nmrData.info.vendor, nmrData.params.nucleus, nmrData.raw.dim));
            catch ME
                clearData(app);
                handleError(app, ME, 'fatal');
            end
        end

        % Button pushed function: ReloadButton
        function ReloadButtonPushed(app, event)
            LoadButtonPushed(app, event);
        end

        % Value changed function: WinDrop
        function WinDropValueChanged2(app, event)
            WinDropValueChanged(app, event);
        end

        % Value changed function: LbSlider
        function LbSliderValueChanged2(app, event)
            LbSliderValueChanged(app, event);
        end

        % Button pushed function: FftOnlyButton
        function FftOnlyButtonPushed2(app, event)
           FftOnlyButtonPushed(app, event); 
        end

        % Value changed function: ZfField
        function ZfFieldValueChanged2(app, event)
            ZfFieldValueChanged(app, event); 
        end

        % Button pushed function: AutoFftButton
        function AutoFftButtonPushed2(app, event)
            AutoFftButtonPushed(app, event);
        end

        % Value changing function: LbSlider
        function LbSliderValueChanging2(app, event)
            LbSliderValueChanging(app, event);            
        end

        % Value changed function: Ph0Slider
        function Ph0SliderValueChanged2(app, event)
            Ph0SliderValueChanged(app, event);           
        end

        % Value changing function: Ph0Slider
        function Ph0SliderValueChanging2(app, event)
            Ph0SliderValueChanging(app, event);
        end

        % Value changing function: Ph1Slider
        function Ph1SliderValueChanging2(app, event)
            Ph1SliderValueChanging(app, event);
        end

        % Value changed function: Ph1Slider
        function Ph1SliderValueChanged2(app, event)
            Ph1SliderValueChanged(app, event);
        end

        % Button pushed function: AutoPhaseBtn
        function AutoPhaseBtnButtonPushed2(app, event)
            AutoPhaseBtnButtonPushed(app, event);
        end

        % Button pushed function: ApplyBlBtn
        function ApplyBlBtnButtonPushed2(app, event)
            ApplyBlBtnButtonPushed(app, event);
        end

        % Callback function
        function PickBtnButtonPushed(app, event)

        end

        % Callback function
        function ExpPngBtnButtonPushed(app, event)

        end

        % Callback function
        function ExpJsonBtnButtonPushed(app, event)

        end

        % Button pushed function: PickBtn
        function PickBtnButtonPushed2(app, event)
            onPickPeaks(app, event);
        end

        % Button pushed function: ExpPngBtn
        function ExpPngBtnButtonPushed2(app, event)
            onExportPng(app, event);
        end

        % Button pushed function: ExpJsonBtn
        function ExpJsonBtnButtonPushed2(app, event)
            onExportJson(app, event);
        end
    end

    % App creation
    methods (Access = public)

        % Construct app
        function app = NmrAnalyzerApp(varargin)
            app = app@matlab.apps.App(varargin{:});

            if nargout == 0
                clear app
            end
        end
    end
end