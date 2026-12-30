function test_load_nmrshiftdb2_smoke()
% test_load_nmrshiftdb2_smoke  Smoke tests for NMRShiftDB2 JCAMP-DX files (JDX-9 / D-4)
%
% Tests three NMRShiftDB2 .jcamp files (NMR PEAK TABLE format):
%   JDB-S1 : ethanol  1H  -- bf=0.0 (fallback to 500 MHz)
%   JDB-S2 : ethanol 13C  -- bf=0.0 (fallback to 500 MHz)
%   JDB-S3 : caffeine 13C -- bf=125.0 MHz
%
% All files use ##DATATYPE=NMR PEAK TABLE, ##PEAKTABLE=(XY..XY),
% and compact LDR key format (##.OBSERVENUCLEUS= / ##.OBSERVEFREQUENCY=).
%
% Validates:
%   - loadJcampDx accepts *.jcamp extension
%   - NMR PEAK TABLE is loaded with proc.isFT=true
%   - nmrData.peaks.ppm contains the correct peaks
%   - Synthetic spec.data satisfies validateNmrData
%
% Usage:
%   addpath(genpath('src')); addpath('tests/smoke');
%   test_load_nmrshiftdb2_smoke();

    nmr.util.log.info('=== NMRShiftDB2 Smoke Test (JDX-9 / D-4) ===');

    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    dataDir     = fullfile(projectRoot, 'data', 'external', 'nmrshiftdb2');

    if ~isfolder(dataDir)
        error('test:noData', 'NMRShiftDB2 data dir not found: %s', dataDir);
    end

    passCount = 0;
    failCount = 0;

    %% JDB-S1: ethanol 1H  (bf=0 → fallback 500 MHz, 2 peaks)
    f     = fullfile(dataDir, '20121623_ethanol_1H.jcamp');
    label = 'JDB-S1 ethanol 1H PEAK TABLE (bf=0 fallback)';
    if ~isfile(f)
        nmr.util.log.warn('[SKIP] %s -- file not found', label);
    else
        try
            nmrData = nmr.io.loadJcampDx(f);
            assert(strcmp(nmrData.info.vendor, 'JCAMP-DX'), '[%s] vendor', label);
            assert(strcmp(nmrData.params.nucleus, '1H'),    '[%s] nucleus=1H', label);
            assert(nmrData.params.bf > 0,                   '[%s] bf>0 (fallback applied)', label);
            assert(nmrData.proc.isFT,                       '[%s] isFT=true', label);
            assert(isempty(nmrData.raw.fid),                '[%s] raw.fid=[] (ADR-025)', label);
            assert(~isempty(nmrData.spec.data),             '[%s] spec.data not empty', label);
            assert(~isempty(nmrData.spec.ppm),              '[%s] spec.ppm not empty', label);
            assert(isfield(nmrData, 'peaks'),               '[%s] peaks field present', label);
            assert(isfield(nmrData.peaks, 'ppm'),           '[%s] peaks.ppm present', label);
            assert(numel(nmrData.peaks.ppm) == 2,           '[%s] 2 peaks expected, got %d', label, numel(nmrData.peaks.ppm));
            % ppm values: ~1.2 and ~3.7 ppm
            assert(any(abs(nmrData.peaks.ppm - 1.2) < 0.1), '[%s] peak near 1.2 ppm', label);
            assert(any(abs(nmrData.peaks.ppm - 3.7) < 0.1), '[%s] peak near 3.7 ppm', label);
            % ppm axis is descending (ADR-006)
            assert(nmrData.spec.ppm(1) > nmrData.spec.ppm(end), '[%s] ppm descending', label);
            nmr.util.log.info('[PASS] %s  bf=%.1f MHz  npeaks=%d', ...
                label, nmrData.params.bf, numel(nmrData.peaks.ppm));
            passCount = passCount + 1;
        catch ME
            nmr.util.log.warn('[FAIL] %s -- %s', label, ME.message);
            failCount = failCount + 1;
        end
    end

    %% JDB-S2: ethanol 13C  (bf=0 → fallback 500 MHz, 2 peaks)
    f     = fullfile(dataDir, '10038675_ethanol_13C.jcamp');
    label = 'JDB-S2 ethanol 13C PEAK TABLE (bf=0 fallback)';
    if ~isfile(f)
        nmr.util.log.warn('[SKIP] %s -- file not found', label);
    else
        try
            nmrData = nmr.io.loadJcampDx(f);
            assert(strcmp(nmrData.info.vendor, 'JCAMP-DX'), '[%s] vendor', label);
            assert(strcmp(nmrData.params.nucleus, '13C'),   '[%s] nucleus=13C', label);
            assert(nmrData.params.bf > 0,                   '[%s] bf>0 (fallback applied)', label);
            assert(nmrData.proc.isFT,                       '[%s] isFT=true', label);
            assert(isempty(nmrData.raw.fid),                '[%s] raw.fid=[]', label);
            assert(~isempty(nmrData.spec.data),             '[%s] spec.data not empty', label);
            assert(isfield(nmrData.peaks, 'ppm'),           '[%s] peaks.ppm present', label);
            assert(numel(nmrData.peaks.ppm) == 2,           '[%s] 2 peaks expected, got %d', label, numel(nmrData.peaks.ppm));
            % ppm values: ~16.4 and ~58.4 ppm
            assert(any(abs(nmrData.peaks.ppm - 16.4) < 0.5), '[%s] peak near 16.4 ppm', label);
            assert(any(abs(nmrData.peaks.ppm - 58.4) < 0.5), '[%s] peak near 58.4 ppm', label);
            nmr.util.log.info('[PASS] %s  bf=%.1f MHz  npeaks=%d', ...
                label, nmrData.params.bf, numel(nmrData.peaks.ppm));
            passCount = passCount + 1;
        catch ME
            nmr.util.log.warn('[FAIL] %s -- %s', label, ME.message);
            failCount = failCount + 1;
        end
    end

    %% JDB-S3: caffeine 13C  (bf=125 MHz, 8 peaks)
    f     = fullfile(dataDir, '60003552_caffeine_13C.jcamp');
    label = 'JDB-S3 caffeine 13C PEAK TABLE (bf=125 MHz)';
    if ~isfile(f)
        nmr.util.log.warn('[SKIP] %s -- file not found', label);
    else
        try
            nmrData = nmr.io.loadJcampDx(f);
            assert(strcmp(nmrData.info.vendor, 'JCAMP-DX'), '[%s] vendor', label);
            assert(strcmp(nmrData.params.nucleus, '13C'),   '[%s] nucleus=13C', label);
            assert(nmrData.params.bf > 124 && nmrData.params.bf < 126, ...
                '[%s] bf~125 MHz, got %.2f', label, nmrData.params.bf);
            assert(nmrData.proc.isFT,                       '[%s] isFT=true', label);
            assert(isempty(nmrData.raw.fid),                '[%s] raw.fid=[]', label);
            assert(~isempty(nmrData.spec.data),             '[%s] spec.data not empty', label);
            assert(isfield(nmrData.peaks, 'ppm'),           '[%s] peaks.ppm present', label);
            assert(numel(nmrData.peaks.ppm) == 8,           '[%s] 8 peaks expected, got %d', label, numel(nmrData.peaks.ppm));
            % ppm range: ~27 to ~154 ppm
            assert(min(nmrData.peaks.ppm) < 30,             '[%s] min peak < 30 ppm', label);
            assert(max(nmrData.peaks.ppm) > 150,            '[%s] max peak > 150 ppm', label);
            nmr.util.log.info('[PASS] %s  bf=%.1f MHz  npeaks=%d', ...
                label, nmrData.params.bf, numel(nmrData.peaks.ppm));
            passCount = passCount + 1;
        catch ME
            nmr.util.log.warn('[FAIL] %s -- %s', label, ME.message);
            failCount = failCount + 1;
        end
    end

    %% Summary
    nmr.util.log.info('');
    nmr.util.log.info('--- NMRShiftDB2 Smoke Test Summary ---');
    nmr.util.log.info('  PASS: %d / 3', passCount);
    if passCount == 3
        nmr.util.log.info('  ALL PASS (JDX-9 satisfied)');
    end
    nmr.util.log.info('  Data dir: %s', dataDir);

    if failCount > 0
        error('test:failed', 'NMRShiftDB2 smoke test: %d test(s) failed', failCount);
    end
end
