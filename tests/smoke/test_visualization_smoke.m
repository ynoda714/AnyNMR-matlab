function test_visualization_smoke()
% test_visualization_smoke - Smoke test for nmr.visualization functions
%
% Tests plotSpectrum1D, plotFid, overlaySpectra, exportFigure with real
% Varian data (1H 600 MHz). All figures run headless ('Visible','off').
% Exported PNGs are saved to result/runs/<timestamp>/ for visual inspection.
%
% Requires: data/external/1H_S0_1_10_MMAq_23ago18.fid/
%
% Usage:
%   addpath(genpath('src')); addpath('tests/smoke');
%   test_visualization_smoke();

    fprintf('=== Visualization Smoke Test ===\n');

    %% --- Paths ---
    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    dataPath    = fullfile(projectRoot, 'data', 'external', '1H_S0_1_10_MMAq_23ago18.fid');
    addpath(genpath(fullfile(projectRoot, 'src')));

    if ~isfolder(dataPath)
        warning('test:noData', 'Sample data not found: %s\nSkipping smoke test.', dataPath);
        return;
    end

    %% --- Run directory ---
    runDir = nmr.pipeline.makeRunDir('Prefix', 'smoke_viz1d');
    fprintf('  Output dir: %s\n', runDir);

    %% --- Load and process ---
    fprintf('  Loading Varian data...\n');
    nmrRaw = nmr.io.loadVarian(dataPath);

    fprintf('  Applying window + FFT + autoPhase + pickPeaks...\n');
    nmrProc = nmr.processing.applyWindow(nmrRaw, 'em', 'lb', 0.5);
    nmrProc = nmr.processing.doFFT(nmrProc);
    nmrProc = nmr.processing.autoPhase(nmrProc);
    nmrProc = nmr.processing.pickPeaks(nmrProc);

    nPeaks = numel(nmrProc.peaks.ppm);
    fprintf('  Peaks detected: %d\n', nPeaks);

    %% --- plotFid ---
    fprintf('  plotFid...\n');
    axFid  = nmr.visualization.plotFid(nmrRaw, 'Visible', 'off', 'Title', '1H FID (Varian 600 MHz)');
    figFid = ancestor(axFid, 'figure');
    assert(isgraphics(axFid), 'plotFid should return a valid axes handle');
    assert(contains(axFid.XLabel.String, 'Time'), 'FID x-label should contain ''Time''');
    fidPngPath = nmr.visualization.exportFigure(figFid, fullfile(runDir, 'fid_plot.png'));
    assert(isfile(fidPngPath), 'fid_plot.png not created');
    assert(dir(fidPngPath).bytes > 0, 'fid_plot.png is empty');
    fprintf('    → %s\n', fidPngPath);

    %% --- plotSpectrum1D ---
    fprintf('  plotSpectrum1D...\n');
    axSpec  = nmr.visualization.plotSpectrum1D(nmrProc, 'Visible', 'off', ...
        'Title', '1H Spectrum (Varian 600 MHz)');
    figSpec = ancestor(axSpec, 'figure');
    assert(isgraphics(axSpec), 'plotSpectrum1D should return a valid axes handle');
    assert(strcmp(axSpec.XDir, 'reverse'), 'Spectrum x-axis should be reversed');
    assert(contains(axSpec.XLabel.String, 'ppm'), 'Spectrum x-label should contain ''ppm''');
    specPngPath = nmr.visualization.exportFigure(figSpec, fullfile(runDir, 'spectrum_1d.png'));
    assert(isfile(specPngPath), 'spectrum_1d.png not created');
    assert(dir(specPngPath).bytes > 0, 'spectrum_1d.png is empty');
    fprintf('    → %s\n', specPngPath);

    %% --- exportFigure CSV ---
    fprintf('  exportFigure (CSV)...\n');
    csvPath = nmr.visualization.exportFigure(axSpec, fullfile(runDir, 'spectrum_1d.csv'));
    assert(isfile(csvPath), 'spectrum_1d.csv not created');
    T = readtable(csvPath);
    assert(size(T, 1) == numel(nmrProc.spec.ppm), ...
        'CSV row count should match spec.ppm length (expected %d, got %d)', ...
        numel(nmrProc.spec.ppm), size(T, 1));
    fprintf('    → %s (%d rows)\n', csvPath, size(T, 1));

    %% --- overlaySpectra (same spectrum twice, different scale) ---
    fprintf('  overlaySpectra...\n');
    nmrScaled      = nmrProc;
    nmrScaled.spec.data = nmrProc.spec.data * 0.5;
    arr = {nmrProc, nmrScaled};
    axOvl  = nmr.visualization.overlaySpectra(arr, 'Visible', 'off', ...
        'Labels', {'Original', 'Scaled x0.5'}, ...
        'Title',  '1H Overlay (Varian 600 MHz)');
    figOvl = ancestor(axOvl, 'figure');
    lines  = findall(axOvl, 'Type', 'line');
    assert(numel(lines) == 2, 'overlaySpectra should draw 2 lines, got %d', numel(lines));
    assert(strcmp(axOvl.XDir, 'reverse'), 'Overlay x-axis should be reversed');
    ovlPngPath = nmr.visualization.exportFigure(figOvl, fullfile(runDir, 'overlay_spectra.png'));
    assert(isfile(ovlPngPath), 'overlay_spectra.png not created');
    assert(dir(ovlPngPath).bytes > 0, 'overlay_spectra.png is empty');
    fprintf('    → %s\n', ovlPngPath);

    %% --- Cleanup figures ---
    close all hidden;

    %% --- Summary ---
    fprintf('\n--- Smoke Test Results ---\n');
    fprintf('  Vendor:    %s\n', nmrRaw.info.vendor);
    fprintf('  Nucleus:   %s\n', nmrRaw.params.nucleus);
    fprintf('  bf:        %.2f MHz\n', nmrRaw.params.bf);
    fprintf('  sw:        %.2f Hz\n', nmrRaw.params.sw_hz);
    fprintf('  npts:      %d\n', nmrRaw.params.npts);
    fprintf('  Peaks:     %d\n', nPeaks);
    fprintf('  Artifacts:\n');
    fprintf('    %s\n', fidPngPath);
    fprintf('    %s\n', specPngPath);
    fprintf('    %s\n', csvPath);
    fprintf('    %s\n', ovlPngPath);
    fprintf('=== PASS ===\n');
    fprintf('>>> Visually inspect the above PNGs to confirm correctness.\n');
end
