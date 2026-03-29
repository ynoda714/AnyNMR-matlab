"""
inspect_jdf.py - Inspect real JEOL JDF binary file structure.
Run: python tools/inspect_jdf.py <path_to.jdf>
"""
import struct, sys, os

path = sys.argv[1] if len(sys.argv) > 1 else (
    r"data/external/Rutin_NMRdata_400MHz_DMSOd6_Jeol"
    r"/Rutin_NMRdata_400MHz_DMSOd6_Jeol"
    r"/Rutin_3080ug200uL_DMSOd6_qHNMR_400MHz_Jeol.jdf"
)
data = open(path, 'rb').read()
sz = len(data)
print(f"File: {os.path.basename(path)}")
print(f"Size: {sz} bytes")

# --- Fixed header bytes ---
print(f"\nMagic   : {data[0:8]}")
endian  = data[8]
majver  = data[9]
minver  = data[10]
dtype   = data[11]
print(f"Endian  : {endian}  ({'little' if endian==1 else 'big'})")
print(f"Version : {majver}.{minver}")
print(f"DataType: {dtype}")
fmt = '<' if endian == 1 else '>'

# --- Search float64 values 350-450 (BF range ~400 MHz) ---
print("\n=== float64 ~ 400 MHz (BF candidates) ===")
for off in range(0, min(8192, sz - 8), 8):
    be = struct.unpack_from('>d', data, off)[0]
    le = struct.unpack_from('<d', data, off)[0]
    for v, order in [(be, 'BE'), (le, 'LE')]:
        if 350.0 < v < 450.0:
            print(f"  off=0x{off:04X} ({off:5d}) {order}: {v:.6f}")

# --- Search float64 values 3000-20000 (SW candidates) ---
print("\n=== float64 3000-20000 Hz (SW candidates) ===")
for off in range(0, min(8192, sz - 8), 8):
    be = struct.unpack_from('>d', data, off)[0]
    le = struct.unpack_from('<d', data, off)[0]
    for v, order in [(be, 'BE'), (le, 'LE')]:
        if 3000.0 < v < 20000.0:
            print(f"  off=0x{off:04X} ({off:5d}) {order}: {v:.2f}")

# --- Search uint32 values 32000-70000 (npts candidates) ---
print("\n=== uint32 32000-70000 (npts candidates) ===")
seen = set()
for off in range(0, min(8192, sz - 4), 4):
    be = struct.unpack_from('>I', data, off)[0]
    le = struct.unpack_from('<I', data, off)[0]
    for v, order in [(be, 'BE'), (le, 'LE')]:
        if 32000 < v < 70000:
            key = (off, order)
            if key not in seen:
                seen.add(key)
                print(f"  off=0x{off:04X} ({off:5d}) {order}: {v}")

# --- Data-size analysis (possible header sizes) ---
print("\n=== Possible [header_size, npts, type] combinations ===")
for hdr in [128, 256, 512, 1024, 2048, 4096]:
    dsize = sz - hdr
    if dsize <= 0:
        continue
    for bpp, tname in [(4,'float32/int32'), (8,'float64')]:
        nvals = dsize // bpp
        if nvals % 2 == 0:
            ncp = nvals // 2
            print(f"  hdr={hdr:5d}  bpp={bpp}  npts={ncp:7d}  ({tname})")

# --- Print ASCII strings in first 2K ---
print("\n=== ASCII strings (>=6 chars) in first 2048 bytes ===")
run = ''
for i, b in enumerate(data[:2048]):
    if 32 <= b <= 126:
        run += chr(b)
    else:
        if len(run) >= 6:
            print(f"  off={i - len(run):#06x}: {run!r}")
        run = ''
if len(run) >= 6:
    print(f"  off={2048 - len(run):#06x}: {run!r}")

# --- First 32 bytes of data at offset 1024 ---
print(f"\n=== First 64 bytes at offset 1024 (hex) ===")
chunk = data[1024:1088]
for i in range(0, len(chunk), 16):
    row = chunk[i:i+16]
    h = ' '.join(f'{b:02X}' for b in row)
    a = ''.join(chr(b) if 32 <= b <= 126 else '.' for b in row)
    print(f"  {1024+i:04X}: {h:<48}  {a}")
