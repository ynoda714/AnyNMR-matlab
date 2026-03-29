function test_visualization_smoke_jeol()
% test_visualization_smoke_jeol - JEOL実データによる可視化スモークテスト
%
% plotSpectrum1D, plotFid, overlaySpectra, exportFigure を JEOL 1H 実データで検証する。
% 全 figure はヘッドレス ('Visible','off') で実行し、PNG/CSV を result/runs/ に出力する。
%
% Requires: data/external/Rutin_NMRdata_400MHz_DMSOd6_Jeol/
%           (Rutin_3080ug200uL_DMSOd6_qHNMR_400MHz_Jeol.jdf を使用)
%
% Usage:
%   addpath(genpath('src')); addpath('tests/smoke');
%   test_visualization_smoke_jeol();

    fprintf('=== JEOL Visualization Smoke Test ===\n');

    %% --- Paths ---
    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    jeolDir     = fullfile(projectRoot, 'data', 'external', ...
        'Rutin_NMRdata_400MHz_DMSOd6_Jeol', 'Rutin_NMRdata_400MHz_DMSOd6_Jeol');
    addpath(genpath(fullfile(projectRoot, 'src')));

    % qHNMR (1H 定量 NMR) を優先して使用
    candidates = { ...
        fullfile(jeolDir, 'Rutin_3080ug200uL_DMSOd6_qHNMR_400MHz_Jeol.jdf'), ...
        fullfile(jeolDir, 'Rutin_3080ug200uL_DMSOd6_13CNMR_400MHz_Jeol.jdf') };

    dataPath = '';
    for k = 1:numel(candidates)
        if isfile(candidates{k})
            dataPath = candidates{k};
            break;
        end
    end

    if isempty(dataPath)
        % フォールバック: external 以下の任意 .jdf
        jdfFiles = dir(fullfile(projectRoot, 'data', 'external', '**', '*.jdf'));
        if isempty(jdfFiles)
            warning('test:noData', ...
                'No .jdf file found under data/external/\nSkipping JEOL visualization smoke test.');
            return;
        end
        dataPath = fullfile(jdfFiles(1).folder, jdfFiles(1).name);
    end

    fprintf('  Using: %s\n', dataPath);

    %% --- Run directory ---
    runDir = nmr.pipeline.makeRunDir('Prefix', 'smoke_viz_jeol');
    fprintf('  Output dir: %s\n', runDir);

    %% --- Load ---
    fprintf('  Loading JEOL data...\n');
    nmrRaw = nmr.io.loadJeol(dataPath);

    assert(strcmp(nmrRaw.info.vendor, 'JEOL'), ...
        'Vendor should be JEOL, got %s', nmrRaw.info.vendor);
    assert(nmrRaw.params.bf > 0, ...
        'params.bf must be positive, got %.4f', nmrRaw.params.bf);
    assert(~nmrRaw.proc.isFT, 'proc.isFT should be false after loading');

    %% --- Process ---
    fprintf('  Applying window + FFT + autoPhase + baseline + reference + pickPeaks...\n');
    nmrProc = nmr.processing.applyWindow(nmrRaw, 'em', 'lb', 0.5);
    nmrProc = nmr.processing.doFFT(nmrProc);
    nmrProc = nmr.processing.autoPhase(nmrProc);
    nmrProc = nmr.processing.correctBaseline(nmrProc, 'degree', 3);

    % Reference calibration: find the tallest peak and assign DMSO-d6 = 2.50 ppm
    nmrProc = nmr.processing.pickPeaks(nmrProc);
    [~, iMax] = max(nmrProc.peaks.height);
    dmso_current_ppm = nmrProc.peaks.ppm(iMax);
    fprintf('  Tallest peak at %.2f ppm (before calibration)\n', dmso_current_ppm);
    nmrProc = nmr.processing.setReference(nmrProc, 2.50, 'peakPpm', dmso_current_ppm);

    % Re-pick peaks after calibration (ppm annotations update)
    nmrProc = nmr.processing.pickPeaks(nmrProc);

    nPeaks = numel(nmrProc.peaks.ppm);
    fprintf('  Peaks detected: %d\n', nPeaks);

    titleSuffix = sprintf('JEOL %.0f MHz %s', nmrRaw.params.bf, nmrRaw.params.nucleus);

    %% --- plotFid ---
    fprintf('  plotFid...\n');
    axFid  = nmr.visualization.plotFid(nmrRaw, 'Visible', 'off', ...
        'Title', ['FID (' titleSuffix ')']);
    figFid = ancestor(axFid, 'figure');
    assert(isgraphics(axFid), 'plotFid should return a valid axes handle');
    assert(contains(axFid.XLabel.String, 'Time'), ...
        'FID x-label should contain ''Time'', got: %s', axFid.XLabel.String);
    fidPngPath = nmr.visualization.exportFigure(figFid, fullfile(runDir, 'fid_plot.png'));
    assert(isfile(fidPngPath),         'fid_plot.png not created');
    assert(dir(fidPngPath).bytes > 0,  'fid_plot.png is empty');
    fprintf('    -> %s\n', fidPngPath);

    %% --- plotSpectrum1D ---
    fprintf('  plotSpectrum1D...\n');
    axSpec  = nmr.visualization.plotSpectrum1D(nmrProc, 'Visible', 'off', ...
        'Title', ['Spectrum (' titleSuffix ')']);
    figSpec = ancestor(axSpec, 'figure');
    assert(isgraphics(axSpec), 'plotSpectrum1D should return a valid axes handle');
    assert(strcmp(axSpec.XDir, 'reverse'), 'Spectrum x-axis should be reversed (high ppm left)');
    assert(contains(axSpec.XLabel.String, 'ppm'), ...
        'Spectrum x-label should contain ''ppm'', got: %s', axSpec.XLabel.String);
    specPngPath = nmr.visualization.exportFigure(figSpec, fullfile(runDir, 'spectrum_1d.png'));
    assert(isfile(specPngPath),        'spectrum_1d.png not created');
    assert(dir(specPngPath).bytes > 0, 'spectrum_1d.png is empty');
    fprintf('    -> %s\n', specPngPath);

    %% --- exportFigure CSV ---
    fprintf('  exportFigure (CSV)...\n');
    csvPath = nmr.visualization.exportFigure(axSpec, fullfile(runDir, 'spectrum_1d.csv'));
    assert(isfile(csvPath), 'spectrum_1d.csv not created');
    T = readtable(csvPath);
    assert(size(T, 1) == numel(nmrProc.spec.ppm), ...
        'CSV row count (%d) should match spec.ppm length (%d)', ...
        size(T, 1), numel(nmrProc.spec.ppm));
    fprintf('    -> %s (%d rows)\n', csvPath, size(T, 1));

    %% --- overlaySpectra (同一スペクトルをスケール違いで重ね描き) ---
    fprintf('  overlaySpectra...\n');
    nmrScaled           = nmrProc;
    nmrScaled.spec.data = nmrProc.spec.data * 0.5;
    axOvl  = nmr.visualization.overlaySpectra({nmrProc, nmrScaled}, ...
        'Visible', 'off', ...
        'Labels', {'Original', 'Scaled x0.5'}, ...
        'Title',  ['Overlay (' titleSuffix ')']);
    figOvl = ancestor(axOvl, 'figure');
    lines  = findall(axOvl, 'Type', 'line');
    assert(numel(lines) == 2, ...
        'overlaySpectra should draw 2 lines, got %d', numel(lines));
    assert(strcmp(axOvl.XDir, 'reverse'), 'Overlay x-axis should be reversed');
    ovlPngPath = nmr.visualization.exportFigure(figOvl, fullfile(runDir, 'overlay_spectra.png'));
    assert(isfile(ovlPngPath),         'overlay_spectra.png not created');
    assert(dir(ovlPngPath).bytes > 0,  'overlay_spectra.png is empty');
    fprintf('    -> %s\n', ovlPngPath);

    %% --- Cleanup ---
    close all hidden;

    %% --- Summary ---
    fprintf('\n--- Smoke Test Results ---\n');
    fprintf('  Vendor:    %s\n',   nmrRaw.info.vendor);
    fprintf('  Nucleus:   %s\n',   nmrRaw.params.nucleus);
    fprintf('  bf:        %.2f MHz\n', nmrRaw.params.bf);
    fprintf('  sw:        %.2f Hz\n',  nmrRaw.params.sw_hz);
    fprintf('  npts:      %d\n',   nmrRaw.params.npts);
    fprintf('  Peaks:     %d\n',   nPeaks);
    fprintf('  Source:    %s\n',   dataPath);
    fprintf('  Artifacts:\n');
    fprintf('    %s\n', fidPngPath);
    fprintf('    %s\n', specPngPath);
    fprintf('    %s\n', csvPath);
    fprintf('    %s\n', ovlPngPath);
    fprintf('=== PASS ===\n');
    fprintf('>>> Visually inspect the above PNGs to confirm correctness.\n');
end
