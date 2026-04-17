function nmrDataOut = interactivePhase(nmrData, varargin)
% nmr.processing.interactivePhase  Interactive phase correction UI
%
% Opens a blocking uifigure with ph0 / ph1 sliders for real-time phase
% adjustment. Press "Apply" to commit, "Cancel" to discard.
%
% Requires R2025a or later (uifigure / uislider / uilabel API).
%
% Usage (1D):
%   nmrDataOut = nmr.processing.interactivePhase(nmrData)
%
% Usage (2D) --F2 direction only:
%   nmrDataOut = nmr.processing.interactivePhase(nmrData)
%   % Click on the 2D contour to select a reference F1 row, then adjust
%   % ph0 / ph1 on the extracted F2 slice. Apply commits to all rows.
%
% Notes:
%   - Requires proc.isFT = true
%   - For headless / non-interactive use, call nmr.processing.autoPhase or
%     nmr.processing.correctPhase directly.
%   - 2D: only F2 (direct) phase correction is applied.
%
% See also: nmr.processing.autoPhase, nmr.processing.correctPhase

    if ~nmrData.proc.isFT
        error('nmr:processing:interactivePhase:notFT', ...
            'interactivePhase requires proc.isFT = true.');
    end

    p = inputParser;
    addParameter(p, 'Title', '', @ischar);
    parse(p, varargin{:});
    titleStr = p.Results.Title;

    if nmrData.raw.dim == 1
        nmrDataOut = i_phase1D(nmrData, titleStr);
    else
        nmrDataOut = i_phase2D(nmrData, titleStr);
    end
end


% ======================================================================
%  1D --uifigure slider UI  (R2025a+)
% ======================================================================

function nmrDataOut = i_phase1D(nmrData, titleStr)
% Modal phase-adjustment uifigure for 1D spectra.

    %% --- initial copy ---
    d0 = nmrData;

    %% --- layout ---
    figW = 780;  figH = 520;
    ctrlH = 160;   axPad = 12;
    axLeft = 55;   axBottom = ctrlH + axPad;
    axW = figW - axLeft - axPad;
    axH = figH - axBottom - axPad;

    %% --- uifigure ---
    hFig = uifigure('Name', 'Interactive Phase Correction (1D)', ...
        'Position', [200, 150, figW, figH], ...
        'Resize', 'off', ...
        'CloseRequestFcn', @onCancel);
    hFig.UserData.result  = d0;
    hFig.UserData.applied = false;

    %% --- axes ---
    axSpec = uiaxes(hFig, 'Position', [axLeft, axBottom, axW, axH]);
    ppm  = d0.spec.ppm(:);
    spec = real(d0.spec.data(:));
    hLine = plot(axSpec, ppm, spec, 'k-', 'LineWidth', 0.8);
    axSpec.XDir  = 'reverse';
    axSpec.XGrid = 'off';
    axSpec.YGrid = 'off';
    box(axSpec, 'off');
    xlim(axSpec, [min(ppm), max(ppm)]);
    xlabel(axSpec, 'Chemical Shift (ppm)');
    ylabel(axSpec, 'Intensity (a.u.)');
    if ~isempty(titleStr)
        title(axSpec, titleStr);
    else
        title(axSpec, sprintf('%s  %s  --drag sliders to adjust phase', ...
            nmrData.info.vendor, nmrData.params.nucleus));
    end

    %% --- ph0 label + slider ---
    lbl_ph0 = uilabel(hFig, ...
        'Position', [12, ctrlH - 30, 180, 22], ...
        'Text', 'ph0 (deg): 0.00', ...
        'HorizontalAlignment', 'left');
    sld_ph0 = uislider(hFig, ...
        'Position', [12, ctrlH - 58, figW - 24, 3], ...
        'Limits', [-180, 180], 'Value', 0, ...
        'MajorTicks', -180:60:180, ...
        'ValueChangedFcn', @onSlider);

    %% --- ph1 label + slider ---
    lbl_ph1 = uilabel(hFig, ...
        'Position', [12, ctrlH - 90, 180, 22], ...
        'Text', 'ph1 (deg): 0.00', ...
        'HorizontalAlignment', 'left');
    sld_ph1 = uislider(hFig, ...
        'Position', [12, ctrlH - 118, figW - 24, 3], ...
        'Limits', [-720, 720], 'Value', 0, ...
        'MajorTicks', -720:240:720, ...
        'ValueChangedFcn', @onSlider);

    %% --- buttons ---
    uibutton(hFig, 'push', ...
        'Position', [figW/2 - 115, 12, 100, 28], ...
        'Text', 'Apply', ...
        'ButtonPushedFcn', @onApply);
    uibutton(hFig, 'push', ...
        'Position', [figW/2 + 15, 12, 100, 28], ...
        'Text', 'Cancel', ...
        'ButtonPushedFcn', @onCancel);

    uiwait(hFig);

    if isvalid(hFig)
        nmrDataOut = hFig.UserData.result;
        delete(hFig);
    else
        nmrDataOut = d0;
    end

    %% --- callbacks ---
    function onSlider(~, ~)
        ph0 = sld_ph0.Value;
        ph1 = sld_ph1.Value;
        lbl_ph0.Text = sprintf('ph0 (\x00b0): %.2f', ph0);
        lbl_ph1.Text = sprintf('ph1 (\x00b0): %.2f', ph1);
        d = nmr.processing.correctPhase(d0, ph0, ph1);
        hLine.YData = real(d.spec.data(:));
    end

    function onApply(~, ~)
        ph0 = sld_ph0.Value;
        ph1 = sld_ph1.Value;
        d   = nmr.processing.correctPhase(d0, ph0, ph1);
        nmr.util.log.info('interactivePhase: applied ph0=%.2f ph1=%.2f', ph0, ph1);
        hFig.UserData.result  = d;
        hFig.UserData.applied = true;
        uiresume(hFig);
    end

    function onCancel(~, ~)
        nmr.util.log.info('interactivePhase: cancelled, returning original');
        hFig.UserData.result = d0;
        uiresume(hFig);
    end
end


% ======================================================================
%  2D --pick reference row, then 1D slider UI, then apply to all rows
% ======================================================================

function nmrDataOut = i_phase2D(nmrData, titleStr)
% F2-direction interactive phase correction for 2D spectra.
%
% Workflow:
%   1. Show contour plot with instructions.
%   2. User clicks on a cross-peak -> F1 row index extracted.
%   3. Extracted F2 slice is displayed with slider UI (same as 1D).
%   4. On Apply -> phase vector applied to every F1 row of spec.data.

    nmrDataOut = nmrData;

    %% Plot contour for row selection
    hFig2D = figure('Name', 'Interactive Phase Correction (2D) --click a peak', ...
                    'NumberTitle', 'off');
    [axC, ~] = nmr.visualization.plotContour2D(nmrData, ...
        'Parent', hFig2D, 'Visible', 'on', 'Interactive', false);
    if isempty(titleStr)
        titleStr = sprintf('%s  %s/%s --click a cross-peak to select reference row', ...
            nmrData.info.vendor, nmrData.params.nucleus, ...
            i_f1nucleus(nmrData));
    end
    title(ancestor(axC, 'axes'), titleStr, 'FontSize', 9);

    ppmF1 = nmrData.spec.ppm_f1(:);

    nmr.util.log.info('interactivePhase 2D: click on a cross-peak in the contour, or close the window to cancel.');
    axC.ButtonDownFcn = @onContourClick;
    setappdata(hFig2D, 'rowIdx', []);
    uiwait(hFig2D);

    if ~isvalid(hFig2D)
        nmr.util.log.info('interactivePhase 2D: cancelled (window closed).');
        return;
    end
    rowIdx = getappdata(hFig2D, 'rowIdx');
    delete(hFig2D);

    if isempty(rowIdx)
        nmr.util.log.info('interactivePhase 2D: no row selected, returning original.');
        return;
    end

    nmr.util.log.info('interactivePhase 2D: using F1 row %d (%.3f ppm)', ...
        rowIdx, ppmF1(rowIdx));

    dSlice = i_makeSlice(nmrData, rowIdx);

    dSlicePhased = i_phase1D(dSlice, ...
        sprintf('F2 slice at F1=%.3f ppm --adjust phase then Apply', ppmF1(rowIdx)));

    ph0net = dSlicePhased.proc.ph0 - nmrData.proc.ph0;
    ph1net = dSlicePhased.proc.ph1 - nmrData.proc.ph1;

    if ph0net == 0 && ph1net == 0
        nmr.util.log.info('interactivePhase 2D: no phase applied, returning original.');
        return;
    end

    [nF2, nF1] = size(nmrData.spec.data);
    N   = nF2;
    n   = (0:N-1)';
    phi = (ph0net + ph1net .* (n/N - 0.5)) .* (pi/180);
    phaseMat = repmat(exp(1i .* phi), 1, nF1);

    nmrDataOut = nmrData;
    nmrDataOut.spec.data  = nmrData.spec.data .* phaseMat;
    nmrDataOut.proc.ph0   = nmrData.proc.ph0 + ph0net;
    nmrDataOut.proc.ph1   = nmrData.proc.ph1 + ph1net;
    nmrDataOut.proc.isPhased = true;

    entry.operation = 'interactivePhase2D';
    entry.params    = struct('ph0', ph0net, 'ph1', ph1net, 'refRowIdx', rowIdx);
    entry.timestamp = datetime('now');
    if ~isfield(nmrDataOut.proc, 'history') || isempty(nmrDataOut.proc.history)
        nmrDataOut.proc.history = entry;
    else
        nmrDataOut.proc.history(end+1) = entry;
    end

    nmr.util.log.info('interactivePhase 2D: applied ph0=%.2f ph1=%.2f (from F1 row %d)', ...
        ph0net, ph1net, rowIdx);

    function onContourClick(src, evt)
        pt = evt.IntersectionPoint;
        f1click = pt(2);
        ppmF2loc = nmrData.spec.ppm(:);  %#ok<NASGU>
        [~, ridx] = min(abs(ppmF1 - f1click));
        setappdata(hFig2D, 'rowIdx', ridx);
        hold(src, 'on');
        plot(src, xlim(src), [ppmF1(ridx) ppmF1(ridx)], 'r--', 'LineWidth', 1.0);
        hold(src, 'off');
        drawnow;
        uiresume(hFig2D);
    end
end


% ======================================================================
%  Private helpers
% ======================================================================

function dSlice = i_makeSlice(nmrData, rowIdx)
    dSlice = struct();
    dSlice.raw.fid   = nmrData.raw.fid(:, min(rowIdx, size(nmrData.raw.fid,2)));
    dSlice.raw.dim   = 1;
    dSlice.raw.time  = nmrData.raw.time;
    dSlice.spec.data = nmrData.spec.data(:, rowIdx);
    dSlice.spec.ppm  = nmrData.spec.ppm(:);
    dSlice.spec.hz   = nmrData.spec.hz(:);
    dSlice.params    = struct();
    dSlice.params.bf       = nmrData.params.bf;
    dSlice.params.sw_hz    = nmrData.params.sw_hz;
    dSlice.params.npts     = nmrData.params.npts;
    dSlice.params.nucleus  = nmrData.params.nucleus;
    dSlice.params.ref_ppm  = nmrData.params.ref_ppm;
    dSlice.params.grpdly   = nmrData.params.grpdly;
    dSlice.proc.isFT     = true;
    dSlice.proc.isPhased = nmrData.proc.isPhased;
    dSlice.proc.ph0      = nmrData.proc.ph0;
    dSlice.proc.ph1      = nmrData.proc.ph1;
    dSlice.proc.history  = nmrData.proc.history;
    dSlice.info.vendor      = nmrData.info.vendor;
    dSlice.info.source_path = nmrData.info.source_path;
    dSlice.info.orig_header = struct();
end

function nuc = i_f1nucleus(nmrData)
    if isfield(nmrData, 'params') && isfield(nmrData.params, 'nucleus_f1')
        nuc = nmrData.params.nucleus_f1;
    else
        nuc = '?';
    end
end

