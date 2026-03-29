"""
verify_jdf_layout.py - Verify whether JEOL JDF FID is stored as
interleaved (R0,I0,R1,I1,...) or sequential (R0,R1,...,RN,I0,I1,...,IN).

If sequential, the first N float64 values form the real FID, and the next N
the imaginary FID. A proper FID should:
  (a) start large at index 0 and decay
  (b) abs(complex(real[k], imag[k])) form a smooth exponential decay
  (c) NO spike at the midpoint

Usage:
    python tools/verify_jdf_layout.py <path.jdf>
"""
import struct, sys, os, math

def run(path):
    data = open(path, 'rb').read()
    sz = len(data)
    print(f"File: {path}")
    print(f"Size: {sz} bytes")

    # Find TOTAL_SCANS param block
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

    print(f"TOTAL_SCANS (npts): {npts}")

    data_offset = sz - npts * 2 * 8
    print(f"data_offset: {data_offset}")

    # Read all float64 values
    n_floats = npts * 2
    raw = []
    for i in range(n_floats):
        val = struct.unpack_from('<d', data, data_offset + i * 8)[0]
        raw.append(val)

    # Find first garbage value (ASCII metadata disguised as float64)
    threshold = 1e100
    first_garbage = n_floats
    for i, v in enumerate(raw):
        if abs(v) > threshold:
            first_garbage = i
            break

    print(f"First garbage float64 index: {first_garbage} (of {n_floats})")
    print(f"Valid float64 values: {first_garbage}")

    # --- Hypothesis A: Interleaved (R0,I0,R1,I1,...) ---
    # Complex points: raw[0::2] + 1j*raw[1::2]
    n_interleaved = first_garbage // 2
    re_int = [raw[2*k] for k in range(min(n_interleaved, 100))]
    im_int = [raw[2*k+1] for k in range(min(n_interleaved, 100))]
    amp_int = [math.sqrt(r**2 + i**2) for r, i in zip(re_int, im_int)]

    # Check midpoint behavior (near npts/2 if interleaved)
    mid = n_interleaved // 2
    mid_amps_int = []
    for k in range(max(0, mid-5), min(n_interleaved, mid+5)):
        r = raw[2*k]
        i = raw[2*k+1]
        mid_amps_int.append(math.sqrt(r**2 + i**2))

    # --- Hypothesis B: Sequential (R0..RN,I0..IN) ---
    N = first_garbage // 2
    re_seq = [raw[k] for k in range(min(N, 100))]
    im_seq = [raw[N + k] for k in range(min(N, 100))]
    amp_seq = [math.sqrt(r**2 + i**2) for r, i in zip(re_seq, im_seq)]

    # Check midpoint behavior: for sequential, the midpoint in raw data
    # is where real->imag transition happens. If we read as interleaved,
    # that midpoint IS the spike.
    mid_raw = N  # transition point
    mid_raw_vals = raw[max(0, mid_raw-5):min(first_garbage, mid_raw+5)]

    print()
    print("=== HYPOTHESIS A: INTERLEAVED ===")
    print(f"  Complex pts: {n_interleaved}")
    print(f"  First 10 amplitudes: {['%.2f' % a for a in amp_int[:10]]}")
    print(f"  Amps at midpoint (idx {mid}-5..+5): {['%.2f' % a for a in mid_amps_int]}")
    print(f"  Max of first 50 amps: {max(amp_int[:50]):.2f}")

    print()
    print("=== HYPOTHESIS B: SEQUENTIAL ===")
    print(f"  Complex pts: {N}")
    print(f"  First 10 amplitudes: {['%.2f' % a for a in amp_seq[:10]]}")
    print(f"  Max of first 50 amps: {max(amp_seq[:50]):.2f}")

    # Additional diagnostics: what does the raw data look like at the midpoint?
    print()
    print("=== RAW DATA AT TRANSITION (sequential midpoint) ===")
    print(f"  Transition index: {N}")
    for i in range(max(0, N-3), min(first_garbage, N+3)):
        print(f"    raw[{i}] = {raw[i]:.6e}")

    # Check: does sequential interpretation give a clean FID?
    # FID should start large and decay monotonically (on average)
    # Compute amp at index 0, N/4, N/2, 3N/4 for both
    checkpoints = [0, N//4, N//2, 3*N//4, N-1]
    print()
    print("=== CHECKPOINT AMPLITUDES ===")
    print(f"  {'Idx':>8}  {'Interleaved':>15}  {'Sequential':>15}")
    for idx in checkpoints:
        if idx < n_interleaved:
            r_i = raw[2*idx]
            i_i = raw[2*idx+1]
            amp_i = math.sqrt(r_i**2 + i_i**2)
        else:
            amp_i = float('nan')
        if idx < N:
            r_s = raw[idx]
            i_s = raw[N + idx]
            amp_s = math.sqrt(r_s**2 + i_s**2)
        else:
            amp_s = float('nan')
        print(f"  {idx:>8}  {amp_i:>15.4f}  {amp_s:>15.4f}")

    # New check: does the real part look like a decaying signal?
    # A real FID should have: abs(raw[0]) > abs(raw[N/2]) > abs(raw[N-100])
    print()
    print("=== REAL CHANNEL DECAY CHECK ===")
    sample_indices = [0, 1, 2, 100, 1000, N//4, N//2, 3*N//4, N-100, N-1]
    for idx in sample_indices:
        if idx < N:
            print(f"    real[{idx:>6}] = {raw[idx]:>14.4f}    imag[{idx:>6}] = {raw[N+idx]:>14.4f}")

if __name__ == '__main__':
    if len(sys.argv) < 2:
        path = r"data/external/Rutin_NMRdata_400MHz_DMSOd6_Jeol/Rutin_NMRdata_400MHz_DMSOd6_Jeol/Rutin_3080ug200uL_DMSOd6_qHNMR_400MHz_Jeol.jdf"
    else:
        path = sys.argv[1]
    run(path)
