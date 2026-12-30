function test_load_jcampdx_smoke()
% test_load_jcampdx_smoke  Smoke tests for nmr.io.loadJcampDx (JDX-8)
%
% Tests four JCAMP-DX scenarios:
%   JDX-S1 : 1H SPECTRUM (AFFN, ppm axis)       -- JDX-8 proxy
%   JDX-S2 : 13C SPECTRUM (AFFN, ppm axis)       -- JDX-8 proxy
%   JDX-S3 : 1H FID (AFFN, real-only)
%   JDX-S4 : 1H SPECTRUM ASDF/SQZ compression
%
% Data priority:
%   1. Real SDBS files in data/external/sdbs/  (if present)
%   2. Synthetic SDBS-format files in data/synthetic/jcampdx/  (always present)
%
% Real SDBS files are NOT required for CI.  To add real data, place
% SDBS JCAMP-DX downloads under data/external/sdbs/ and follow the naming
% convention: sdbs_<sdbsno>_<name>_<nucleus>.jdx  (e.g. sdbs_1316_ethanol_1H.jdx)
%
% Usage:
%   addpath(genpath('src')); addpath('tests/smoke');
%   test_load_jcampdx_smoke();

    nmr.util.log.info('=== JCAMP-DX Smoke Test (JDX-8) ===');

    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    sdbsDir   = fullfile(projectRoot, 'data', 'external', 'sdbs');
    synthDir  = fullfile(projectRoot, 'data', 'synthetic', 'jcampdx');
    passCount = 0;

    %% JDX-S1: 1H NMR SPECTRUM (AFFN, XUNITS=PPM)
    [f, isReal] = pickFile(sdbsDir, synthDir, ...
        'sdbs_*_1H*.jdx',  'synth_1H_500MHz_ethanol.jdx');
    label = 'JDX-S1 1H SPECTRUM (AFFN)';
    if isReal
        nmr.util.log.info('[REAL SDBS] %s', f);
    end

    nmrData = nmr.io.loadJcampDx(f);

    assert(strcmp(nmrData.info.vendor, 'JCAMP-DX'), '[%s] vendor', label);
    assert(strcmp(nmrData.params.nucleus, '1H'),    '[%s] nucleus=1H', label);
    assert(nmrData.params.bf > 50,                  '[%s] bf>50 MHz', label);
    assert(nmrData.params.sw_hz > 100,              '[%s] sw_hz>100', label);
    assert(nmrData.params.npts > 0,                 '[%s] npts>0', label);
    assert(nmrData.proc.isFT,                       '[%s] isFT=true for SPECTRUM', label);
    assert(isempty(nmrData.raw.fid),                '[%s] raw.fid=[] for spectrum (ADR-025)', label);
    assert(~isempty(nmrData.spec.data),             '[%s] spec.data not empty', label);
    assert(numel(nmrData.spec.ppm) == nmrData.params.npts, ...
        '[%s] ppm axis length matches npts', label);
    assert(all(isfinite(real(nmrData.spec.data))),  '[%s] spec.data finite', label);
    if ~isReal
        % Synthetic file: known values
        assert(nmrData.params.bf > 499 && nmrData.params.bf < 501, ...
            '[%s] synthetic bf~500 MHz, got %.2f', label, nmrData.params.bf);
        assert(nmrData.params.sw_hz > 5900 && nmrData.params.sw_hz < 6100, ...
            '[%s] synthetic sw_hz~6000 Hz, got %.1f', label, nmrData.params.sw_hz);
        assert(nmrData.params.npts == 8192, ...
            '[%s] synthetic npts=8192, got %d', label, nmrData.params.npts);
        % ppm axis should be descending (high-ppm at index 1)
        assert(nmrData.spec.ppm(1) > nmrData.spec.ppm(end), ...
            '[%s] ppm axis should be descending', label);
        % Signal should be present (Lorentzian peaks)
        assert(max(abs(nmrData.spec.data)) > 0, '[%s] max intensity > 0', label);
    end
    nmr.util.log.info('[PASS] %s  bf=%.2f MHz  sw=%.0f Hz  npts=%d', ...
        label, nmrData.params.bf, nmrData.params.sw_hz, nmrData.params.npts);
    passCount = passCount + 1;

    %% JDX-S2: 13C NMR SPECTRUM (AFFN, XUNITS=PPM)
    [f, isReal] = pickFile(sdbsDir, synthDir, ...
        'sdbs_*_13C*.jdx', 'synth_13C_125MHz_caffeine.jdx');
    label = 'JDX-S2 13C SPECTRUM (AFFN)';
    if isReal
        nmr.util.log.info('[REAL SDBS] %s', f);
    end

    nmrData = nmr.io.loadJcampDx(f);

    assert(strcmp(nmrData.info.vendor, 'JCAMP-DX'), '[%s] vendor', label);
    assert(strcmp(nmrData.params.nucleus, '13C'),   '[%s] nucleus=13C', label);
    assert(nmrData.params.bf > 50,                  '[%s] bf>50 MHz', label);
    assert(nmrData.params.sw_hz > 100,              '[%s] sw_hz>100', label);
    assert(nmrData.proc.isFT,                       '[%s] isFT=true', label);
    assert(isempty(nmrData.raw.fid),                '[%s] raw.fid=[] (ADR-025)', label);
    assert(~isempty(nmrData.spec.data),             '[%s] spec.data not empty', label);
    assert(numel(nmrData.spec.ppm) == nmrData.params.npts, ...
        '[%s] ppm axis length', label);
    if ~isReal
        assert(nmrData.params.bf > 124 && nmrData.params.bf < 127, ...
            '[%s] synthetic bf~125 MHz, got %.2f', label, nmrData.params.bf);
        assert(nmrData.params.npts == 16384, ...
            '[%s] synthetic npts=16384, got %d', label, nmrData.params.npts);
    end
    nmr.util.log.info('[PASS] %s  bf=%.2f MHz  sw=%.0f Hz  npts=%d', ...
        label, nmrData.params.bf, nmrData.params.sw_hz, nmrData.params.npts);
    passCount = passCount + 1;

    %% JDX-S3: 1H NMR FID (AFFN, real-only)
    label = 'JDX-S3 1H FID (AFFN real-only)';
    f = fullfile(synthDir, 'synth_1H_300MHz_fid.jdx');
    if ~isfile(f)
        error('test:noSyntheticData', ...
            'Synthetic FID file not found: %s\nRun tools/generate_jcampdx_smoke_data.py', f);
    end

    nmrData = nmr.io.loadJcampDx(f);

    assert(strcmp(nmrData.info.vendor, 'JCAMP-DX'), '[%s] vendor', label);
    assert(strcmp(nmrData.params.nucleus, '1H'),    '[%s] nucleus', label);
    assert(~nmrData.proc.isFT,                      '[%s] isFT=false for FID', label);
    assert(~isempty(nmrData.raw.fid),               '[%s] raw.fid not empty', label);
    assert(iscolumn(nmrData.raw.fid),               '[%s] raw.fid is column vector', label);
    % Real-only FID: imaginary part set to 0 (loadJcampDx warns about this)
    assert(all(imag(nmrData.raw.fid) == 0),         '[%s] imag(fid)=0 (real-only)', label);
    assert(max(abs(nmrData.raw.fid)) > 0,           '[%s] FID not all-zero', label);
    assert(nmrData.params.bf > 299 && nmrData.params.bf < 301, ...
        '[%s] bf~300 MHz, got %.2f', label, nmrData.params.bf);
    assert(nmrData.params.npts == 16384, ...
        '[%s] npts=16384, got %d', label, nmrData.params.npts);
    % FID should decay
    npts = nmrData.params.npts;
    rmsFirst = rms(abs(nmrData.raw.fid(1:round(npts/4))));
    rmsLast  = rms(abs(nmrData.raw.fid(end-round(npts/4)+1:end)));
    assert(rmsFirst > rmsLast, ...
        '[%s] FID should decay (first=%.2e > last=%.2e)', label, rmsFirst, rmsLast);
    nmr.util.log.info('[PASS] %s  bf=%.2f MHz  sw=%.0f Hz  npts=%d', ...
        label, nmrData.params.bf, nmrData.params.sw_hz, nmrData.params.npts);
    passCount = passCount + 1;

    %% JDX-S4: 1H SPECTRUM ASDF/SQZ compression
    label = 'JDX-S4 1H SPECTRUM (ASDF/SQZ)';
    f = fullfile(synthDir, 'synth_1H_400MHz_asdf_sqz.jdx');
    if ~isfile(f)
        error('test:noSyntheticData', ...
            'Synthetic ASDF file not found: %s\nRun tools/generate_jcampdx_smoke_data.py', f);
    end

    nmrData = nmr.io.loadJcampDx(f);

    assert(strcmp(nmrData.info.vendor, 'JCAMP-DX'), '[%s] vendor', label);
    assert(strcmp(nmrData.params.nucleus, '1H'),    '[%s] nucleus', label);
    assert(nmrData.proc.isFT,                       '[%s] isFT=true', label);
    assert(isempty(nmrData.raw.fid),                '[%s] raw.fid=[]', label);
    assert(~isempty(nmrData.spec.data),             '[%s] spec.data not empty', label);
    assert(nmrData.params.bf > 399 && nmrData.params.bf < 401, ...
        '[%s] bf~400 MHz, got %.2f', label, nmrData.params.bf);
    assert(nmrData.params.npts == 16384, ...
        '[%s] npts=16384, got %d', label, nmrData.params.npts);
    % SQZ decoding: signal should be present in acetone region (~2.2 ppm)
    assert(max(abs(nmrData.spec.data)) > 0, '[%s] max intensity > 0', label);
    % ppm range check for 1H at 400 MHz (SW ~20 ppm)
    ppmRange = nmrData.params.sw_hz / nmrData.params.bf;
    assert(ppmRange > 5 && ppmRange < 60, ...
        '[%s] 1H ppm range 5-60, got %.1f', label, ppmRange);
    nmr.util.log.info('[PASS] %s  bf=%.2f MHz  sw=%.0f Hz  npts=%d', ...
        label, nmrData.params.bf, nmrData.params.sw_hz, nmrData.params.npts);
    passCount = passCount + 1;

    %% Summary
    nmr.util.log.info('');
    nmr.util.log.info('--- JCAMP-DX Smoke Test Summary ---');
    nmr.util.log.info('  PASS: %d / 4', passCount);
    if passCount == 4
        nmr.util.log.info('  ALL PASS (JDX-8 satisfied)');
    end
    nmr.util.log.info('  Synthetic data: %s', synthDir);
    nmr.util.log.info('  Real SDBS dir : %s', sdbsDir);
    if ~isfolder(sdbsDir)
        nmr.util.log.info('  (SDBS real data not present -- see tools/download_jcampdx.py)');
    end

    %% IUPAC Official Test Files (optional, requires download_iupac_jcampdx.py)
    iupacDir = fullfile(projectRoot, 'data', 'external', 'iupac_jcampdx');
    if isfolder(iupacDir)
        nmr.util.log.info('');
        nmr.util.log.info('--- IUPAC Official Test Files (Phase B) ---');
        iupacPass = 0;
        iupacTotal = 0;
        iupacFail = 0;

        % JDX-I1: BRUKAFFN.DX  – Bruker 13C spectrum, AFFN (X++(Y..Y))
        [passed, failed] = runIupacTest(iupacDir, 'BRUKAFFN.DX', ...
            'JDX-I1 BRUKAFFN (AFFN spectrum)', @assertIupacSpectrum13C);
        iupacPass = iupacPass + passed;
        iupacFail = iupacFail + failed;
        iupacTotal = iupacTotal + 1;

        % JDX-I2: BRUKDIF.DX  – Bruker 13C spectrum, ASDF SQZ+DIF (same data, DIF delta encoding)
        [passed, failed] = runIupacTest(iupacDir, 'BRUKDIF.DX', ...
            'JDX-I2 BRUKDIF (ASDF SQZ+DIF spectrum)', @assertIupacSpectrum13C);
        iupacPass = iupacPass + passed;
        iupacFail = iupacFail + failed;
        iupacTotal = iupacTotal + 1;

        % JDX-I3: BRUKSQZ.DX  – Bruker 13C spectrum, ASDF SQZ (same data, SQZ encoding)
        [passed, failed] = runIupacTest(iupacDir, 'BRUKSQZ.DX', ...
            'JDX-I3 BRUKSQZ (ASDF SQZ spectrum)', @assertIupacSpectrum13C);
        iupacPass = iupacPass + passed;
        iupacFail = iupacFail + failed;
        iupacTotal = iupacTotal + 1;

        % JDX-I4: TESTSPEC.DX – ISAS 13C spectrum (ETHYLBENZOL, ASDF)
        [passed, failed] = runIupacTest(iupacDir, 'TESTSPEC.DX', ...
            'JDX-I4 TESTSPEC (ASDF spectrum)', @assertIupacSpectrum13C);
        iupacPass = iupacPass + passed;
        iupacFail = iupacFail + failed;
        iupacTotal = iupacTotal + 1;

        % JDX-I5: TEST32.DX   – ISAS 13C spectrum (ETHYLBENZOL, ASDF 32-bit integers)
        [passed, failed] = runIupacTest(iupacDir, 'TEST32.DX', ...
            'JDX-I5 TEST32 (ASDF 32-bit integers)', @assertIupacSpectrum13C);
        iupacPass = iupacPass + passed;
        iupacFail = iupacFail + failed;
        iupacTotal = iupacTotal + 1;

        % JDX-I6: TESTFID.DX  – NTuple FID (ASDF, Real+Imag pages) [B-NTuple]
        [passed, failed] = runIupacTest(iupacDir, 'TESTFID.DX', ...
            'JDX-I6 TESTFID (NTuple FID)', ...
            @(d) assertNtupleFid(d));
        iupacPass = iupacPass + passed;
        iupacFail = iupacFail + failed;
        iupacTotal = iupacTotal + 1;

        % JDX-I7: BRUKNTUP.DX – Bruker 13C NTuple SPECTRUM (R+I pages) [D-1]
        [passed, failed] = runIupacTest(iupacDir, 'BRUKNTUP.DX', ...
            'JDX-I7 BRUKNTUP (NTuple SPECTRUM)', @assertIupacSpectrum13C);
        iupacPass = iupacPass + passed;
        iupacFail = iupacFail + failed;
        iupacTotal = iupacTotal + 1;

        % JDX-I8: TESTNTUP.DX – ISAS 13C NTuple SPECTRUM (R+I pages) [JDX-7]
        [passed, failed] = runIupacTest(iupacDir, 'TESTNTUP.DX', ...
            'JDX-I8 TESTNTUP (ISAS NTuple SPECTRUM)', @assertIupacSpectrum13C);
        iupacPass = iupacPass + passed;
        iupacFail = iupacFail + failed;
        iupacTotal = iupacTotal + 1;

        nmr.util.log.info('  IUPAC PASS: %d / %d', iupacPass, iupacTotal);
        if iupacPass == iupacTotal
            nmr.util.log.info('  IUPAC ALL PASS');
        end
        if iupacFail > 0
            error('test:failed', 'IUPAC JCAMP-DX: %d file(s) failed', iupacFail);
        end
    else
        nmr.util.log.info('');
        nmr.util.log.info('(IUPAC test data not found -- run: python tools/download_iupac_jcampdx.py)');
    end
end


%% ── Local helpers ────────────────────────────────────────────────────────────

function [passed, failed] = runIupacTest(iupacDir, filename, label, assertFn)
%runIupacTest  Load one IUPAC file and run assertFn(nmrData).
% passed / failed are 1 or 0; both are 0 when the file is absent (SKIP).
    passed = 0;
    failed = 0;
    f = fullfile(iupacDir, filename);
    if ~isfile(f)
        nmr.util.log.warn('[SKIP] %s -- file not found', label);
        return;
    end
    try
        nmrData = nmr.io.loadJcampDx(f);
        assertFn(nmrData);
        nmr.util.log.info('[PASS] %s  bf=%.1f MHz  npts=%d', ...
            label, nmrData.params.bf, nmrData.params.npts);
        passed = 1;
    catch ME
        nmr.util.log.warn('[FAIL] %s -- %s', label, ME.message);
        failed = 1;
    end
end

function assertIupacSpectrum13C(d)
%assertIupacSpectrum13C  Assertions for IUPAC standard 13C NMR spectrum files.
%
% Applies to: BRUKAFFN.DX, BRUKDIF.DX, BRUKSQZ.DX, TESTSPEC.DX, TEST32.DX
% All share: nucleus=13C, bf~100.4 MHz, npts=16384, XUNITS=HZ, sw_hz~35 kHz.
    assert(d.proc.isFT,           'isFT must be true for spectrum input');
    assert(isempty(d.raw.fid),    'raw.fid must be [] for spectrum (ADR-025)');
    assert(~isempty(d.spec.data), 'spec.data must not be empty');
    assert(strcmp(d.info.vendor, 'JCAMP-DX'), ...
        'vendor must be JCAMP-DX, got %s', d.info.vendor);
    assert(d.params.npts == 16384, ...
        'npts must be 16384, got %d', d.params.npts);
    assert(d.params.bf > 99 && d.params.bf < 102, ...
        'bf must be ~100.4 MHz, got %.2f', d.params.bf);
    assert(strcmp(d.params.nucleus, '13C'), ...
        'nucleus must be 13C, got %s', d.params.nucleus);
    assert(d.params.sw_hz > 30000 && d.params.sw_hz < 40000, ...
        'sw_hz must be 30-40 kHz (~35268 Hz), got %.0f', d.params.sw_hz);
    assert(numel(d.spec.ppm) == d.params.npts, ...
        'spec.ppm length (%d) must equal npts (%d)', numel(d.spec.ppm), d.params.npts);
    assert(max(abs(d.spec.data)) > 0, 'max intensity must be > 0');
    % ADR-006: ppm axis must be descending (high ppm at index 1)
    assert(d.spec.ppm(1) > d.spec.ppm(end), ...
        'ppm axis must be descending (ADR-006): got [%.1f ... %.1f]', ...
        d.spec.ppm(1), d.spec.ppm(end));
end

function assertNtupleFid(d)
%assertNtupleFid  Assertions for TESTFID.DX NTuple FID output.
    assert(~d.proc.isFT,           'TESTFID: isFT must be false');
    assert(~isempty(d.raw.fid),    'TESTFID: raw.fid must not be empty');
    assert(iscolumn(d.raw.fid),    'TESTFID: raw.fid must be column vector');
    assert(~isreal(d.raw.fid),     'TESTFID: raw.fid must be complex');
    assert(d.params.npts == 16384, 'TESTFID: npts must be 16384');
    assert(d.params.bf > 99 && d.params.bf < 102, ...
        'TESTFID: bf~100.4 MHz, got %.2f', d.params.bf);
    assert(strcmp(d.params.nucleus, '13C'), ...
        'TESTFID: nucleus=13C, got %s', d.params.nucleus);
    assert(d.params.sw_hz > 20000 && d.params.sw_hz < 28000, ...
        'TESTFID: sw_hz 20-28 kHz, got %.0f', d.params.sw_hz);
    % FID should start large and decay
    n = numel(d.raw.fid);
    rmsFirst = rms(abs(d.raw.fid(1 : round(n/8))));
    rmsLast  = rms(abs(d.raw.fid(end - round(n/8) + 1 : end)));
    assert(rmsFirst > rmsLast, ...
        'TESTFID: FID should decay (first rms=%.1f > last rms=%.1f)', rmsFirst, rmsLast);
end

function [filePath, isReal] = pickFile(sdbsDir, synthDir, sdbsGlob, synthFile)
% pickFile  Return the best available file: real SDBS first, else synthetic.
%
%   sdbsGlob : glob pattern to match inside sdbsDir (e.g. 'sdbs_*_1H*.jdx')
%   synthFile: fallback filename in synthDir

    isReal = false;
    filePath = '';

    % Try real SDBS file
    if isfolder(sdbsDir)
        hits = dir(fullfile(sdbsDir, sdbsGlob));
        if ~isempty(hits)
            filePath = fullfile(hits(1).folder, hits(1).name);
            isReal   = true;
            return;
        end
    end

    % Fallback to synthetic
    filePath = fullfile(synthDir, synthFile);
    if ~isfile(filePath)
        error('test:noData', ...
            ['Neither real SDBS data nor synthetic fallback found.\n' ...
             'Synthetic file expected: %s\n' ...
             'Run: python tools/generate_jcampdx_smoke_data.py'], filePath);
    end
end
