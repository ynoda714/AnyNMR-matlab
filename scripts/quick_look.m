%% quick_look.m — AnyNMR Quick Look
%
%  TARGET AUDIENCE : First-time users, undergraduates
%
%  PURPOSE
%    Fastest way to see your NMR data. Set DATA_PATH below and press F5.
%    FID + spectrum are displayed automatically with sensible presets;
%    a peak table and diagnostic hints appear in the Command Window.
%    No parameter tuning required.
%
%  NEXT STEPS
%    Need to adjust parameters or save reproducible results?
%      -> Open main_nmr.m          (Tier 2: grad students, Quick Settings)
%    Need batch processing, ML analysis, or qNMR?
%      -> Call nmr.* APIs directly  (Tier 3: see docs/function_reference.md)
%
%  USAGE
%    1) Set DATA_PATH below to your NMR data path  ('' = dialog)
%    2) Press F5 or Ctrl+Enter
%
%  PRESETS applied automatically:
%    - Window       : EM 0.3 Hz  (standard line narrowing for 1H)
%    - Zero fill    : x2
%    - Phase        : auto-phase correction
%    - Baseline     : SNIP  (broad background removal)
%    - Peak picking : ON (top 15 shown)
%    - FID plot     : ON (measurement quality check)
%
%  This script is intentionally minimal — logic lives in src/+nmr/.

% ----------------------------------------------------------------
%  *** EDIT ONLY THIS LINE ***
DATA_PATH = '';   % e.g. 'C:/data/my_sample.fid' or a Bruker experiment folder
% ----------------------------------------------------------------

addpath(genpath(fullfile(fileparts(mfilename('fullpath')), '..', 'src')));

%% 1. Load
if isempty(DATA_PATH)
    choice = questdlg('Select data source type:', 'Select NMR data', ...
        'File (.jdf)', 'Folder (Bruker / Varian)', 'File (.jdf)');
    DATA_PATH = 0;
    if strcmp(choice, 'File (.jdf)')
        [fileName, folderName] = uigetfile('*.jdf', 'Select JEOL data file');
        if ~isequal(fileName, 0)
            DATA_PATH = fullfile(folderName, fileName);
        end
    elseif strcmp(choice, 'Folder (Bruker / Varian)')
        DATA_PATH = uigetdir(pwd, 'Select NMR data folder (Bruker / Varian)');
    end
    if isequal(DATA_PATH, 0)
        error('quick_look:noPath', 'No data selected. Please set DATA_PATH at the top of this file.');
    end
end

vendor   = nmr.util.detectVendor(DATA_PATH);
switch lower(vendor)
    case 'varian'; nmrData = nmr.io.loadVarian(DATA_PATH);
    case 'bruker'; nmrData = nmr.io.loadBruker(DATA_PATH);
    case 'jeol';   nmrData = nmr.io.loadJeol(DATA_PATH);
    otherwise
        error('quick_look:unknownVendor', 'Vendor "%s" is not supported.', vendor);
end

nmr.util.printMeta(nmrData);

%% 2. Processing (best-effort preset)
nmrData = nmr.processing.applyWindow(nmrData, 'em', 'lb', 0.3);
nmrData = nmr.processing.zeroFill(nmrData, 'factor', 2);

if nmrData.raw.dim == 2
    nmrData = nmr.processing.doFFT2D(nmrData);
else
    nmrData = nmr.processing.doFFT(nmrData);
    nmrData = nmr.processing.autoPhase(nmrData);
    nmrData = nmr.processing.correctBaseline(nmrData, 'method', 'snip');
    nmrData = nmr.processing.pickPeaks(nmrData);
end

%% 3. Visualize
% FID
fidFig = figure('Tag', 'nmr_fid_plot', 'Name', 'FID');
nmr.visualization.plotFid(nmrData, 'Parent', axes(fidFig));

% Spectrum
if nmrData.raw.dim == 2
    nmr.visualization.plotContour2D(nmrData);
else
    nmr.visualization.plotSpectrum1D(nmrData, ...
        'PeakAnnotMaxN',      15, ...
        'PeakAnnotMinSpacing', 0.05);
end

%% 4. Summary (concise)
nmr.util.log.print('');
nmr.util.log.print('================================================');
nmr.util.log.print('  Quick Look — %s %s @ %.0f MHz', ...
    nmrData.info.vendor, nmrData.params.nucleus, nmrData.params.bf);
if isfield(nmrData.params, 'solvent') && ~isempty(nmrData.params.solvent)
    nmr.util.log.print('  Solvent : %s', nmrData.params.solvent);
end
if isfield(nmrData.proc, 'snr') && isnumeric(nmrData.proc.snr) && isfinite(nmrData.proc.snr)
    nmr.util.log.print('  S/N     : %.1f', nmrData.proc.snr);
end
if isfield(nmrData, 'peaks') && isfield(nmrData.peaks, 'ppm') && ~isempty(nmrData.peaks.ppm)
    nPk = numel(nmrData.peaks.ppm);
    nmr.util.log.print('  Peaks   : %d detected', nPk);
    nmr.util.log.print('  %4s  %8s  %9s', '#', 'ppm', 'FWHM(ppm)');
    nShow = min(15, nPk);
    for k = 1:nShow
        nmr.util.log.print('  %4d  %8.3f  %9.4f', k, nmrData.peaks.ppm(k), nmrData.peaks.width(k));
    end
else
    nmr.util.log.print('  No peaks detected.');
end

% Phase warning
if isfield(nmrData.proc, 'phase_quality')
    negRatio = 0;
    if isfield(nmrData.proc.phase_quality, 'negative_integral_ratio')
        negRatio = nmrData.proc.phase_quality.negative_integral_ratio;
    end
    if negRatio > 0.10
        nmr.util.log.print('  *** Phase Warning (neg. integral ratio = %.2f) ***', negRatio);
        nmr.util.log.print('  Run in main_nmr.m with NMR_INTERACTIVE_PHASE = true');
    end
end

nmr.util.log.print('------------------------------------------------');
nmr.util.log.print('  Next steps:');
nmr.util.log.print('  [Undergrad]  Copy ppm values above for peak assignment.');
nmr.util.log.print('  [Masters ]   Edit main_nmr.m Quick Settings for fine-tuning.');
nmr.util.log.print('               >> nmrData = nmr.processing.integrate(nmrData, [7.2 7.6; 3.3 3.5]);');
nmr.util.log.print('  [PhD     ]   Use nmr.ml.*, nmr.relax.* APIs directly.');
nmr.util.log.print('               >> tbl = nmr.ml.toTable({nmrData});');
nmr.util.log.print('================================================');
nmr.util.log.print('');
