function test_load_nmrml_smoke()
% test_load_nmrml_smoke  nmrML Examples 1/2/3 + NML-5 synthetic .nmrML smoke tests
%
% Test cases:
%   NMRML_001: data/external/nmrml_ex1_varian_hop/FAM013_AHTM.PROTON_04.fid
%              Varian VNMRS 600MHz, s2pul 1H, CD3OD, np=65536
%   NMRML_002: data/external/nmrml_ex2_bruker_tomato/MMBBI_10M12-CE01-1a/1
%              Bruker AVANCE III 500MHz, zg 1H, D2O, TD=32768
%   NMRML_003: data/external/nmrml_ex3_varian_hmdb00005/HMDB00005.fid
%              Varian 500MHz, metnoesy 1H, D2O, np=48002 (2-Ketobutyric acid)
%   NMRML_005 (NML-5): data/synthetic/nmrml/synth_1H_500MHz.nmrML
%              Synthetic 1H FID via nmr.io.loadNmrMl (always present)
%
% Usage:
%   addpath(genpath('src')); addpath('tests/smoke');
%   test_load_nmrml_smoke();

    nmr.util.log.info('=== nmrML Examples Smoke Test (NMRML_001/002/003 + NML-5) ===');

    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    passCount = 0;
    skipCount = 0;
    results = struct();

    % ===== NMRML_001: Varian hop (s2pul, CD3OD, 600MHz) =====
    label = 'NMRML_001 (Varian hop)';
    dataPath = fullfile(projectRoot, 'data', 'external', ...
        'nmrml_ex1_varian_hop', 'FAM013_AHTM.PROTON_04.fid');
    if ~isfolder(dataPath)
        nmr.util.log.warn('[SKIP] %s: data not found at %s', label, dataPath);
        skipCount = skipCount + 1;
        results(1).id = 'NMRML_001'; results(1).status = 'skip';
    else
        nmrData = nmr.io.loadVarian(dataPath);

        assert(strcmp(nmrData.info.vendor, 'Varian'),      '[%s] vendor', label);
        assert(strcmp(nmrData.params.nucleus, '1H'),       '[%s] nucleus', label);
        assert(nmrData.params.bf > 598 && nmrData.params.bf < 601, ...
            '[%s] sfrq should be ~599.8 MHz, got %.3f', label, nmrData.params.bf);
        assert(nmrData.params.sw_hz > 11900 && nmrData.params.sw_hz < 12100, ...
            '[%s] sw should be ~12019 Hz, got %.1f', label, nmrData.params.sw_hz);
        assert(nmrData.params.npts == 32768, ...
            '[%s] npts should be 32768, got %d', label, nmrData.params.npts);
        assert(size(nmrData.raw.fid, 1) == 32768, '[%s] FID rows', label);
        assert(size(nmrData.raw.fid, 2) == 1,     '[%s] FID cols=1 (1D)', label);
        assert(~isreal(nmrData.raw.fid),           '[%s] FID complex', label);

        nanCount = sum(isnan(nmrData.raw.fid));
        assert(nanCount == 0, '[%s] NaN in FID: %d', label, nanCount);

        fidRms = rms(abs(nmrData.raw.fid));
        assert(isfinite(fidRms) && fidRms > 0, '[%s] FID RMS finite+positive', label);

        npts = nmrData.params.npts;
        rmsFirst = rms(abs(nmrData.raw.fid(1:round(npts/4))));
        rmsLast  = rms(abs(nmrData.raw.fid(end-round(npts/4)+1:end)));
        assert(rmsFirst > rmsLast, ...
            '[%s] FID should decay (first=%.2e, last=%.2e)', label, rmsFirst, rmsLast);

        nmr.util.log.info('[PASS] %s  bf=%.3f MHz  sw=%.0f Hz  npts=%d  NaN=%d  RMS=%.2e', ...
            label, nmrData.params.bf, nmrData.params.sw_hz, nmrData.params.npts, nanCount, fidRms);
        passCount = passCount + 1;
        results(1).id = 'NMRML_001'; results(1).status = 'pass';
    end

    % ===== NMRML_002: Bruker tomato (zg, D2O, 500MHz) =====
    label = 'NMRML_002 (Bruker tomato)';
    dataPath = fullfile(projectRoot, 'data', 'external', ...
        'nmrml_ex2_bruker_tomato', 'MMBBI_10M12-CE01-1a', '1');
    if ~isfolder(dataPath)
        nmr.util.log.warn('[SKIP] %s: data not found at %s', label, dataPath);
        skipCount = skipCount + 1;
        results(2).id = 'NMRML_002'; results(2).status = 'skip';
    else
        nmrData = nmr.io.loadBruker(dataPath);

        assert(strcmp(nmrData.info.vendor, 'Bruker'),     '[%s] vendor', label);
        assert(strcmp(nmrData.params.nucleus, '1H'),      '[%s] nucleus', label);
        assert(nmrData.params.bf > 499 && nmrData.params.bf < 501, ...
            '[%s] BF1 should be ~500.16 MHz, got %.3f', label, nmrData.params.bf);
        assert(nmrData.params.sw_hz > 5900 && nmrData.params.sw_hz < 6100, ...
            '[%s] SW_h should be ~6002 Hz, got %.1f', label, nmrData.params.sw_hz);
        assert(nmrData.params.npts == 16384, ...
            '[%s] npts should be 16384 (TD/2), got %d', label, nmrData.params.npts);
        assert(nmrData.params.grpdly == 76, ...
            '[%s] GRPDLY should be 76, got %.1f', label, nmrData.params.grpdly);
        assert(size(nmrData.raw.fid, 1) == 16384, '[%s] FID rows', label);
        assert(size(nmrData.raw.fid, 2) == 1,     '[%s] FID cols=1 (1D)', label);
        assert(~isreal(nmrData.raw.fid),           '[%s] FID complex', label);

        nanCount = sum(isnan(nmrData.raw.fid));
        assert(nanCount == 0, '[%s] NaN in FID: %d', label, nanCount);

        fidRms = rms(abs(nmrData.raw.fid));
        assert(isfinite(fidRms) && fidRms > 0, '[%s] FID RMS finite+positive', label);

        assert(nmrData.proc.grpdly_corrected, '[%s] GRPDLY corrected flag', label);

        npts = nmrData.params.npts;
        rmsFirst = rms(abs(nmrData.raw.fid(1:round(npts/4))));
        rmsLast  = rms(abs(nmrData.raw.fid(end-round(npts/4)+1:end)));
        assert(rmsFirst > rmsLast, ...
            '[%s] FID should decay (first=%.2e, last=%.2e)', label, rmsFirst, rmsLast);

        nmr.util.log.info('[PASS] %s  bf=%.3f MHz  sw=%.0f Hz  npts=%d  NaN=%d  RMS=%.2e', ...
            label, nmrData.params.bf, nmrData.params.sw_hz, nmrData.params.npts, nanCount, fidRms);
        passCount = passCount + 1;
        results(2).id = 'NMRML_002'; results(2).status = 'pass';
    end

    % ===== NMRML_003: Varian HMDB00005 (metnoesy, D2O, 500MHz) =====
    label = 'NMRML_003 (Varian HMDB00005)';
    dataPath = fullfile(projectRoot, 'data', 'external', ...
        'nmrml_ex3_varian_hmdb00005', 'HMDB00005.fid');
    if ~isfolder(dataPath)
        nmr.util.log.warn('[SKIP] %s: data not found at %s', label, dataPath);
        skipCount = skipCount + 1;
        results(3).id = 'NMRML_003'; results(3).status = 'skip';
    else
        nmrData = nmr.io.loadVarian(dataPath);

        assert(strcmp(nmrData.info.vendor, 'Varian'),     '[%s] vendor', label);
        assert(strcmp(nmrData.params.nucleus, '1H'),      '[%s] nucleus', label);
        assert(nmrData.params.bf > 498 && nmrData.params.bf < 501, ...
            '[%s] sfrq should be ~499.8 MHz, got %.3f', label, nmrData.params.bf);
        assert(nmrData.params.sw_hz > 5900 && nmrData.params.sw_hz < 6100, ...
            '[%s] sw should be ~6000 Hz, got %.1f', label, nmrData.params.sw_hz);
        assert(nmrData.params.npts == 24001, ...
            '[%s] npts should be 24001 (np/2), got %d', label, nmrData.params.npts);
        assert(size(nmrData.raw.fid, 1) == 24001, '[%s] FID rows', label);
        assert(size(nmrData.raw.fid, 2) == 1,     '[%s] FID cols=1 (1D)', label);
        assert(~isreal(nmrData.raw.fid),           '[%s] FID complex', label);

        nanCount = sum(isnan(nmrData.raw.fid));
        assert(nanCount == 0, '[%s] NaN in FID: %d', label, nanCount);

        fidRms = rms(abs(nmrData.raw.fid));
        assert(isfinite(fidRms) && fidRms > 0, '[%s] FID RMS finite+positive', label);

        npts = nmrData.params.npts;
        rmsFirst = rms(abs(nmrData.raw.fid(1:round(npts/4))));
        rmsLast  = rms(abs(nmrData.raw.fid(end-round(npts/4)+1:end)));
        assert(rmsFirst > rmsLast, ...
            '[%s] FID should decay (first=%.2e, last=%.2e)', label, rmsFirst, rmsLast);

        nmr.util.log.info('[PASS] %s  bf=%.3f MHz  sw=%.0f Hz  npts=%d  NaN=%d  RMS=%.2e', ...
            label, nmrData.params.bf, nmrData.params.sw_hz, nmrData.params.npts, nanCount, fidRms);
        passCount = passCount + 1;
        results(3).id = 'NMRML_003'; results(3).status = 'pass';
    end

    % ===== NMRML_005 (NML-5): synthetic .nmrML file via nmr.io.loadNmrMl =====
    label = 'NMRML_005 NML-5 (synthetic .nmrML via loadNmrMl)';
    synthNmrMlPath = fullfile(projectRoot, 'data', 'synthetic', 'nmrml', 'synth_1H_500MHz.nmrML');
    if ~isfile(synthNmrMlPath)
        nmr.util.log.warn('[SKIP] %s: synthetic file not found at %s', label, synthNmrMlPath);
        skipCount = skipCount + 1;
        results(4).id = 'NMRML_005'; results(4).status = 'skip';
    else
        nmrData = nmr.io.loadNmrMl(synthNmrMlPath);

        assert(strcmp(nmrData.info.vendor, 'nmrML'),    '[%s] vendor=nmrML', label);
        assert(strcmp(nmrData.params.nucleus, '1H'),    '[%s] nucleus=1H', label);
        assert(nmrData.params.bf > 499 && nmrData.params.bf < 501, ...
            '[%s] bf~500 MHz, got %.2f', label, nmrData.params.bf);
        assert(nmrData.params.sw_hz > 5900 && nmrData.params.sw_hz < 6100, ...
            '[%s] sw_hz~6000 Hz, got %.1f', label, nmrData.params.sw_hz);
        assert(nmrData.params.npts == 8192, ...
            '[%s] npts=8192, got %d', label, nmrData.params.npts);
        assert(~nmrData.proc.isFT, ...
            '[%s] isFT=false (FID)', label);
        assert(~isempty(nmrData.raw.fid), ...
            '[%s] raw.fid not empty', label);
        assert(size(nmrData.raw.fid, 1) == 8192, ...
            '[%s] FID rows=8192, got %d', label, size(nmrData.raw.fid, 1));
        assert(size(nmrData.raw.fid, 2) == 1, ...
            '[%s] FID cols=1', label);
        assert(~isreal(nmrData.raw.fid), ...
            '[%s] FID complex', label);

        nanCount = sum(isnan(nmrData.raw.fid));
        assert(nanCount == 0, '[%s] NaN in FID: %d', label, nanCount);
        fidRms = rms(abs(nmrData.raw.fid));
        assert(isfinite(fidRms) && fidRms > 0, '[%s] FID RMS finite+positive', label);

        nmr.util.log.info('[PASS] %s  bf=%.2f MHz  sw=%.0f Hz  npts=%d  NaN=%d  RMS=%.2e', ...
            label, nmrData.params.bf, nmrData.params.sw_hz, nmrData.params.npts, nanCount, fidRms);
        passCount = passCount + 1;
        results(4).id = 'NMRML_005'; results(4).status = 'pass';
    end

    % ===== Summary =====
    total = passCount + skipCount;
    nmr.util.log.info('=== nmrML Smoke: %d/%d PASS, %d SKIP ===', passCount, total, skipCount);
    if passCount + skipCount < 4
        error('test:nmrml:incomplete', 'Some tests neither passed nor skipped');
    end
end
