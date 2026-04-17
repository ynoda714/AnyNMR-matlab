function test_visualization_smoke_bruker()
% test_visualization_smoke_bruker - Bruker実データによる可視化スモークテスト
%
% plotSpectrum1D, plotFid, overlaySpectra, exportFigure を Bruker 1H 実データで検証する。
% 全 figure はヘッドレス ('Visible','off') で実行し、PNG/CSV を result/runs/ に出力する。
%
% Requires: data/external/Sh22_AQ_12C_01/11/
%   Source : MetaboLights MTBLS1 (Sh22, 1H 600 MHz noesypr1d, D2O)
%
% Usage:
%   addpath(genpath('src')); addpath('tests/smoke');
%   test_visualization_smoke_bruker();

    fprintf('=== Bruker Visualization Smoke Test ===\n');

    %% --- Paths ---
    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    dataPath    = fullfile(projectRoot, 'data', 'external', 'Sh22_AQ_12C_01', '11');
    addpath(genpath(fullfile(projectRoot, 'src')));

    if ~isfolder(dataPath)
        warning('test:noData', 'Sample data not found: %s\nSkipping smoke test.', dataPath);
        return;
    end

    %% --- Run directory ---
    runDir = nmr.pipeline.makeRunDir('Prefix', 'smoke_viz_bruker');
    fprintf('  Output dir: %s\n', runDir);

    %% --- Load ---
    fprintf('  Loading Bruker data...\n');
    nmrRaw = nmr.io.loadBruker(dataPath);

    assert(strcmp(nmrRaw.info.vendor, 'Bruker'), ...
        'Vendor should be Bruker, got %s', nmrRaw.info.vendor);
    assert(strcmp(nmrRaw.params.nucleus, '1H'), ...
        'Nucleus should be 1H, got %s', nmrRaw.params.nucleus);

    %% --- Process ---
    fprintf('  Applying window + FFT + autoPhase + pickPeaks...\n');
    nmrProc = nmr.processing.applyWindow(nmrRaw, 'em', 'lb', 0.5);
    nmrProc = nmr.processing.doFFT(nmrProc);
    nmrProc = nmr.processing.autoPhase(nmrProc);
    nmrProc = nmr.processing.pickPeaks(nmrProc);

    nPeaks = numel(nmrProc.peaks.ppm);
    fprintf('  Peaks detected: %d\n', nPeaks);

    %% --- plotFid ---
    fprintf('  plotFid...\n');
    axFid  = nmr.visualization.plotFid(nmrRaw, 'Visible', 'off', ...
        'Title', '1H FID (Bruker 600 MHz)');
    figFid = ancestor(axFid, 'figure');
    assert(isgraphics(axFid), 'plotFid should return a valid axes handle');
    assert(contains(axFid.XLabel.String, 'Time'), ...
        'FID x-label should contain ''Time'', got: %s', axFid.XLabel.String);
    fidPngPath = nmr.visualization.exportFigure(figFid, fullfile(runDir, 'fid_plot.png'));
    assert(isfile(fidPngPath),              'fid_plot.png not created');
    assert(dir(fidPngPath).bytes > 0,       'fid_plot.png is empty');
    fprintf('    -> %s\n', fidPngPath);

    %% --- plotSpectrum1D ---
    fprintf('  plotSpectrum1D...\n');
    axSpec  = nmr.visualization.plotSpectrum1D(nmrProc, 'Visible', 'off', ...
        'Title', '1H Spectrum (Bruker 600 MHz)');
    figSpec = ancestor(axSpec, 'figure');
    assert(isgraphics(axSpec), 'plotSpectrum1D should return a valid axes handle');
    assert(strcmp(axSpec.XDir, 'reverse'), 'Spectrum x-axis should be reversed (high ppm left)');
    assert(contains(axSpec.XLabel.String, 'ppm'), ...
        'Spectrum x-label should contain ''ppm'', got: %s', axSpec.XLabel.String);
    specPngPath = nmr.visualization.exportFigure(figSpec, fullfile(runDir, 'spectrum_1d.png'));
    assert(isfile(specPngPath),             'spectrum_1d.png not created');
    assert(dir(specPngPath).bytes > 0,      'spectrum_1d.png is empty');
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

    %% --- overlaySpectra (same spectrum twice, scaled) ---
    fprintf('  overlaySpectra...\n');
    nmrScaled           = nmrProc;
    nmrScaled.spec.data = nmrProc.spec.data * 0.5;
    axOvl  = nmr.visualization.overlaySpectra({nmrProc, nmrScaled}, ...
        'Visible', 'off', ...
        'Labels', {'Original', 'Scaled x0.5'}, ...
        'Title',  '1H Overlay (Bruker 600 MHz)');
    figOvl = ancestor(axOvl, 'figure');
    lines  = findall(axOvl, 'Type', 'line');
    assert(numel(lines) == 2, ...
        'overlaySpectra should draw 2 lines, got %d', numel(lines));
    assert(strcmp(axOvl.XDir, 'reverse'), 'Overlay x-axis should be reversed');
    ovlPngPath = nmr.visualization.exportFigure(figOvl, fullfile(runDir, 'overlay_spectra.png'));
    assert(isfile(ovlPngPath),             'overlay_spectra.png not created');
    assert(dir(ovlPngPath).bytes > 0,      'overlay_spectra.png is empty');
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
    fprintf('  GRPDLY:    %.1f\n', nmrRaw.params.grpdly);
    fprintf('  Peaks:     %d\n',   nPeaks);
    fprintf('  Artifacts:\n');
    fprintf('    %s\n', fidPngPath);
    fprintf('    %s\n', specPngPath);
    fprintf('    %s\n', csvPath);
    fprintf('    %s\n', ovlPngPath);
    fprintf('=== PASS ===\n');
    fprintf('>>> Visually inspect the above PNGs to confirm correctness.\n');
end
