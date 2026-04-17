function nmrAppProto()
% nmrAppProto  NMR Analyzer App prototype (M6-2A)
%
% Standalone uifigure prototype with 5 tabs:
%   Load / FID / Spectrum-Phase / Baseline / Peaks-Export
%
% Validates UX flow and callback logic before .mlapp creation (M6-2C).
% All rendering is routed through the private renderSpectrum helper (A-6).
%
% Usage:
%   addpath(genpath('src'));
%   nmrAppProto
%
% State management:
%   fig.UserData.nmrData    - current nmrData struct (empty struct until loaded)
%   fig.UserData.phaseRef   - raw FFT snapshot (proc.ph0=0,ph1=0) for phase undo
%   fig.UserData.specAxes   - shared UIAxes on the right display panel
%   fig.UserData.ctrls      - struct of control handles
%   fig.UserData.tabs       - struct of tab handles
%   fig.UserData.statusLabel- bottom status bar label
%
% See also: docs/app_designer_spec.md (M6-2A),
%           nmr.io.loadAuto, nmr.util.isVerified2D

    % Ensure src/ package is on path
    addpath(genpath(fullfile(fileparts(mfilename('fullpath')), '..', 'src')));

    %% ── Figure ───────────────────────────────────────────────────────────────
    FIG_W  = 1200;  FIG_H  = 800;
    STAT_H = 24;    TAB_W  = 420;
    DISP_W = FIG_W - TAB_W;   % 780
    DISP_H = FIG_H - STAT_H;  % 776

    ss   = get(0, 'ScreenSize');  % [left bottom width height]
    figX = max(10, round((ss(3) - FIG_W) / 2));
    figY = max(30, round((ss(4) - FIG_H) / 2));
    fig = uifigure('Name',     'NMR Analyzer (proto)', ...
                   'Position', [figX figY FIG_W FIG_H], ...
                   'Resize',   'on');

    fig.UserData.nmrData      = struct();
    fig.UserData.rawNmrData   = struct();  % pristine FID for re-processing
    fig.UserData.phaseRef     = struct();
    fig.UserData.specAxes     = [];
    fig.UserData.ctrls        = struct();
    fig.UserData.tabs         = struct();
    fig.UserData.unlockedTabs = struct('fid', false, 'spectrum', false, 'baseline', false, 'peaks', false);

    %% ── Status bar ───────────────────────────────────────────────────────────
    statusLabel = uilabel(fig, ...
        'Position',           [4 0 FIG_W-4 STAT_H], ...
        'Text',               'Ready', ...
        'HorizontalAlignment','left', ...
        'FontColor',          [0.2 0.2 0.2], ...
        'BackgroundColor',    [0.94 0.94 0.94]);
    fig.UserData.statusLabel = statusLabel;

    %% ── Right display panel (shared spectrum / FID axes) ─────────────────────
    dispPanel = uipanel(fig, ...
        'Position',       [TAB_W STAT_H DISP_W DISP_H], ...
        'BorderType',     'line', ...
        'BackgroundColor',[1 1 1]);
    specAxes = uiaxes(dispPanel, 'Position', [10 10 DISP_W-20 DISP_H-20]);
    xlabel(specAxes, '');  ylabel(specAxes, '');  title(specAxes, '');
    fig.UserData.specAxes = specAxes;

    %% ── Tab group ────────────────────────────────────────────────────────────
    tg = uitabgroup(fig, 'Position', [0 STAT_H TAB_W DISP_H]);
    tg.SelectionChangedFcn = @(src,evt) onTabChanged(src, evt, fig);

    tabLoad  = uitab(tg, 'Title', 'Load');
    tabFid   = uitab(tg, 'Title', 'FID');
    tabSpec  = uitab(tg, 'Title', 'Spectrum/Phase');
    tabBl    = uitab(tg, 'Title', 'Baseline');
    tabPeaks = uitab(tg, 'Title', 'Peaks/Export');

    fig.UserData.tabs.load     = tabLoad;
    fig.UserData.tabs.fid      = tabFid;
    fig.UserData.tabs.spectrum = tabSpec;
    fig.UserData.tabs.baseline = tabBl;
    fig.UserData.tabs.peaks    = tabPeaks;

    %% ── Build tab contents ───────────────────────────────────────────────────
    buildLoadTab(tabLoad,   fig);
    buildFidTab(tabFid,     fig);
    buildSpecTab(tabSpec,   fig);
    buildBaselineTab(tabBl, fig);
    buildPeaksTab(tabPeaks, fig);

end % nmrAppProto

%%=============================================================================
%% Tab builders
%%=============================================================================

function buildLoadTab(tab, fig)
    % Path row
    uilabel(tab, 'Position', [10 726 60 20], 'Text', 'Path:');
    pathField = uieditfield(tab, 'text', ...
        'Position', [10 702 280 26], ...
        'Value',    '', ...
        'Tooltip',  'Path to NMR data: .jdf/.jdx file or Bruker/Varian folder');
    uibutton(tab, 'push', ...
        'Position',        [296 702 94 26], ...
        'Text',            'Browse...', ...
        'ButtonPushedFcn', @(s,e) onBrowse(s, e, fig, pathField));

    % Action buttons
    uibutton(tab, 'push', ...
        'Position',        [10 664 130 30], ...
        'Text',            'Load', ...
        'BackgroundColor', [0.18 0.60 0.22], ...
        'FontColor',       [1 1 1], ...
        'ButtonPushedFcn', @(s,e) onLoad(s, e, fig, pathField));
    uibutton(tab, 'push', ...
        'Position',        [150 664 130 30], ...
        'Text',            'Reload', ...
        'Tooltip',         'Reload the same path (discards all processing)', ...
        'ButtonPushedFcn', @(s,e) onReload(s, e, fig, pathField));

    % Metadata area
    uilabel(tab, 'Position', [10 628 100 20], 'Text', 'Metadata:');
    metaArea = uitextarea(tab, ...
        'Position', [10 420 390 206], ...
        'Editable', 'off', ...
        'FontName', 'Courier New', ...
        'FontSize', 11, ...
        'Value',    {'(no data loaded)'});

    fig.UserData.ctrls.pathField = pathField;
    fig.UserData.ctrls.metaArea  = metaArea;
end

% ─────────────────────────────────────────────────────────────────────────────
function buildFidTab(tab, fig)
    % Window function
    uilabel(tab, 'Position', [10 726 180 20], 'Text', 'Window function:');
    winDrop = uidropdown(tab, ...
        'Position', [10 700 200 26], ...
        'Items',    {'em', 'gm', 'sine'}, ...
        'Value',    'em');

    % Line broadening slider
    uilabel(tab, 'Position', [10 666 200 20], 'Text', 'Line broadening (Hz):');
    lbLabel = uilabel(tab, ...
        'Position',           [240 666 130 20], ...
        'Text',               '0.50 Hz', ...
        'HorizontalAlignment','right');
    lbSlider = uislider(tab, ...
        'Position',       [10 648 370 3], ...
        'Limits',         [0 20], ...
        'Value',          0.5, ...
        'MajorTicks',     [0 5 10 15 20], ...
        'MinorTicks',     [], ...
        'MajorTickLabels',{'0','5','10','15','20'});
    lbSlider.ValueChangedFcn  = @(s,e) onFidParamChanged(s, e, fig, lbLabel);
    winDrop.ValueChangedFcn   = @(s,e) onAutoApply(s, e, fig);

    % Zero fill
    uilabel(tab, 'Position', [10 588 140 20], 'Text', 'Zero fill factor:');
    zfField = uieditfield(tab, 'numeric', ...
        'Position',            [160 586 80 26], ...
        'Value',               2, ...
        'Limits',              [1 32], ...
        'LowerLimitInclusive', 'on', ...
        'UpperLimitInclusive', 'on');
    zfField.ValueChangedFcn = @(s,e) onAutoApply(s, e, fig);

    % ValueChangingFcn must be set AFTER zfField is created (closure capture)
    lbSlider.ValueChangingFcn = @(s,e) onLbLivePreview(e.Value, fig, winDrop, zfField, lbLabel);

    % Action buttons
    uibutton(tab, 'push', ...
        'Position',        [10 542 380 34], ...
        'Text',            'FFT only (skip window)', ...
        'Tooltip',         'Perform FFT without apodization or zero fill (window/lb settings ignored)', ...
        'ButtonPushedFcn', @(s,e) onFftOnly(s, e, fig));
    uibutton(tab, 'push', ...
        'Position',        [10 496 380 30], ...
        'Text',            'Auto: nucleus-default lb / em window / ZF×2 → FFT', ...
        'Tooltip',         ['Sets lb to nucleus-appropriate default (1H:0.5Hz, 13C:2Hz),' ...
                            ' Window=em (Exponential Multiplication), ZeroFill=x2,' ...
                            ' then runs FFT. Click this first if unsure.'], ...
        'BackgroundColor', [0.47 0.67 0.19], ...
        'FontColor',       [1 1 1], ...
        'ButtonPushedFcn', @(s,e) onAutoFftDefaults(s, e, fig, winDrop, lbSlider, zfField, lbLabel));

    fig.UserData.ctrls.winDrop  = winDrop;
    fig.UserData.ctrls.lbSlider = lbSlider;
    fig.UserData.ctrls.lbLabel  = lbLabel;
    fig.UserData.ctrls.zfField  = zfField;
end

% ─────────────────────────────────────────────────────────────────────────────
function buildSpecTab(tab, fig)
    % ph0 slider
    uilabel(tab, 'Position', [10 726 220 20], 'Text', 'ph0 — zero-order phase (°):');
    ph0Label = uilabel(tab, ...
        'Position',           [260 726 120 20], ...
        'Text',               '+0.0°', ...
        'HorizontalAlignment','right');
    ph0Slider = uislider(tab, ...
        'Position',       [50 706 330 3], ...
        'Limits',         [-180 180], ...
        'Value',          0, ...
        'MajorTicks',     [-180 -90 0 90 180], ...
        'MinorTicks',     [], ...
        'MajorTickLabels',{'-180','-90','0','90','180'}, ...
        'Tooltip',        'Manual phase correction not supported for 2D in this version');

    % ph1 slider
    uilabel(tab, 'Position', [10 652 240 20], 'Text', 'ph1 — first-order phase (°):');
    ph1Label = uilabel(tab, ...
        'Position',           [260 652 120 20], ...
        'Text',               '+0.0°', ...
        'HorizontalAlignment','right');
    ph1Slider = uislider(tab, ...
        'Position',       [50 630 330 3], ...
        'Limits',         [-3600 3600], ...
        'Value',          0, ...
        'MajorTicks',     [-3600 -1800 0 1800 3600], ...
        'MinorTicks',     [], ...
        'MajorTickLabels',{'-3600','-1800','0','1800','3600'}, ...
        'Tooltip',        'Manual phase correction not supported for 2D in this version');

    % Slider callbacks (1D: live via ValueChangingFcn; 2D gated inside callback)
    ph0Slider.ValueChangingFcn = @(s,e) onPh0Changing(s, e, fig, ph0Label);
    ph0Slider.ValueChangedFcn  = @(s,e) onPh0Changed(s,  e, fig, ph0Label);
    ph1Slider.ValueChangingFcn = @(s,e) onPh1Changing(s, e, fig, ph1Label);
    ph1Slider.ValueChangedFcn  = @(s,e) onPh1Changed(s,  e, fig, ph1Label);

    % Auto Phase button
    autoPhaseBtn = uibutton(tab, 'push', ...
        'Position',        [10 564 170 34], ...
        'Text',            'Auto Phase', ...
        'BackgroundColor', [0.55 0.28 0.68], ...
        'FontColor',       [1 1 1], ...
        'Tooltip',         'Not verified for this experiment type (see compatibility_matrix.md)', ...
        'ButtonPushedFcn', @(s,e) onAutoPhase(s, e, fig));

    fig.UserData.ctrls.ph0Slider    = ph0Slider;
    fig.UserData.ctrls.ph1Slider    = ph1Slider;
    fig.UserData.ctrls.ph0Label     = ph0Label;
    fig.UserData.ctrls.ph1Label     = ph1Label;
    fig.UserData.ctrls.autoPhaseBtn = autoPhaseBtn;
end

% ─────────────────────────────────────────────────────────────────────────────
function buildBaselineTab(tab, fig)
    uilabel(tab, 'Position', [10 726 160 20], 'Text', 'Correction method:');
    blDrop = uidropdown(tab, ...
        'Position', [10 700 200 26], ...
        'Items',    {'auto', 'polynomial', 'als', 'snip'}, ...
        'Value',    'auto', ...
        'Tooltip',  'Baseline correction for 2D is not available in this version');

    uilabel(tab, 'Position', [10 666 80 20], 'Text', 'Degree:');
    degField = uieditfield(tab, 'numeric', ...
        'Position', [100 664 80 26], ...
        'Value',    2, ...
        'Limits',   [0 8]);

    applyBlBtn = uibutton(tab, 'push', ...
        'Position',        [10 622 180 34], ...
        'Text',            'Apply Baseline', ...
        'BackgroundColor', [0.80 0.48 0.10], ...
        'FontColor',       [1 1 1], ...
        'Tooltip',         'Baseline correction for 2D is not available in this version', ...
        'ButtonPushedFcn', @(s,e) onCorrectBaseline(s, e, fig, blDrop, degField));

    fig.UserData.ctrls.blDrop    = blDrop;
    fig.UserData.ctrls.degField  = degField;
    fig.UserData.ctrls.applyBlBtn = applyBlBtn;
end

% ─────────────────────────────────────────────────────────────────────────────
function buildPeaksTab(tab, fig)
    % Peak detection
    uilabel(tab, 'Position', [10 726 200 20], 'Text', 'Min prominence (fraction 0-1):');
    promField = uieditfield(tab, 'numeric', ...
        'Position', [220 724 80 26], ...
        'Value',    0.02, ...
        'Limits',   [0 1]);

    pickBtn = uibutton(tab, 'push', ...
        'Position',        [10 684 160 34], ...
        'Text',            'Pick Peaks', ...
        'BackgroundColor', [0.15 0.60 0.58], ...
        'FontColor',       [1 1 1], ...
        'Tooltip',         'Peak picking for 2D is not available in this version', ...
        'ButtonPushedFcn', @(s,e) onPickPeaks(s, e, fig, promField));

    % Separator
    uilabel(tab, 'Position', [10 642 390 20], ...
        'Text',       '─── Export ──────────────────────────────', ...
        'FontWeight', 'bold', ...
        'FontColor',  [0.4 0.4 0.4]);

    expPngBtn = uibutton(tab, 'push', ...
        'Position',        [10  600 170 34], ...
        'Text',            'Export PNG', ...
        'BackgroundColor', [0.25 0.28 0.65], ...
        'FontColor',       [1 1 1], ...
        'ButtonPushedFcn', @(s,e) onExportPng(s, e, fig));

    expJsonBtn = uibutton(tab, 'push', ...
        'Position',        [190 600 170 34], ...
        'Text',            'Export JSON', ...
        'BackgroundColor', [0.25 0.28 0.65], ...
        'FontColor',       [1 1 1], ...
        'ButtonPushedFcn', @(s,e) onExportJson(s, e, fig));

    fig.UserData.ctrls.promField  = promField;
    fig.UserData.ctrls.pickBtn    = pickBtn;
    fig.UserData.ctrls.expPngBtn  = expPngBtn;
    fig.UserData.ctrls.expJsonBtn = expJsonBtn;
end

%%=============================================================================
%% Tab-change handler (update display when switching tabs)
%%=============================================================================

function onTabChanged(src, evt, fig)
    % Guard: block access to locked tabs (staged pipeline flow)
    key = tabTitleToKey(evt.NewValue.Title);
    if ~isempty(key) && ~strcmp(key, 'load')
        if ~fig.UserData.unlockedTabs.(key)
            if ~isempty(evt.OldValue)
                src.SelectedTab = evt.OldValue;
            else
                src.SelectedTab = fig.UserData.tabs.load;
            end
            setStatus(fig, ...
                sprintf('Complete previous steps before accessing [%s].', evt.NewValue.Title), true);
            return;
        end
    end

    nmrData = fig.UserData.nmrData;
    if isempty(fieldnames(nmrData)), return; end

    switch evt.NewValue.Title
        case 'FID'
            renderFid(fig, nmrData);
        case 'Spectrum/Phase'
            if isfield(nmrData,'proc') && isfield(nmrData.proc,'isFT') && nmrData.proc.isFT
                renderSpectrum(fig, nmrData);
            end
        case 'Baseline'
            if isfield(nmrData,'proc') && isfield(nmrData.proc,'isFT') && nmrData.proc.isFT
                renderSpectrum(fig, nmrData);
            end
        case 'Peaks/Export'
            if isfield(nmrData,'proc') && isfield(nmrData.proc,'isFT') && nmrData.proc.isFT
                renderSpectrum(fig, nmrData);
            end
    end
end

%%=============================================================================
%% [Load] callbacks
%%=============================================================================

function onBrowse(~, ~, fig, pathField) %#ok<INUSL>
    choice = questdlg('Select data source type:', 'Browse NMR data', ...
        'File (.jdf / .jdx)', 'Folder (Bruker / Varian)', 'File (.jdf / .jdx)');
    if isempty(choice), return; end
    if strcmp(choice, 'File (.jdf / .jdx)')
        [f, p] = uigetfile({'*.jdf;*.jdx;*.dx', 'NMR Files (*.jdf,*.jdx,*.dx)'; ...
                            '*.*', 'All Files (*.*)'}, 'Select NMR file');
        if ~isequal(f, 0)
            pathField.Value = fullfile(p, f);
        end
    else
        p = uigetdir('', 'Select NMR data folder (Bruker / Varian)');
        if ~isequal(p, 0)
            pathField.Value = p;
        end
    end
end

% ─────────────────────────────────────────────────────────────────────────────
function onLoad(~, ~, fig, pathField)
    dataPath = strtrim(pathField.Value);
    if isempty(dataPath)
        setStatus(fig, 'Please enter or browse to a data path.', true);
        return;
    end
    setStatus(fig, sprintf('Loading: %s ...', dataPath));
    drawnow;
    try
        nmrData = nmr.io.loadAuto(dataPath);
        fig.UserData.rawNmrData = nmrData;   % store pristine FID for re-processing
        fig.UserData.nmrData    = nmrData;
        fig.UserData.phaseRef   = struct();  % clear stale phase reference

        resetUI(fig, nmrData);
        fig.UserData.ctrls.metaArea.Value = {buildMetaString(nmrData)};

        % Enable FID tab and show FID
        setTabUnlocked(fig, 'fid', true);
        renderFid(fig, nmrData);

        setStatus(fig, sprintf('Loaded: %s | %s | %s | %dD | %d pts', ...
            nmrData.info.vendor, nmrData.params.nucleus, ...
            dataPath, nmrData.raw.dim, nmrData.params.npts));
    catch ME
        handleError(ME, fig, 'Severity', 'fatal');
    end
end

% ─────────────────────────────────────────────────────────────────────────────
function onReload(~, ~, fig, pathField)
    % Discard processing state and reload from path
    dataPath = strtrim(pathField.Value);
    if isempty(dataPath)
        setStatus(fig, 'No path to reload.', true);
        return;
    end
    onLoad([], [], fig, pathField);
    % Re-disable downstream tabs (Reload resets the pipeline)
    setTabUnlocked(fig, 'spectrum', false);
    setTabUnlocked(fig, 'baseline', false);
    setTabUnlocked(fig, 'peaks',    false);
    setTabUnlocked(fig, 'fid',      true);
end

%%=============================================================================
%% [FID] callbacks
%%=============================================================================

function onApplyWindow(~, ~, fig, winDrop, lbSlider, zfField)
    % Always start from pristine FID to allow re-processing with new settings
    nmrData = fig.UserData.rawNmrData;
    if isempty(fieldnames(nmrData)), return; end

    setStatus(fig, 'Applying window function and FFT ...');
    drawnow;
    try
        winType = winDrop.Value;
        lb      = lbSlider.Value;
        zfFact  = round(zfField.Value);

        nmrData = nmr.processing.applyWindow(nmrData, winType, 'lb', lb);
        nmrData = nmr.processing.zeroFill(nmrData, 'factor', zfFact);
        if nmrData.raw.dim == 2
            nmrData = nmr.processing.doFFT2D(nmrData);   % M6-8: 2D: F2+F1 FFT
        else
            nmrData = nmr.processing.doFFT(nmrData);
        end

        fig.UserData.nmrData  = nmrData;
        fig.UserData.phaseRef = nmrData;     % store raw FFT snapshot

        % Reset phase sliders (ph0/ph1 start at 0 after fresh FFT)
        fig.UserData.ctrls.ph0Slider.Value = 0;
        fig.UserData.ctrls.ph1Slider.Value = 0;
        set(fig.UserData.ctrls.ph0Label, 'Text', '+0.0°');
        set(fig.UserData.ctrls.ph1Label, 'Text', '+0.0°');

        % Enable Spectrum/Phase and Baseline tabs (staged unlock)
        setTabUnlocked(fig, 'spectrum', true);
        setTabUnlocked(fig, 'baseline', true);
        % 2D: baseline is disabled, so unlock peaks (Export) immediately (M6-8)
        if nmrData.raw.dim == 2
            setTabUnlocked(fig, 'peaks', true);
        end

        apply2DGrayOut(fig, nmrData);

        renderSpectrum(fig, nmrData);
        if nmrData.raw.dim == 2
            setStatus(fig, sprintf('2D FFT done (window=%s, lb=%.2f Hz, ZF=%dx on F2)', ...
                winType, lb, zfFact));
        else
            setStatus(fig, sprintf('FFT done (window=%s, lb=%.2f Hz, ZF=%dx)', ...
                winType, lb, zfFact));
        end
    catch ME
        handleError(ME, fig, 'Severity', 'fatal');
    end
end

% ─────────────────────────────────────────────────────────────────────────────
function onFftOnly(~, ~, fig)
    nmrData = fig.UserData.rawNmrData;
    if isempty(fieldnames(nmrData)), return; end

    setStatus(fig, 'Running FFT (no apodization) ...');
    drawnow;
    try
        if nmrData.raw.dim == 2
            nmrData = nmr.processing.doFFT2D(nmrData);   % M6-8: 2D: F2+F1 FFT
        else
            nmrData = nmr.processing.doFFT(nmrData);
        end

        fig.UserData.nmrData  = nmrData;
        fig.UserData.phaseRef = nmrData;

        fig.UserData.ctrls.ph0Slider.Value = 0;
        fig.UserData.ctrls.ph1Slider.Value = 0;
        set(fig.UserData.ctrls.ph0Label, 'Text', '+0.0°');
        set(fig.UserData.ctrls.ph1Label, 'Text', '+0.0°');

        setTabUnlocked(fig, 'spectrum', true);
        setTabUnlocked(fig, 'baseline', true);
        % 2D: baseline is disabled, so unlock peaks (Export) immediately (M6-8)
        if nmrData.raw.dim == 2
            setTabUnlocked(fig, 'peaks', true);
        end

        apply2DGrayOut(fig, nmrData);

        renderSpectrum(fig, nmrData);
        if nmrData.raw.dim == 2
            setStatus(fig, '2D FFT done (F2+F1, no apodization)');
        else
            setStatus(fig, 'FFT done (no window function applied)');
        end
    catch ME
        handleError(ME, fig, 'Severity', 'fatal');
    end
end

%%=============================================================================
%% [Spectrum/Phase] callbacks
%%=============================================================================

function onPh0Changing(~, evt, fig, ph0Label)
    % Live update label always
    set(ph0Label, 'Text', sprintf('%+.1f°', evt.Value));
    % Live spectrum preview for 1D only (A-5 XLim preservation)
    nmrData = fig.UserData.nmrData;
    if isempty(fieldnames(nmrData)), return; end
    if ~isfield(nmrData,'raw') || nmrData.raw.dim ~= 1, return; end
    if ~nmrData.proc.isFT, return; end
    phaseRef = fig.UserData.phaseRef;
    if isempty(fieldnames(phaseRef)), return; end
    try
        ph0d = evt.Value               - phaseRef.proc.ph0;
        ph1d = fig.UserData.ctrls.ph1Slider.Value - phaseRef.proc.ph1;
        tmp  = nmr.processing.correctPhase(phaseRef, ph0d, ph1d);
        xlimBefore = fig.UserData.specAxes.XLim;
        renderSpectrum(fig, tmp);
        fig.UserData.specAxes.XLim = xlimBefore;  % A-5
    catch
        % Silently skip live-update errors during drag
    end
end

function onPh0Changed(~, evt, fig, ph0Label)
    set(ph0Label, 'Text', sprintf('%+.1f°', evt.Value));
    commitPhase(fig);
end

function onPh1Changing(~, evt, fig, ph1Label)
    set(ph1Label, 'Text', sprintf('%+.1f°', evt.Value));
    nmrData = fig.UserData.nmrData;
    if isempty(fieldnames(nmrData)), return; end
    if ~isfield(nmrData,'raw') || nmrData.raw.dim ~= 1, return; end
    if ~nmrData.proc.isFT, return; end
    phaseRef = fig.UserData.phaseRef;
    if isempty(fieldnames(phaseRef)), return; end
    try
        ph0d = fig.UserData.ctrls.ph0Slider.Value - phaseRef.proc.ph0;
        ph1d = evt.Value                          - phaseRef.proc.ph1;
        tmp  = nmr.processing.correctPhase(phaseRef, ph0d, ph1d);
        xlimBefore = fig.UserData.specAxes.XLim;
        renderSpectrum(fig, tmp);
        fig.UserData.specAxes.XLim = xlimBefore;
    catch
    end
end

function onPh1Changed(~, evt, fig, ph1Label)
    set(ph1Label, 'Text', sprintf('%+.1f°', evt.Value));
    commitPhase(fig);
end

% ─────────────────────────────────────────────────────────────────────────────
function commitPhase(fig)
% Commit the current slider values as the new phase state (ValueChangedFcn).
    nmrData = fig.UserData.nmrData;
    if isempty(fieldnames(nmrData)), return; end
    if ~nmrData.proc.isFT, return; end
    phaseRef = fig.UserData.phaseRef;
    if isempty(fieldnames(phaseRef)), return; end
    try
        ph0d = fig.UserData.ctrls.ph0Slider.Value - phaseRef.proc.ph0;
        ph1d = fig.UserData.ctrls.ph1Slider.Value - phaseRef.proc.ph1;
        nmrData = nmr.processing.correctPhase(phaseRef, ph0d, ph1d);
        fig.UserData.nmrData  = nmrData;
        fig.UserData.phaseRef = nmrData;   % new base for next drag session
        renderSpectrum(fig, nmrData);
    catch ME
        handleError(ME, fig, 'Severity', 'warning');
    end
end

% ─────────────────────────────────────────────────────────────────────────────
function onAutoPhase(~, ~, fig)
    nmrData = fig.UserData.nmrData;
    if isempty(fieldnames(nmrData)), return; end
    if ~nmrData.proc.isFT, return; end
    setStatus(fig, 'Running auto phase ...');
    drawnow;
    try
        nmrData = nmr.processing.autoPhase(nmrData);

        % A-3: reflect computed values back to sliders
        fig.UserData.ctrls.ph0Slider.Value = nmrData.proc.ph0;
        fig.UserData.ctrls.ph1Slider.Value = nmrData.proc.ph1;
        set(fig.UserData.ctrls.ph0Label, 'Text', sprintf('%+.1f°', nmrData.proc.ph0));
        set(fig.UserData.ctrls.ph1Label, 'Text', sprintf('%+.1f°', nmrData.proc.ph1));

        fig.UserData.nmrData  = nmrData;
        fig.UserData.phaseRef = nmrData;   % update base after autoPhase

        renderSpectrum(fig, nmrData);
        setStatus(fig, sprintf('Auto phase done: ph0=%.1f° ph1=%.1f°', ...
            nmrData.proc.ph0, nmrData.proc.ph1));
    catch ME
        handleError(ME, fig, 'Severity', 'warning');
    end
end

%%=============================================================================
%% [Baseline] callbacks
%%=============================================================================

function onCorrectBaseline(~, ~, fig, blDrop, degField)
    nmrData = fig.UserData.nmrData;
    if isempty(fieldnames(nmrData)), return; end
    if ~nmrData.proc.isFT, return; end
    method = blDrop.Value;
    degree = round(degField.Value);
    setStatus(fig, sprintf('Applying baseline correction (%s) ...', method));
    drawnow;
    try
        nmrData = nmr.processing.correctBaseline(nmrData, ...
            'method', method, 'degree', degree);
        fig.UserData.nmrData = nmrData;

        setTabUnlocked(fig, 'peaks', true);

        renderSpectrum(fig, nmrData);
        setStatus(fig, sprintf('Baseline corrected (method=%s)', method));
    catch ME
        handleError(ME, fig, 'Severity', 'warning');
    end
end

%%=============================================================================
%% [Peaks/Export] callbacks
%%=============================================================================

function onPickPeaks(~, ~, fig, promField)
    nmrData = fig.UserData.nmrData;
    if isempty(fieldnames(nmrData)), return; end
    if ~nmrData.proc.isFT, return; end
    prom = promField.Value;
    setStatus(fig, 'Picking peaks ...');
    drawnow;
    try
        nmrData = nmr.processing.pickPeaks(nmrData, 'minProm', prom);
        fig.UserData.nmrData = nmrData;

        % Render with peak annotations (PeakAnnot via plotSpectrum1D)
        renderSpectrum(fig, nmrData);
        nPeaks = numel(nmrData.peaks.ppm);
        setStatus(fig, sprintf('Peak picking done: %d peaks found', nPeaks));
    catch ME
        handleError(ME, fig, 'Severity', 'warning');
    end
end

% ─────────────────────────────────────────────────────────────────────────────
function onExportPng(~, ~, fig)
    nmrData = fig.UserData.nmrData;
    if isempty(fieldnames(nmrData)), return; end
    defName = buildExportBaseName(nmrData, 'png');
    [f, p] = uiputfile({'*.png','PNG Image (*.png)'}, 'Export spectrum PNG', defName);
    if isequal(f, 0), return; end
    try
        exportgraphics(fig.UserData.specAxes, fullfile(p, f), 'Resolution', 300);
        setStatus(fig, sprintf('PNG exported: %s', fullfile(p, f)));
    catch ME
        handleError(ME, fig, 'Severity', 'warning');
    end
end

% ─────────────────────────────────────────────────────────────────────────────
function onExportJson(~, ~, fig)
    nmrData = fig.UserData.nmrData;
    if isempty(fieldnames(nmrData)), return; end
    defName = buildExportBaseName(nmrData, 'json');
    [f, p] = uiputfile({'*.json','JSON File (*.json)'}, 'Export nmrData JSON', defName);
    if isequal(f, 0), return; end
    try
        nmr.io.exportJson(nmrData, fullfile(p, f));
        setStatus(fig, sprintf('JSON exported: %s', fullfile(p, f)));
    catch ME
        handleError(ME, fig, 'Severity', 'warning');
    end
end

%%=============================================================================
%% Private render helpers
%%=============================================================================

function renderSpectrum(fig, nmrData)
% renderSpectrum  Central spectrum render helper (A-6).
%   Routes to plotSpectrum1D (1D) or plotContour2D in UIAxes fallback mode (2D).
%   XLim preservation is the caller's responsibility (A-5).
    ax = fig.UserData.specAxes;
    if nmrData.raw.dim == 1
        % PeakAnnot=true auto-activates when peaks field is populated
        hasPeaks = isfield(nmrData,'peaks') && isfield(nmrData.peaks,'ppm') && ...
                   ~isempty(nmrData.peaks.ppm);
        nmr.visualization.plotSpectrum1D(nmrData, 'Parent', ax, ...
            'PeakAnnot', hasPeaks, ...
            'PeakAnnotMinSpacing', 0.15, ...
            'PeakAnnotMaxN', 8);
    else
        % UIAxes fallback mode: no projections, no interactive controls (ADR-031)
        % Downsample to max 4096×256 for display performance (M6-8)
        dispData = i_downsampleForDisplay(nmrData, 4096, 256);
        nmr.visualization.plotContour2D(dispData, 'Parent', ax);
    end
end

% ─────────────────────────────────────────────────────────────────────────────
function d = i_downsampleForDisplay(nmrData, maxF2, maxF1)
% i_downsampleForDisplay  Thin display copy of nmrData (spec.data/axes only).
%   Downsamples the spectrum matrix to at most maxF2 x maxF1 points for fast
%   UIAxes rendering. The stored nmrData is NOT modified (display-only).
    d = nmrData;
    [nF2, nF1] = size(nmrData.spec.data);
    stepF2 = max(1, floor(nF2 / maxF2));
    stepF1 = max(1, floor(nF1 / maxF1));
    if stepF2 > 1 || stepF1 > 1
        idxF2 = 1:stepF2:nF2;
        idxF1 = 1:stepF1:nF1;
        d.spec.data   = nmrData.spec.data(idxF2, idxF1);
        d.spec.ppm    = nmrData.spec.ppm(idxF2);
        d.spec.hz     = nmrData.spec.hz(idxF2);
        d.spec.ppm_f1 = nmrData.spec.ppm_f1(idxF1);
        d.spec.hz_f1  = nmrData.spec.hz_f1(idxF1);
    end
end

% ─────────────────────────────────────────────────────────────────────────────
function renderFid(fig, nmrData)
% renderFid  Render FID time-domain data in the shared axes.
%   For 2D data, only the first F2 scan (row 1) is shown (C-1).
    ax = fig.UserData.specAxes;
    cla(ax);
    if nmrData.raw.dim == 1
        nmr.visualization.plotFid(nmrData, 'Parent', ax);
    else
        % 2D: display first F2 scan as representative FID (C-1)
        fid1  = nmrData.raw.fid(1, :);
        npts  = length(fid1);
        swHz  = nmrData.params.sw_hz;
        t     = (0:npts-1) / swHz;
        plot(ax, t * 1e3, real(fid1));
        xlabel(ax, 'Time (ms)');
        ylabel(ax, 'Intensity');
        title(ax, sprintf('FID — row 1 of %d (F2 dimension)', size(nmrData.raw.fid, 1)));
    end
end

%%=============================================================================
%% UI state helpers
%%=============================================================================

function resetUI(fig, nmrData)
% Reset all process-parameter controls to nucleus-specific defaults after load.
    nucleus = nmrData.params.nucleus;
    lb      = defaultLb(nucleus);

    fig.UserData.ctrls.lbSlider.Value = lb;
    set(fig.UserData.ctrls.lbLabel, 'Text', sprintf('%.2f Hz', lb));
    fig.UserData.ctrls.winDrop.Value  = 'em';
    fig.UserData.ctrls.zfField.Value  = 2;
    fig.UserData.ctrls.ph0Slider.Value = 0;
    fig.UserData.ctrls.ph1Slider.Value = 0;
    set(fig.UserData.ctrls.ph0Label, 'Text', '+0.0°');
    set(fig.UserData.ctrls.ph1Label, 'Text', '+0.0°');
    fig.UserData.ctrls.blDrop.Value   = 'auto';
    fig.UserData.ctrls.degField.Value = 2;

    % Lock downstream tabs (reset pipeline)
    setTabUnlocked(fig, 'spectrum', false);
    setTabUnlocked(fig, 'baseline', false);
    setTabUnlocked(fig, 'peaks',    false);

    % 2D gray-out (initially off — no FFT yet)
    apply2DGrayOut(fig, nmrData);
end

% ─────────────────────────────────────────────────────────────────────────────
function apply2DGrayOut(fig, nmrData)
% Gray-out 2D-only-restricted controls and set Tooltips (E-1).
    is2D = isfield(nmrData,'raw') && nmrData.raw.dim == 2;

    % ph0/ph1 sliders always disabled for 2D (M6 scope)
    onOff2D = boolToOnOff(~is2D);
    fig.UserData.ctrls.ph0Slider.Enable = onOff2D;
    fig.UserData.ctrls.ph1Slider.Enable = onOff2D;

    % Auto Phase: enable only for verified 2D or 1D
    if is2D
        autoOk = nmr.util.isVerified2D(nmrData);
    else
        autoOk = true;
    end
    fig.UserData.ctrls.autoPhaseBtn.Enable = boolToOnOff(autoOk);
    if ~autoOk
        fig.UserData.ctrls.autoPhaseBtn.Tooltip = ...
            'Not verified for this experiment type (see compatibility_matrix.md)';
    else
        fig.UserData.ctrls.autoPhaseBtn.Tooltip = '';
    end

    % Baseline controls
    fig.UserData.ctrls.blDrop.Enable    = onOff2D;
    fig.UserData.ctrls.applyBlBtn.Enable = onOff2D;

    % Peak picking
    fig.UserData.ctrls.pickBtn.Enable   = onOff2D;
end

% ─────────────────────────────────────────────────────────────────────────────
function lockTabsFrom(fig, fromTabName)
% Disable all tabs at and after fromTabName in the pipeline order.
    order = {'fid', 'spectrum', 'baseline', 'peaks'};
    idx   = find(strcmp(order, fromTabName), 1);
    if isempty(idx), return; end
    for k = idx:numel(order)
        setTabUnlocked(fig, order{k}, false);
    end
end

%%=============================================================================
%% Inline local helpers (per app_designer_spec.md)
%%=============================================================================

function str = buildMetaString(nmrData)
% buildMetaString  Inline local helper: vendor/nucleus/dim/npts/bf/sw_hz summary.
    lines = { ...
        sprintf('Vendor  : %s',  nmrData.info.vendor), ...
        sprintf('Nucleus : %s',  nmrData.params.nucleus), ...
        sprintf('Dim     : %dD', nmrData.raw.dim), ...
        sprintf('npts    : %d',  nmrData.params.npts), ...
        sprintf('bf      : %.3f MHz', nmrData.params.bf), ...
        sprintf('sw_hz   : %.2f Hz',  nmrData.params.sw_hz), ...
    };
    if isfield(nmrData.info, 'experiment') && ~isempty(nmrData.info.experiment)
        lines{end+1} = sprintf('ExpType : %s', nmrData.info.experiment);
    end
    if isfield(nmrData.info, 'sample_id') && ~isempty(nmrData.info.sample_id)
        lines{end+1} = sprintf('SampleID: %s', nmrData.info.sample_id);
    end
    str = strjoin(lines, newline);
end

% ─────────────────────────────────────────────────────────────────────────────
function name = buildExportBaseName(nmrData, ext)
% buildExportBaseName  Construct an informative default export filename.
%   Format: YYYYMMDD_<parent>_<scan>_<vendor>_<nucleus>_<bf>MHz.<ext>
%   Example: 20260412_MTBLS2188_bruker_presat_1001_bruker_1H_800MHz.png
    dateStr  = datestr(now, 'yyyymmdd'); %#ok<TNOW1,DATST>
    src      = char(nmrData.info.source_path);
    % Extract last 2 path components (parent folder + scan dir)
    parts    = strsplit(src, {filesep, '/'});
    parts    = parts(~cellfun(@isempty, parts));
    if numel(parts) >= 2
        folderHint = strjoin(parts(end-1:end), '_');
    elseif numel(parts) == 1
        folderHint = parts{1};
    else
        folderHint = 'unknown';
    end
    folderHint = regexprep(folderHint, '[^a-zA-Z0-9_\-]', '_');  % sanitize
    nucleus    = strrep(char(nmrData.params.nucleus), '/', '');
    vendor     = lower(char(nmrData.info.vendor));
    bfMHz      = round(nmrData.params.bf);
    name = sprintf('%s_%s_%s_%s_%dMHz.%s', ...
        dateStr, folderHint, vendor, nucleus, bfMHz, ext);
end

% ─────────────────────────────────────────────────────────────────────────────
function lb = defaultLb(nucleus)
% Return nucleus-specific default line broadening in Hz (per app_designer_spec.md).
    switch upper(strtrim(nucleus))
        case '1H',  lb = 0.5;
        case '13C', lb = 2.0;
        case '19F', lb = 1.0;
        case '31P', lb = 5.0;
        otherwise,  lb = 1.0;
    end
end

% ─────────────────────────────────────────────────────────────────────────────
function setStatus(fig, msg, isError)
% Update the bottom status bar text.
    if nargin < 3, isError = false; end
    fig.UserData.statusLabel.Text = msg;
    if isError
        fig.UserData.statusLabel.FontColor = [0.8 0.1 0.1];
    else
        fig.UserData.statusLabel.FontColor = [0.2 0.2 0.2];
    end
end

% ─────────────────────────────────────────────────────────────────────────────
function handleError(ME, fig, varargin)
% handleError  Common callback error handler (A-1).
%   Displays error in status bar, logs via nmr.util.log, and optionally
%   locks downstream tabs (fatal severity only).
%
% Usage:
%   handleError(ME, fig)                         % fatal (default)
%   handleError(ME, fig, 'Severity', 'warning')  % warning: tabs not locked
    p = inputParser;
    addParameter(p, 'Severity', 'fatal', @(x) ismember(x, {'fatal','warning'}));
    parse(p, varargin{:});
    severity = p.Results.Severity;

    msg = sprintf('[%s] %s', ME.identifier, ME.message);
    setStatus(fig, msg, true);

    if strcmp(severity, 'warning')
        nmr.util.log.warn('%s: %s', ME.identifier, ME.message);
    else
        nmr.util.log.err('%s: %s', ME.identifier, ME.message);
        % Lock tabs from FFT / IO errors
        if startsWith(ME.identifier, 'nmr:io:')
            lockTabsFrom(fig, 'fid');
        elseif startsWith(ME.identifier, 'nmr:processing:doFFT')
            lockTabsFrom(fig, 'spectrum');
        end
    end
end

% ─────────────────────────────────────────────────────────────────────────────
function s = boolToOnOff(tf)
    if tf, s = 'on'; else, s = 'off'; end
end

% ─────────────────────────────────────────────────────────────────────────────
function onFidParamChanged(~, evt, fig, lbLabel)
% Update lb label, then auto-trigger FFT on slider release.
    set(lbLabel, 'Text', sprintf('%.2f Hz', evt.Value));
    onAutoApply([], [], fig);
end

% ─────────────────────────────────────────────────────────────────────────────
function onLbLivePreview(lbValue, fig, winDrop, zfField, lbLabel)
% Live-preview window+FFT on every slider drag event (mirrors phase slider UX).
    set(lbLabel, 'Text', sprintf('%.2f Hz', lbValue));
    nmrData = fig.UserData.rawNmrData;
    if isempty(fieldnames(nmrData)), return; end
    if ~isfield(nmrData,'raw') || nmrData.raw.dim ~= 1, return; end
    try
        winType = winDrop.Value;
        zfFact  = round(zfField.Value);
        tmp = nmr.processing.applyWindow(nmrData, winType, 'lb', lbValue);
        tmp = nmr.processing.zeroFill(tmp, 'factor', zfFact);
        tmp = nmr.processing.doFFT(tmp);
        xlimBefore = fig.UserData.specAxes.XLim;  % A-5 XLim preservation
        renderSpectrum(fig, tmp);
        if ~any(isinf(xlimBefore))
            fig.UserData.specAxes.XLim = xlimBefore;
        end
    catch
        % Silently skip live-update errors during drag
    end
end

% ─────────────────────────────────────────────────────────────────────────────
function onAutoApply(~, ~, fig)
% Re-run window+FFT from raw FID using current control values.
    if ~isfield(fig.UserData, 'rawNmrData') || isempty(fieldnames(fig.UserData.rawNmrData))
        return;
    end
    ctrls = fig.UserData.ctrls;
    if ~isfield(ctrls, 'winDrop'), return; end
    onApplyWindow([], [], fig, ctrls.winDrop, ctrls.lbSlider, ctrls.zfField);
end

% ─────────────────────────────────────────────────────────────────────────────
function onAutoFftDefaults(~, ~, fig, winDrop, lbSlider, zfField, lbLabel)
% Set nucleus-appropriate defaults for window/lb/ZeroFill and re-run FFT.
% Provides a sensible starting point for users unfamiliar with FFT parameters.
    if ~isfield(fig.UserData, 'rawNmrData') || isempty(fieldnames(fig.UserData.rawNmrData))
        return;
    end
    nucleus = '';
    if isfield(fig.UserData.rawNmrData, 'params') && ...
            isfield(fig.UserData.rawNmrData.params, 'nucleus')
        nucleus = fig.UserData.rawNmrData.params.nucleus;
    end
    lb = defaultLb(nucleus);
    winDrop.Value  = 'em';
    lbSlider.Value = lb;
    zfField.Value  = 2;
    lbLabel.Text   = sprintf('%.2f Hz', lb);
    onApplyWindow([], [], fig, winDrop, lbSlider, zfField);
end

% ─────────────────────────────────────────────────────────────────────────────
function setTabUnlocked(fig, tabName, tf)
% Mark a tab as accessible (tf=true) or blocked (tf=false) in the staged flow.
% uitab does not support the Enable property in uifigure; access is enforced
% via onTabChanged using this state flag.
    fig.UserData.unlockedTabs.(tabName) = tf;
end

% ─────────────────────────────────────────────────────────────────────────────
function key = tabTitleToKey(title)
% Map UI tab title string to the UserData.unlockedTabs field name.
    switch title
        case 'Load',           key = 'load';
        case 'FID',            key = 'fid';
        case 'Spectrum/Phase', key = 'spectrum';
        case 'Baseline',       key = 'baseline';
        case 'Peaks/Export',   key = 'peaks';
        otherwise,             key = '';
    end
end
