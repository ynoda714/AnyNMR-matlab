%% test_load_mtbls387_smoke  MTBLS387 (Varian VNMRS 600 MHz) ロードテスト
% Usage: addpath(genpath('src')); test_load_mtbls387_smoke()
function test_load_mtbls387_smoke()

BASE = 'data/external/MTBLS387_varian';
fid_dirs = {
    fullfile(BASE, 'shControl_01.fid', 'fid'), ...
    fullfile(BASE, 'shControl_02.fid', 'fid'), ...
};

pass = 0; fail = 0;
for i = 1:numel(fid_dirs)
    d = fid_dirs{i};
    try
        nmrData = nmr.io.loadVarian(d);
        % NaN チェック
        if any(isnan(nmrData.raw.fid(:)))
            fprintf('[FAIL] %s  NaN in raw.fid\n', d);
            fail = fail + 1;
        else
            fprintf('[PASS] %s  npts=%d  bf=%.1f MHz  sw=%.0f Hz\n', ...
                d, nmrData.params.npts, nmrData.params.bf, nmrData.params.sw_hz);
            pass = pass + 1;
        end
    catch ME
        fprintf('[ERROR] %s  %s\n', d, ME.message);
        fail = fail + 1;
    end
end

fprintf('\n=== MTBLS387 smoke test: PASS=%d FAIL=%d ===\n', pass, fail);
if fail > 0
    error('test:failed', 'MTBLS387 smoke test: %d test(s) failed', fail);
end
end
