%% S-12: DOSY Diffusion Analysis (Bruker)
%
% Scenario : Load a Bruker DOSY dataset (pseudo-2D arrayed FID with
%             gradient steps), apply standard processing, fit diffusion
%             coefficients (D) per spectral point, and display a 2D DOSY map.
%
% What is DOSY?
%   DOSY (Diffusion Ordered SpectroScopy) separates components in a mixture
%   by their translational diffusion coefficients.  Larger molecules diffuse
%   slower (smaller D) than small molecules.
%   The 2D DOSY map plots ppm (x-axis) vs log10(D) (y-axis).
%
% Typical D ranges (25°C, D2O):
%   Small molecule (<500 Da) : ~1 – 5 × 10^-9 m^2/s
%   Medium   (500–5000 Da)   : ~0.5 – 1 × 10^-9 m^2/s
%   Protein  (>10 kDa)       : ~1 – 5 × 10^-11 m^2/s
%
% Typical dataset : Bruker TopSpin directory, ser file, PULPROG=doneshot
%   or ledbpgp2s, CNST31 = gradient strength calibration stored in
%   difflist or vdlist file in the experiment directory.
%
% -- Set your data path here --------------------------------------------------
dataPath = "data/dosy/DOSY_B001";  % <-- EDIT: Bruker DOSY directory
% e.g.  dataPath = "C:/NMR/myDOSY/1";
% e.g.  dataPath = "data/dosy/DOSY_B001";
% -----------------------------------------------------------------------------

addpath(genpath("src"));

%% 1. Load
nmrData = nmr.io.loadBruker(dataPath);
nmr.util.printMeta(nmrData);
fprintf('Gradient steps: %d\n', numel(nmrData.raw.grad));
fprintf('delta (small delta) = %.4f s\n', nmrData.params.dosy_delta);
fprintf('Delta (big Delta)   = %.4f s\n', nmrData.params.dosy_Delta);
fprintf('grad range: %.4f – %.4f T/m\n', min(nmrData.raw.grad), max(nmrData.raw.grad));

%% 2. Process
% NOTE: DOSY processing uses the same 1D pipeline but applied column-wise.
%   applyWindow and zeroFill expand each gradient row (F2 dimension).
%   doFFT performs FT on each gradient step independently.
%   autoPhase uses only the first (highest-SNR) column for phase estimation.
%   correctBaseline uses the first column for baseline estimation; 
%     the result is applied to all gradient columns via repmat.
%   'snip' is recommended for DOSY (broad signal envelope per gradient step).
nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.5);
nmrData = nmr.processing.zeroFill(nmrData, 'factor', 2);
nmrData = nmr.processing.doFFT(nmrData);
nmrData = nmr.processing.autoPhase(nmrData);
nmrData = nmr.processing.correctBaseline(nmrData, 'method', 'snip');

%% 3. Compute b-values and fit DOSY
% NOTE: b-values are the Stejskal-Tanner exponent factors:
%   b = (gamma * delta * G)^2 * (Delta - delta/3)
%   where gamma is the gyromagnetic ratio, G is gradient amplitude (T/m).
bValues = nmr.relax.computeDosyB(nmrData);
fprintf('b-values range: %.2e – %.2e s/m^2\n', min(bValues), max(bValues));

% NOTE: fitDOSY fits I(b) = I0 * exp(-D * b) at each spectral point.
%   Returns D [m^2/s], I0, r_squared, and converged flag per point.
%   Only points where converged=true AND D is in physical range are shown.
dosyResult = nmr.relax.fitDOSY(bValues, real(nmrData.spec.data));
nmrData = nmr.relax.attachDosy(nmrData, dosyResult);

% Summary statistics
validMask = dosyResult.converged & dosyResult.signalMask;
D_median = median(dosyResult.D(validMask));
fprintf('D median (valid points): %.2e m^2/s\n', D_median);
fprintf('Converged: %d / %d points\n', sum(dosyResult.converged), numel(dosyResult.converged));

%% 4. Visualize
% NOTE: plotDOSY plots the 2D DOSY map (ppm x log10(D)).
%   If the map appears blank or spots are invisible, try:
%     - DRange: manually set y-axis [log10(D_low), log10(D_high)]
%       e.g. nmr.visualization.plotDOSY(nmrData, 'DRange', [1e-10, 1e-8])
%     - Colormap: 'hot', 'jet', 'gray' etc.
%   Gaussian stripe projection smooths each D-point into a vertical band.
nmr.visualization.plotDOSY(nmrData);

%% 5. Export
runDir = nmr.pipeline.makeRunDir('Prefix', 'S12_bruker_dosy');
nmr.visualization.exportFigure(gcf, fullfile(runDir, 'dosy_map.png'), 'Dpi', 300);
save(fullfile(runDir, 'dosyResult.mat'), 'dosyResult');
fprintf('[S-12] Results saved to: %s\n', runDir);

%% Verification checklist (manual)
%  [ ] printMeta: vendor='Bruker', nucleus='1H'; gradient steps > 1 (e.g. 10)
%  [ ] dosy_delta and dosy_Delta both set (non-zero)
%  [ ] bValues range: physically reasonable (1e6 – 1e11 s/m^2 range expected)
%  [ ] Converged: ideally > 50% of spectral points (low SNR points may not fit)
%  [ ] D_median: physically plausible for your mixture
%        - Small molecule mix (DOSY_B001): ~1e-9 m^2/s
%        - Polymer / large molecule: ~1e-11 m^2/s or smaller
%  [ ] DOSY map: ppm axis (x) in standard NMR order (high to low left-to-right)
%  [ ] DOSY map: y-axis shows log10(D) with physical limits (e.g. -11 to -7)
%  [ ] Spots visible at chemically meaningful ppm positions
