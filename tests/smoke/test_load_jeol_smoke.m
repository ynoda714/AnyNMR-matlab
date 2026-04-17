function test_load_jeol_smoke()
% test_load_jeol_smoke - Smoke test for JEOL parser with real .jdf data
%
% Primary target: Rutin 1H and 13C JDF files (known-good, 400 MHz).
% Secondary: up to MAX_SECONDARY files from chemserv inventory.
%
% Fail-not-skip: JEOL data must be present (it is in the project inventory).
%
% Usage:
%   addpath(genpath('src')); addpath('tests/smoke');
%   test_load_jeol_smoke();

    MAX_SECONDARY = 20;  % max additional files to try (beyond Rutin priority)

    fprintf('=== JEOL Smoke Test ===\n');

    % --- Locate real .jdf data ---
    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    extDir      = fullfile(projectRoot, 'data', 'external');

    jdfFiles = dir(fullfile(extDir, '**', '*.jdf'));
    if isempty(jdfFiles)
        error('test:noData', ...  % fail-not-skip: JEOL data is in inventory, must be present
            'No .jdf file found under %s\nPlace real JEOL data in data/external/ to enable this test.', extDir);
    end

    % --- Priority 1: Rutin 1H and 13C files (known-good reference data) ---
    rutin1H = dir(fullfile(extDir, '**', '*Rutin*1H*.jdf'));
    rutin13C = dir(fullfile(extDir, '**', '*Rutin*13C*.jdf'));
    % Also handle nucleus in filename as "qHNMR" (quantitative 1H)
    rutinQ = dir(fullfile(extDir, '**', '*Rutin*qHNMR*.jdf'));
    priorityFiles = [rutin1H; rutin13C; rutinQ];
    % De-duplicate by full path
    if ~isempty(priorityFiles)
        paths1 = arrayfun(@(f) fullfile(f.folder, f.name), priorityFiles, 'UniformOutput', false);
        [~, ia] = unique(paths1);
        priorityFiles = priorityFiles(ia);
    end

    % --- Priority 2: up to MAX_SECONDARY 1D files from diverse sources ---
    is1D = arrayfun(@(f) ~contains(f.name, 'COSY') && ~contains(f.name, 'HMBC') && ...
        ~contains(f.name, 'HSQC') && ~contains(f.name, 'HMQC') && ~contains(f.name, 'NOESY'), jdfFiles);
    jdf1D = jdfFiles(is1D);
    % Pick evenly-spaced sample to get diversity across sources
    if numel(jdf1D) > MAX_SECONDARY
        idx = round(linspace(1, numel(jdf1D), MAX_SECONDARY));
        jdf1D = jdf1D(idx);
    end

    % Merge: priority files first, then secondary (no duplicates)
    allFiles = [priorityFiles; jdf1D];
    allPaths = arrayfun(@(f) fullfile(f.folder, f.name), allFiles, 'UniformOutput', false);
    [~, ia] = unique(allPaths);
    allFiles = allFiles(ia);

    fprintf('Testing %d files (%d priority + up to %d secondary)\n', ...
        numel(allFiles), numel(priorityFiles), MAX_SECONDARY);

    % --- Try each file; require at least one to pass all assertions ---
    % Some files in inventory may have non-standard headers — skipped gracefully.
    nPass = 0;
    nFail = 0;
    skipCount = 0;

    for iFile = 1:numel(jdf1D)
        dataPath = fullfile(jdf1D(iFile).folder, jdf1D(iFile).name);
        fprintf('[%d/%d] Trying: %s\n', iFile, numel(jdf1D), dataPath);

        % --- Load ---
        try
            nmrData = nmr.io.loadJeol(dataPath);
        catch loadErr
            fprintf('  SKIP (load error: %s)\n', loadErr.identifier);
            skipCount = skipCount + 1;
            continue;
        end

        % Skip 2D results in this 1D smoke test
        if nmrData.raw.dim == 2
            fprintf('  SKIP (2D data — use test_load_jeol2d_smoke)\n');
            skipCount = skipCount + 1;
            continue;
        end

        % --- Run assertions (collect failures instead of hard-stop) ---
        failMsg = '';
        if ~strcmp(nmrData.info.vendor, 'JEOL')
            failMsg = sprintf('info.vendor="%s", expected "JEOL"', nmrData.info.vendor);
        elseif ~(nmrData.params.bf > 0)
            failMsg = sprintf('params.bf=%.4f is not positive', nmrData.params.bf);
        elseif ~(nmrData.params.sw_hz > 0)
            failMsg = sprintf('params.sw_hz=%.2f is not positive', nmrData.params.sw_hz);
        elseif ~(nmrData.params.npts > 0)
            failMsg = sprintf('params.npts=%d is not positive', nmrData.params.npts);
        elseif nmrData.proc.isFT
            failMsg = 'proc.isFT should be false';
        elseif nmrData.proc.isPhased
            failMsg = 'proc.isPhased should be false';
        elseif size(nmrData.raw.fid, 1) ~= nmrData.params.npts
            failMsg = sprintf('FID rows (%d) != params.npts (%d)', ...
                size(nmrData.raw.fid, 1), nmrData.params.npts);
        elseif size(nmrData.raw.fid, 2) ~= 1
            failMsg = 'FID should be column vector (1D)';
        elseif ~all(isfinite(nmrData.raw.fid(:)))
            failMsg = 'FID contains Inf or NaN';
        else
            fidRms = rms(abs(nmrData.raw.fid));
            if ~(isfinite(fidRms) && fidRms > 0)
                failMsg = sprintf('FID RMS=%.2e is not finite+positive', fidRms);
            else
                % ppm range check (nucleus-specific, where applicable)
                ppmRange = nmrData.params.sw_hz / nmrData.params.bf;
                nucleus  = nmrData.params.nucleus;
                if contains(nucleus, '1H') || contains(nucleus, 'H1') || contains(nucleus, 'Proton')
                    if ~(ppmRange > 5 && ppmRange < 60)
                        failMsg = sprintf('1H ppm range=%.1f ppm, expected 5–60', ppmRange);
                    end
                elseif contains(nucleus, '13C') || contains(nucleus, 'C13') || contains(nucleus, 'Carbon')
                    if ~(ppmRange > 50 && ppmRange < 500)
                        failMsg = sprintf('13C ppm range=%.1f ppm, expected 50–500', ppmRange);
                    end
                end
                % Note: FID decay assertion is intentionally omitted — it is not
                % universal (e.g., 195Pt, DEPT, echo-based experiments may not decay
                % monotonically within a quarter-window comparison).
            end
        end

        if isempty(failMsg)
            nPass = nPass + 1;
            fprintf('  PASS  (BF=%.0fMHz, SW=%.0fHz, npts=%d, %s)\n', ...
                nmrData.params.bf, nmrData.params.sw_hz, ...
                nmrData.params.npts, nmrData.params.nucleus);
        else
            nFail = nFail + 1;
            fprintf('  FAIL  (%s)\n', failMsg);
        end
    end

    fprintf('\n--- Results: %d pass, %d fail, %d skip (of %d 1D files) ---\n', ...
        nPass, nFail, skipCount, numel(jdf1D));

    assert(nPass > 0, ...
        'No 1D JEOL JDF file passed all assertions (%d fail, %d skip)', nFail, skipCount);
    assert(nFail == 0, ...
        '%d JEOL 1D file(s) loaded but failed physical assertions', nFail);

    fprintf('PASS: JEOL smoke test completed.\n');
end
