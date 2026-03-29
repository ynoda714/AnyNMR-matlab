"""
verify_jdf_layout2.py - Extended verification of JEOL JDF FID layout.
Tests three interpretations:
  A: Interleaved     R0,I0,R1,I1,...
  B: Sequential N/2  first_garbage//2 split
  C: Sequential NPTS TOTAL_SCANS (32768) split: raw[0..32767] = reals, raw[32768..65535] = imags

Also writes CSV of amplitude profiles for external plotting.

Usage:
    python tools/verify_jdf_layout2.py <path.jdf>
"""
import struct, sys, os, math
import csv

def run(path):
    data = open(path, 'rb').read()
    sz = len(data)
    print(f"File: {path}")
    print(f"Size: {sz} bytes")

    # Find TOTAL_SCANS
    npts = None
    for off in range(0, sz - 64, 64):
        blk = data[off:off+64]
        name_bytes = blk[4:32]
        if not all(b == 0 or (32 <= b < 127) for b in name_bytes):
            continue
        nul = name_bytes.find(b'\x00')
        if nul < 0: nul = 28
        name = name_bytes[:nul].decode('ascii', 'replace').strip()
        if name == 'TOTAL_SCANS':
            npts = struct.unpack_from('<I', blk, 48)[0]
            break

    if npts is None:
        print("ERROR: TOTAL_SCANS not found")
        return

    data_offset = sz - npts * 2 * 8
    print(f"TOTAL_SCANS: {npts}")
    print(f"data_offset: {data_offset}")

    # Read all float64 values
    n_floats = npts * 2
    raw = []
    for i in range(n_floats):
        val = struct.unpack_from('<d', data, data_offset + i * 8)[0]
        raw.append(val)

    # Find garbage threshold
    first_garbage = n_floats
    for i, v in enumerate(raw):
        if abs(v) > 1e100:
            first_garbage = i
            break
    print(f"First garbage index: {first_garbage} (of {n_floats})")

    # ===== Interpretation C: Sequential with N=TOTAL_SCANS =====
    # raw[0..npts-1] = real parts, raw[npts..2*npts-1] = imag parts
    N = npts  # 32768
    print(f"\n=== SEQUENTIAL with N={N} (TOTAL_SCANS) ===")

    # How many valid imag values?
    valid_imag = first_garbage - N  # imag values that are before garbage
    if valid_imag < 0:
        valid_imag = 0
    print(f"  Valid real values: {min(N, first_garbage)}")
    print(f"  Valid imag values: {valid_imag}")
    print(f"  → Valid complex points: {min(min(N, first_garbage), N + valid_imag - N) if valid_imag > 0 else 0}")

    # Check values around the split point
    print(f"\n  Raw values around split (N={N}):")
    for i in range(max(0, N-3), min(n_floats, N+3)):
        print(f"    raw[{i}] = {raw[i]:.6e}")

    # First 10 points
    print(f"\n  First 10 complex points (sequential N={N}):")
    for k in range(10):
        r = raw[k]
        im = raw[N + k] if (N + k) < first_garbage else float('nan')
        amp = math.sqrt(r**2 + im**2) if not math.isnan(im) else abs(r)
        print(f"    [{k}] real={r:.4f}, imag={im:.4f}, amp={amp:.4f}")

    # Checkpoint amplitudes
    checkpoints = [0, 100, 1000, N//4, N//2, 3*N//4, N-100, N-1]
    print(f"\n  Checkpoint amplitudes (sequential N={N}):")
    for idx in checkpoints:
        if idx < N:
            r = raw[idx]
            im_idx = N + idx
            im = raw[im_idx] if im_idx < first_garbage else 0.0
            amp = math.sqrt(r**2 + im**2)
            print(f"    [{idx:>6}] real={r:>12.4f}  imag={im:>12.4f}  amp={amp:>12.4f}")

    # Does the real channel decay properly?
    print(f"\n  Real channel RMS in windows:")
    windows = [(0, 100), (100, 1000), (1000, 5000), (5000, 10000),
               (10000, 15000), (15000, 20000), (20000, 25000),
               (25000, 30000), (30000, min(N, first_garbage))]
    for start, end in windows:
        if start >= min(N, first_garbage):
            break
        end = min(end, min(N, first_garbage))
        vals = [raw[i] for i in range(start, end)]
        rms = math.sqrt(sum(v**2 for v in vals) / len(vals))
        mx = max(abs(v) for v in vals)
        print(f"    [{start:>6}:{end:>6}] RMS={rms:>10.4f}  MAX={mx:>10.4f}")

    # Same for imag channel  
    print(f"\n  Imag channel RMS in windows:")
    for start, end in windows:
        im_start = N + start
        im_end = N + end
        if im_start >= first_garbage:
            break
        im_end = min(im_end, first_garbage)
        vals = [raw[i] for i in range(im_start, im_end)]
        if not vals:
            break
        rms = math.sqrt(sum(v**2 for v in vals) / len(vals))
        mx = max(abs(v) for v in vals)
        print(f"    [{start:>6}:{end-start+start:>6}] RMS={rms:>10.4f}  MAX={mx:>10.4f}")

    # ===== Write amplitude profiles to CSV for comparison =====
    csvpath = os.path.join('logs', 'jdf_layout_comparison.csv')
    os.makedirs('logs', exist_ok=True)
    step = 10  # subsample for manageable size
    with open(csvpath, 'w', newline='') as f:
        w = csv.writer(f)
        w.writerow(['index', 'amp_interleaved', 'amp_seq_npts', 'real_raw', 'imag_raw_seq'])
        n_pts = min(npts, first_garbage // 2)
        for k in range(0, n_pts, step):
            # interleaved
            r_i = raw[2*k]
            im_i = raw[2*k+1] if (2*k+1) < first_garbage else 0
            amp_i = math.sqrt(r_i**2 + im_i**2)
            
            # sequential N=npts
            r_s = raw[k]
            im_s = raw[N+k] if (N+k) < first_garbage else 0
            amp_s = math.sqrt(r_s**2 + im_s**2)
            
            w.writerow([k, f"{amp_i:.6f}", f"{amp_s:.6f}", f"{r_s:.6f}", f"{im_s:.6f}"])

    print(f"\nCSV written: {csvpath}")

if __name__ == '__main__':
    if len(sys.argv) < 2:
        path = r"data/external/Rutin_NMRdata_400MHz_DMSOd6_Jeol/Rutin_NMRdata_400MHz_DMSOd6_Jeol/Rutin_3080ug200uL_DMSOd6_qHNMR_400MHz_Jeol.jdf"
    else:
        path = sys.argv[1]
    run(path)
