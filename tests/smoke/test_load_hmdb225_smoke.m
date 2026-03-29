function test_load_hmdb225_smoke()
% test_load_hmdb225_smoke - Smoke test: HMDB00225 Varian 500MHz HSQC 2D
%
% HMDB_2D001: Varian Inova 500MHz, seqfil=HSQC, 1H-13C HSQC, D2O solvent.
% Flat folder structure: procpar + fid reside in the same directory.
% ni=64, States mode → nblocks=128, ni_f1=64, nucleus_f1=13C.
%
% This test verifies the FULL Varian 2D pipeline:
%   1. loadVarian returns dim=2 with correct 2D parameters
%   2. raw.fid shape: [npts x nblocks] = [1024 x 128]
%   3. FID is physically valid (no NaN/Inf, non-zero RMS)
%   4. doFFT2D produces [npts x ni_f1] = [1024 x 64] complex spectrum
%   5. ppm / ppm_f1 axes are within reasonable NMR range
%   6. validateNmrData passes at each stage
%
% M4.5 benchmark: Varian 1H-13C 2D cell (replaces WB446 which had ni=1)
%
% Usage:
%   addpath(genpath('src')); addpath('tests/smoke');
%   test_load_hmdb225_smoke();

    fprintf('=== HMDB00225 Varian 2D HSQC Smoke Test ===\n');

    %% --- Locate sample data ---
    projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    dataPath    = fullfile(projectRoot, 'data', 'external', ...
        'HMDB00225_2D20121204-98079-13e8ahx');

    if ~isfolder(dataPath)
        error('test:noData', ...
            'HMDB00225 data not found: %s', dataPath);
    end
    if ~isfile(fullfile(dataPath, 'fid'))
        error('test:noFid', 'Expected fid binary not found in: %s', dataPath);
    end
    if ~isfile(fullfile(dataPath, 'procpar'))
        error('test:noProcpar', 'Expected procpar not found in: %s', dataPath);
    end

    fprintf('Using: %s\n', dataPath);

    %% --- Load (loadVarian should detect 2D automatically) ---
    nmrData = nmr.io.loadVarian(dataPath);

    %% --- Vendor / info ---
    assert(strcmp(nmrData.info.vendor, 'Varian'), ...
        'vendor must be Varian, got: %s', nmrData.info.vendor);

    %% --- dim == 2 ---
    assert(nmrData.raw.dim == 2, ...
        'raw.dim must be 2 (ni=64 → 2D), got %d', nmrData.raw.dim);
    fprintf('  raw.dim   = %d (2D PASS)\n', nmrData.raw.dim);

    %% --- FID shape: [npts x nblocks] = [1024 x 128] ---
    [r, c] = size(nmrData.raw.fid);
    assert(r == 1024, 'FID rows (npts) must be 1024, got %d', r);
    assert(c == 128,  'FID cols (nblocks) must be 128, got %d', c);
    fprintf('  size(fid) = [%d x %d] (PASS)\n', r, c);

    %% --- Complex FID ---
    assert(~isreal(nmrData.raw.fid), 'FID must be complex');

    %% --- Physical validity ---
    nanCnt = sum(isnan(nmrData.raw.fid(:)));
    assert(nanCnt == 0, 'FID must not contain NaN, found %d', nanCnt);
    fidRms = rms(abs(nmrData.raw.fid(:)));
    assert(fidRms > 0, 'FID RMS must be > 0, got %.2e', fidRms);
    fprintf('  NaN=%d  RMS=%.4e (PASS)\n', nanCnt, fidRms);

    %% --- F2 parameters ---
    assert(abs(nmrData.params.bf - 499.828391) < 0.01, ...
        'bf (F2) must be ~499.83 MHz, got %.6f', nmrData.params.bf);
    assert(abs(nmrData.params.sw_hz - 6000.15) < 5, ...
        'sw_hz must be ~6000 Hz, got %.2f', nmrData.params.sw_hz);
    assert(nmrData.params.npts == 1024, ...
        'npts must be 1024 (np/2=2048/2), got %d', nmrData.params.npts);
    assert(strcmp(nmrData.params.nucleus, '1H'), ...
        'F2 nucleus must be 1H, got: %s', nmrData.params.nucleus);
    fprintf('  F2: bf=%.3f MHz, sw=%.1f Hz, npts=%d, nucleus=%s\n', ...
        nmrData.params.bf, nmrData.params.sw_hz, nmrData.params.npts, ...
        nmrData.params.nucleus);

    %% --- F1 parameters (2D-specific) ---
    assert(isfield(nmrData.params, 'ni_f1'), 'params.ni_f1 must exist');
    assert(nmrData.params.ni_f1 == 64, ...
        'ni_f1 must be 64 (States: nblocks/2), got %d', nmrData.params.ni_f1);
    assert(strcmp(nmrData.params.nucleus_f1, '13C'), ...
        'F1 nucleus must be 13C, got: %s', nmrData.params.nucleus_f1);
    assert(abs(nmrData.params.bf_f1 - 125.691) < 0.1, ...
        'bf_f1 must be ~125.69 MHz, got %.6f', nmrData.params.bf_f1);
    assert(abs(nmrData.params.sw_hz_f1 - 21367.5) < 10, ...
        'sw_hz_f1 must be ~21368 Hz, got %.2f', nmrData.params.sw_hz_f1);
    assert(strcmp(nmrData.params.fnmode_f1, 'States'), ...
        'fnmode_f1 must be States, got: %s', nmrData.params.fnmode_f1);
    fprintf('  F1: bf=%.3f MHz, sw=%.1f Hz, ni=%d, nucleus=%s, mode=%s\n', ...
        nmrData.params.bf_f1, nmrData.params.sw_hz_f1, nmrData.params.ni_f1, ...
        nmrData.params.nucleus_f1, nmrData.params.fnmode_f1);

    %% --- validateNmrData (post-load) ---
    nmr.io.validateNmrData(nmrData);
    fprintf('  validateNmrData (load): PASS\n');

    %% --- doFFT2D ---
    nmrData2 = nmr.processing.doFFT2D(nmrData);

    %% --- Spectrum shape: [npts x ni_f1] = [1024 x 64] ---
    [sr, sc] = size(nmrData2.spec.data);
    assert(sr == 1024, 'spec.data rows must be 1024, got %d', sr);
    assert(sc == 64,   'spec.data cols (ni_f1) must be 64, got %d', sc);
    fprintf('  size(spec)= [%d x %d] (PASS)\n', sr, sc);

    %% --- isFT flag ---
    assert(nmrData2.proc.isFT == true, 'isFT must be true after doFFT2D');
    fprintf('  isFT      = %d (PASS)\n', nmrData2.proc.isFT);

    %% --- ppm axes within reasonable NMR range ---
    ppmF2 = nmrData2.spec.ppm;
    assert(min(ppmF2) >= -15 && max(ppmF2) <= 15, ...
        'F2 ppm range out of 1H range: [%.2f %.2f]', min(ppmF2), max(ppmF2));
    ppmF1 = nmrData2.spec.ppm_f1;
    assert(min(ppmF1) >= -200 && max(ppmF1) <= 200, ...
        'F1 ppm range out of 13C range: [%.2f %.2f]', min(ppmF1), max(ppmF1));
    fprintf('  ppm(F2)   = [%.2f  %.2f] ppm (1H range OK)\n', min(ppmF2), max(ppmF2));
    fprintf('  ppm(F1)   = [%.2f  %.2f] ppm (13C range OK)\n', min(ppmF1), max(ppmF1));

    %% --- validateNmrData (post-FFT) ---
    nmr.io.validateNmrData(nmrData2);
    fprintf('  validateNmrData (FFT2D): PASS\n');

    fprintf('PASS: HMDB00225 Varian 2D HSQC Smoke Test\n');
    fprintf('  [HMDB_2D001] Cytidine 500MHz 1H-13C HSQC, ni_f1=64, States mode\n\n');
end
