"""
inspect_jdf2.py - Detailed JDF parameter block parser.
Usage: python tools/inspect_jdf2.py <path.jdf>
"""
import struct, sys, os

path = sys.argv[1] if len(sys.argv) > 1 else (
    r"data/external/Rutin_NMRdata_400MHz_DMSOd6_Jeol"
    r"/Rutin_NMRdata_400MHz_DMSOd6_Jeol"
    r"/Rutin_3080ug200uL_DMSOd6_qHNMR_400MHz_Jeol.jdf"
)
data = open(path, 'rb').read()
sz = len(data)

endian = data[8]
fmt = '<' if endian == 1 else '>'

# ======================================================
# 1) Main header scalars (big-endian in main header)
# ======================================================
print("=== MAIN HEADER (offsets 0-1023) ===")
print(f"  Magic     : {data[0:8]}")
print(f"  Endian    : {endian} ({'LE' if endian==1 else 'BE'})")
print(f"  Version   : {data[9]}.{data[10]}")
print(f"  DataType  : {data[11]}")

# Dump entire first 1024 bytes looking for non-zero patterns
print("\n  Non-zero regions in main header:")
for off in range(0, 1024, 4):
    be32 = struct.unpack_from('>I', data, off)[0]
    if be32 != 0:
        le32 = struct.unpack_from('<I', data, off)[0]
        be_f64 = struct.unpack_from('>d', data, off)[0] if off+8 <= 1024 else 0
        le_f64 = struct.unpack_from('<d', data, off)[0] if off+8 <= 1024 else 0
        vals = f"BE_u32={be32:#010x}({be32:8d})  LE_u32={le32:#010x}({le32:8d})"
        if 1 < abs(be_f64) < 1e10:
            vals += f"  BE_f64={be_f64:.6f}"
        if 1 < abs(le_f64) < 1e10:
            vals += f"  LE_f64={le_f64:.6f}"
        print(f"    0x{off:04X} ({off:4d}): {vals}")

# ======================================================
# 2) Scan for 64-byte parameter blocks by name pattern
# ======================================================
print("\n=== PARAMETER BLOCK SCAN (whole file, 64-byte aligned) ===")
print(f"{'Offset':>8}  {'TypeCode':>9}  {'Name':<32}  {'bytes48-55 hex':<23}  ValLE_f64         ValLE_i32  ValStr")

known_params = {}
for off in range(0, sz - 64, 64):
    # Type code at bytes 0-3
    tc = struct.unpack_from('<I', data, off)[0]
    # Name at bytes 4-31 (28 bytes)
    name_bytes = data[off+4:off+32]
    try:
        name = name_bytes.rstrip(b'\x00').rstrip(b' ').decode('ascii')
    except:
        continue
    # Only consider blocks where name has reasonable content
    if not (6 <= len(name) <= 28 and all(32 <= b < 127 or b == 0 or b == 32 for b in name_bytes)):
        continue
    if not any(c.isalpha() for c in name):
        continue
    # Value bytes 48-55
    vbytes = data[off+48:off+56]
    try:
        v_f64_le = struct.unpack_from('<d', vbytes)[0]
        v_i64_le = struct.unpack_from('<q', vbytes)[0]
        v_i32_le = struct.unpack_from('<i', vbytes)[0]
    except:
        continue
    vstr = ''
    try:
        vstr = vbytes.rstrip(b'\x00').rstrip(b' ').decode('ascii', 'replace')
    except:
        pass
    print(f"  0x{off:05X} ({off:5d})  tc={tc:#010x}  {name:<32}  {vbytes.hex():<23}  {v_f64_le:16.5f}  {v_i32_le:10d}  {vstr!r}")
    known_params[name] = {'off': off, 'tc': tc, 'f64_le': v_f64_le,
                          'i32_le': v_i32_le, 'i64_le': v_i64_le, 'str': vstr, 'vbytes': vbytes}

# ======================================================
# 3) Summary of key parameters
# ======================================================
print("\n=== KEY PARAMETERS SUMMARY ===")
for pname in ['X_POINTS', 'X_FREQ', 'X_SWEEP', 'X_OFFSET', 'X_DOMAIN',
              'X_PRESCANS', 'SCANS', 'TOTAL_SCANS', 'X_SWEEP_CLIPPED']:
    if pname in known_params:
        p = known_params[pname]
        print(f"  {pname:<20}: f64_le={p['f64_le']:.4f}  i32_le={p['i32_le']}  str={p['str']!r}  tc={p['tc']}")

# ======================================================
# 4) Find data start by checking header size candidates
# ======================================================
print("\n=== DATA LOCATION PROBE (first 32 complex points) ===")
# Best guess for data: look for regions that could be FID
# FID: starts large, decreasing amplitude sinusoid
# Check different data types and header sizes
candidates = [31104, 1024, 2048, 4096, 8192, 16384]
for hdr_sz in candidates:
    if hdr_sz >= sz:
        continue
    # Probe with float64 (type 1 in some mappings)
    for dtype_name, dtype_code, itemsize, fmt_code in [
        ('float64', 1, 8, 'd'),
        ('int32',   2, 4, 'i'),
        ('float32', 0, 4, 'f'),
        ('int16',   3, 2, 'h'),
    ]:
        n_avail = (sz - hdr_sz) // (itemsize * 2)
        if n_avail < 10:
            continue
        try:
            vals_re = [struct.unpack_from(f'{fmt}<{fmt_code}', data, hdr_sz + k*itemsize*2)[0]
                       for k in range(min(10, n_avail))]
            vals_im = [struct.unpack_from(f'{fmt}<{fmt_code}', data, hdr_sz + k*itemsize*2 + itemsize)[0]
                       for k in range(min(10, n_avail))]
            # Check if first 5 values are non-zero (FID starts with signal)
            if all(abs(v) == 0 for v in vals_re[:5]):
                continue
            mag = [(vals_re[k]**2 + vals_im[k]**2)**0.5 for k in range(min(10, n_avail))]
            print(f"  hdr={hdr_sz:6d}, dtype={dtype_name}, npts={n_avail}")
            print(f"    re[0:5]  = {[f'{v:.0f}' for v in vals_re[:5]]}")
            print(f"    mag[0:5] = {[f'{v:.0f}' for v in mag[:5]]}")
        except Exception as e:
            pass
