function test_visualize_2d_smoke()
% test_visualize_2d_smoke - Smoke test for nmr.visualization.plotContour2D
%                           with real multi-vendor 2D data
%
% Datasets:
%   JEOL   - Rutin COSY 400 MHz (QF) — data/external/Rutin_NMRdata_400MHz_DMSOd6_Jeol/**/*COSY*.jdf
%   Bruker - Xu et al. J-resolved 600 MHz — data/external/Xu et al. 2D NMR raw data/2/
%
% Note: Varian 2D visualization omitted — WB446 has ni=1 (1D in practice);
%       no true Varian 2D raw data available in current inventory.
%
% All figures run headless ('Visible','off', 'Interactive',false).
% PNG outputs are saved to result/runs/<timestamp>/ for inspection.
%
% Fail-not-skip: both datasets are in the project inventory.
%
% Usage:
%   addpath(genpath('src')); addpath('tests/smoke');
%   test_visualize_2d_smoke();

    fprintf('=== 2D Visualization Smoke Test ===\n');

    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    addpath(genpath(fullfile(projectRoot, 'src')));

    runDir = nmr.pipeline.makeRunDir('Prefix', 'smoke_viz2d');
    fprintf('  Output dir: %s\n', runDir);

    %% --- Test 1: JEOL 2D COSY (Rutin 400 MHz, QF) ---
    fprintf('\n[1/2] JEOL 2D COSY (Rutin 400 MHz)\n');
    extDir = fullfile(projectRoot, 'data', 'external');
    patterns2D = {'*COSY*.jdf', '*HMBC*.jdf', '*HSQC*.jdf', '*NOESY*.jdf'};
    jdfFiles = [];
    for k = 1:numel(patterns2D)
        found = dir(fullfile(extDir, '**', patterns2D{k}));
        jdfFiles = [jdfFiles; found]; %#ok<AGROW>
    end
    if isempty(jdfFiles)
        error('test:noData', 'No 2D JEOL JDF found under %s', extDir);
    end
    jeolPath = fullfile(jdfFiles(1).folder, jdfFiles(1).name);
    fprintf('Using: %s\n', jeolPath);

    nmrJ = nmr.io.loadJeol(jeolPath);
    assert(nmrJ.raw.dim == 2, 'JEOL: expected dim=2');
    nmrJ = nmr.processing.doFFT2D(nmrJ);
    assert(nmrJ.proc.isFT, 'JEOL: doFFT2D must set proc.isFT=true');

    [nF2j, nF1j] = size(nmrJ.spec.data);
    assert(nF2j > 0 && nF1j > 0, 'JEOL: spec.data must be 2D');
    assert(isfield(nmrJ.spec, 'ppm'),     'JEOL: spec.ppm must exist');
    assert(isfield(nmrJ.spec, 'ppm_f1'), 'JEOL: spec.ppm_f1 must exist');
    fprintf('  spec.data: %d (F2) x %d (F1)\n', nF2j, nF1j);

    ppmF2j = nmrJ.spec.ppm(:);
    ppmF1j = nmrJ.spec.ppm_f1(:);
    assert(ppmF2j(1) > ppmF2j(end), 'JEOL: F2 ppm must be descending (high→low)');
    fprintf('  F2 ppm range: [%.2f, %.2f]\n', min(ppmF2j), max(ppmF2j));
    fprintf('  F1 ppm range: [%.2f, %.2f]\n', min(ppmF1j), max(ppmF1j));

    axJ = nmr.visualization.plotContour2D(nmrJ, ...
        'Visible', 'off', 'Interactive', false, ...
        'Title', 'Rutin COSY 400 MHz (JEOL)');
    assert(isgraphics(axJ, 'axes'), 'JEOL: plotContour2D must return axes');
    assert(strcmp(axJ.XDir, 'reverse'), 'JEOL: X axis must be reversed');
    assert(strcmp(axJ.YDir, 'reverse'), 'JEOL: Y axis must be reversed');

    figJ = ancestor(axJ, 'figure');
    allAxJ = findall(figJ, 'Type', 'axes');
    assert(numel(allAxJ) == 3, ...
        'JEOL: expected 3 axes (contour + 2 projections), got %d', numel(allAxJ));

    pngJ = fullfile(runDir, 'contour2d_rutin_cosy_jeol.png');
    saveas(figJ, pngJ);
    assert(isfile(pngJ) && dir(pngJ).bytes > 0, 'JEOL: PNG not saved');
    fprintf('  → %s\n', pngJ);
    close(figJ);
    fprintf('PASS: JEOL 2D COSY (Rutin)\n');

    fprintf('\n[2/2] Bruker 2D J-resolved (XU2D expno 2)\n');
    xu2dPath = fullfile(projectRoot, 'data', 'external', ...
        'Xu et al. 2D NMR raw data', '2');
    if ~isfolder(xu2dPath)
        error('test:noData', 'XU2D data not found: %s', xu2dPath);
    end

    nmrB = nmr.io.loadBruker(xu2dPath);
    assert(nmrB.raw.dim == 2, 'XU2D: expected dim=2');
    nmrB = nmr.processing.doFFT2D(nmrB);
    assert(nmrB.proc.isFT, 'XU2D: doFFT2D must set proc.isFT=true');

    [nF2b, nF1b] = size(nmrB.spec.data);
    assert(nF2b > 0 && nF1b > 0, 'XU2D: spec.data must be 2D');
    assert(isfield(nmrB.spec, 'ppm'),    'XU2D: spec.ppm must exist');
    assert(isfield(nmrB.spec, 'ppm_f1'), 'XU2D: spec.ppm_f1 must exist');
    fprintf('  spec.data: %d (F2) x %d (F1)\n', nF2b, nF1b);

    ppmF2b = nmrB.spec.ppm(:);
    ppmF1b = nmrB.spec.ppm_f1(:);
    assert(ppmF2b(1) > ppmF2b(end), 'XU2D: F2 ppm must be descending');
    fprintf('  F2 ppm range: [%.2f, %.2f]\n', min(ppmF2b), max(ppmF2b));
    fprintf('  F1 ppm range: [%.2f, %.2f]\n', min(ppmF1b), max(ppmF1b));

    axB = nmr.visualization.plotContour2D(nmrB, ...
        'Visible', 'off', 'Interactive', false, ...
        'Title', 'XU2D Bruker J-resolved (1H)');
    assert(isgraphics(axB, 'axes'), 'XU2D: plotContour2D must return axes');
    assert(strcmp(axB.XDir, 'reverse'), 'XU2D: X axis must be reversed');
    assert(strcmp(axB.YDir, 'reverse'), 'XU2D: Y axis must be reversed');

    figB = ancestor(axB, 'figure');
    allAxB = findall(figB, 'Type', 'axes');
    assert(numel(allAxB) == 3, ...
        'XU2D: expected 3 axes (contour + 2 projections), got %d', numel(allAxB));

    pngB = fullfile(runDir, 'contour2d_xu2d_bruker.png');
    saveas(figB, pngB);
    assert(isfile(pngB) && dir(pngB).bytes > 0, 'XU2D: PNG not saved');
    fprintf('  → %s\n', pngB);
    close(figB);
    fprintf('PASS: XU2D Bruker 2D J-resolved\n');

    close all hidden;
    fprintf('\n=== 2D Visualization Smoke Test: ALL PASS (JEOL + Bruker) ===\n');
end
