"""
inspect_jdf3.py - Robust JDF block scanner (no encoding errors).
Output is written to logs/inspect_<basename>.txt

Usage:
    python tools/inspect_jdf3.py <path.jdf>
"""
import struct, sys, os

def safe_str(b):
    """Convert bytes to a safe ASCII representation."""
    return ''.join(chr(x) if 32 <= x < 127 else '.' for x in b)

def run(path):
    basename = os.path.splitext(os.path.basename(path))[0]
    outpath = os.path.join('logs', f'inspect_{basename}.txt')
    os.makedirs('logs', exist_ok=True)

    data = open(path, 'rb').read()
    sz = len(data)

    lines = []
    def w(s=''):
        lines.append(s)

    w(f"=== JDF INSPECTION: {path} ===")
    w(f"  File size : {sz} bytes ({sz:#x})")
    w(f"  Magic     : {safe_str(data[0:8])}")
    w(f"  Endian    : {data[8]} ({'LE' if data[8]==1 else 'BE'})")
    w(f"  Version   : {data[9]}.{data[10]}")
    w(f"  DataType  : {data[11]}")
    w()

    # ---- Main header non-zero scan ----
    w("=== MAIN HEADER NON-ZERO (0-1023) ===")
    for off in range(0, min(1024, sz-4), 4):
        be32 = struct.unpack_from('>I', data, off)[0]
        if be32 == 0:
            continue
        le32 = struct.unpack_from('<I', data, off)[0]
        parts = [f"0x{off:04X}({off:4d}): BE={be32:#010x} LE={le32:#010x}"]
        # float64 reading
        if off + 8 <= sz:
            be_f64 = struct.unpack_from('>d', data, off)[0]
            le_f64 = struct.unpack_from('<d', data, off)[0]
            if 0.001 < abs(be_f64) < 1e12:
                parts.append(f"BE_f64={be_f64:.6g}")
            if 0.001 < abs(le_f64) < 1e12:
                parts.append(f"LE_f64={le_f64:.6g}")
        # ASCII
        raw4 = data[off:off+4]
        asc = safe_str(raw4)
        if any(c.isalpha() for c in asc):
            parts.append(f'ASCII="{asc}"')
        w('  ' + '  '.join(parts))

    # ---- 64-byte block scan (whole file) ----
    w()
    w("=== 64-BYTE BLOCK SCAN (whole file) ===")
    w(f"{'Off':>8}  {'TypeCode':>12}  {'Name':<32}  {'LE_f64':>18}  {'LE_u32':>10}  ValStr")

    found = {}  # name -> row
    for off in range(0, sz - 64, 64):
        blk = data[off:off+64]

        tc = struct.unpack_from('<I', blk, 0)[0]
        name_bytes = blk[4:32]
        vbytes = blk[48:56]

        # Name validation: printable ASCII or NUL only
        if not all(b == 0 or (32 <= b < 127) for b in name_bytes):
            continue
        # Extract name up to first NUL
        nul = name_bytes.find(b'\x00')
        name = name_bytes[:nul].decode('ascii', 'replace') if nul >= 0 else name_bytes.decode('ascii', 'replace')
        name = name.strip()
        if len(name) < 4:
            continue
        if not any(c.isalpha() for c in name):
            continue

        try:
            f64 = struct.unpack_from('<d', vbytes)[0]
            u32 = struct.unpack_from('<I', vbytes)[0]
        except:
            continue

        vstr = safe_str(vbytes)
        row = f"  0x{off:05X}({off:5d})  tc={tc:#010x}  {name:<32}  {f64:18.5f}  {u32:10d}  {vstr!r}"
        w(row)
        found[name] = {'off': off, 'f64': f64, 'u32': u32, 'vstr': vstr}

    # ---- Summary of key params ----
    w()
    w("=== KEY PARAMETERS ===")
    keys = ['X_OFFSET','X_SWEEP','X_FREQ','X_POINTS','X_DOMAIN','X_PRESCANS',
            'TOTAL_SCANS','solvent','nucleus','X_FILTER','X_START']
    for k in keys:
        if k in found:
            v = found[k]
            w(f"  {k:<20} f64={v['f64']:.6g}  u32={v['u32']}  str={v['vstr']!r}")
        else:
            w(f"  {k:<20} *** NOT FOUND ***")

    # ---- FID data offset estimation ----
    w()
    w("=== FID OFFSET ESTIMATION ===")
    for name, v in found.items():
        if 'SCANS' in name or 'POINTS' in name or 'SIZE' in name:
            u32 = v['u32']
            if u32 > 0:
                off_est = sz - u32 * 2 * 8
                w(f"  [{name}] u32={u32} -> data_offset={off_est} ({off_est:#x})  valid={0 < off_est < sz}")

    with open(outpath, 'w', encoding='utf-8') as f:
        f.write('\n'.join(lines))
    print(f"Written: {outpath}")

if __name__ == '__main__':
    paths = sys.argv[1:] if len(sys.argv) > 1 else [
        r"data/external/Rutin_NMRdata_400MHz_DMSOd6_Jeol/Rutin_NMRdata_400MHz_DMSOd6_Jeol/Rutin_3080ug200uL_DMSOd6_qHNMR_400MHz_Jeol.jdf",
        r"data/external/Rutin_NMRdata_400MHz_DMSOd6_Jeol/Rutin_NMRdata_400MHz_DMSOd6_Jeol/Rutin_3080ug200uL_DMSOd6_13CNMR_400MHz_Jeol.jdf",
        r"data/external/Rutin_NMRdata_400MHz_DMSOd6_Jeol/Rutin_NMRdata_400MHz_DMSOd6_Jeol/Rutin_3080ug200uL_DMSOd6_COSY_400MHz_Jeol.jdf",
    ]
    for p in paths:
        if os.path.exists(p):
            run(p)
        else:
            print(f"NOT FOUND: {p}")
