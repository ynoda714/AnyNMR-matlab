"""generate_corrupt_nmr.py — Synthetic NMR Data Generator (Normal + Corrupt + Variation)

Generates synthetic NMR data for all 3 vendors (Bruker, Varian, JEOL) across 7 categories:
  - corrupt_missing_fid     : Valid params, fid file removed
  - corrupt_missing_params  : Valid fid, param file removed
  - corrupt_missing_key     : Key parameter (BF1, sfrq, X_OFFSET etc.) removed from param file
  - corrupt_td_mismatch     : TD/np/npts in params inflated (2x) vs actual fid size
  - corrupt_truncated       : fid file truncated to 25% of expected size
  - corrupt_endian          : fid file byte-order swapped (LE↔BE)
  - param_variation         : Valid data with varying TD (8k/16k/32k/64k) and SW (1k/5k/10k)

Output: data/synthetic/<category>/<vendor>_<detail>/
Registry entries appended to data/list/dataset_registry.csv

Usage:
    python tools/generate_corrupt_nmr.py                # generate all categories
    python tools/generate_corrupt_nmr.py --category corrupt_missing_fid
    python tools/generate_corrupt_nmr.py --register     # also append registry entries
"""
import argparse
import csv
import math
import os
import struct
import sys
from datetime import datetime

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SYNTH_DIR = os.path.join(PROJECT_ROOT, "data", "synthetic")
REGISTRY_PATH = os.path.join(PROJECT_ROOT, "data", "list", "dataset_registry.csv")

# ── FID Signal Generation ──────────────────────────────────────
def generate_fid_complex(npts, frequencies=None, amplitudes=None, t2s=None, sw_hz=4000.0):
    """Generate complex FID signal (list of (real, imag) tuples)."""
    if frequencies is None:
        frequencies = [100.0, 250.0]
    if amplitudes is None:
        amplitudes = [1.0, 0.5]
    if t2s is None:
        t2s = [0.5, 0.3]

    at = npts / sw_hz
    dt = at / npts
    fid = []
    for i in range(npts):
        t = i * dt
        re_val = 0.0
        im_val = 0.0
        for freq, amp, t2 in zip(frequencies, amplitudes, t2s):
            phase = 2.0 * math.pi * freq * t
            decay = math.exp(-t / t2)
            re_val += amp * math.cos(phase) * decay
            im_val += amp * math.sin(phase) * decay
        fid.append((re_val, im_val))
    return fid


# ── Bruker Generator ──────────────────────────────────────────
def write_bruker_acqus(path, bf1=400.0, sw_hz=4000.0, td=2048, grpdly=0.0,
                       dtypa=0, nucleus="1H", bytorda=0, pulprog="zg",
                       omit_keys=None):
    """Write Bruker acqus parameter file."""
    params = {
        "BF1": f"{bf1:.6f}",
        "SW_h": f"{sw_hz:.6f}",
        "TD": str(td),
        "GRPDLY": f"{grpdly:.10f}",
        "DTYPA": str(dtypa),
        "BYTORDA": str(bytorda),
        "NUC1": f"<{nucleus}>",
        "PULPROG": f"<{pulprog}>",
        "TE": "300",
        "SOLVENT": "<CDCl3>",
        "DECIM": "1216",
        "DSPFVS": "20",
    }
    if omit_keys:
        for k in omit_keys:
            params.pop(k, None)

    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", newline="\n") as f:
        f.write("##TITLE= Parameter file, TOPSPIN		Version 3.2\n")
        f.write("##JCAMPDX= 5.0\n")
        for key, val in params.items():
            f.write(f"##${key}= {val}\n")
        f.write("##END=\n")


def write_bruker_fid(path, fid_complex, dtypa=0, swap_endian=False, truncate_ratio=1.0):
    """Write Bruker fid binary file. dtypa: 0=int32, 2=float64."""
    endian = ">" if swap_endian else "<"
    fmt_char = "i" if dtypa == 0 else "d"
    scale = 2**20 if dtypa == 0 else 1.0

    data = []
    for re_val, im_val in fid_complex:
        if dtypa == 0:
            data.append(int(re_val * scale))
            data.append(int(im_val * scale))
        else:
            data.append(re_val)
            data.append(im_val)

    os.makedirs(os.path.dirname(path), exist_ok=True)
    blob = struct.pack(f"{endian}{len(data)}{fmt_char}", *data)
    if truncate_ratio < 1.0:
        blob = blob[:int(len(blob) * truncate_ratio)]
    with open(path, "wb") as f:
        f.write(blob)


def generate_bruker(out_dir, npts=1024, bf1=400.0, sw_hz=4000.0, grpdly=0.0,
                    nucleus="1H", dtypa=0, pulprog="zg",
                    omit_fid=False, omit_acqus=False, omit_keys=None,
                    td_override=None, swap_endian=False, truncate_ratio=1.0):
    """Generate a complete or corrupt Bruker experiment directory."""
    os.makedirs(out_dir, exist_ok=True)
    fid_complex = generate_fid_complex(npts, sw_hz=sw_hz)
    td = td_override if td_override is not None else npts * 2

    if not omit_acqus:
        write_bruker_acqus(
            os.path.join(out_dir, "acqus"),
            bf1=bf1, sw_hz=sw_hz, td=td, grpdly=grpdly,
            dtypa=dtypa, nucleus=nucleus, bytorda=1 if swap_endian else 0,
            pulprog=pulprog, omit_keys=omit_keys
        )
    if not omit_fid:
        write_bruker_fid(
            os.path.join(out_dir, "fid"),
            fid_complex, dtypa=dtypa,
            swap_endian=swap_endian, truncate_ratio=truncate_ratio
        )


# ── Varian Generator ──────────────────────────────────────────
def write_varian_procpar(path, sfrq=599.73, sw=4000.0, np_val=2048,
                         nucleus="H1", solvent="CDCl3", seqfil="s2pul",
                         omit_keys=None):
    """Write Varian procpar file."""
    params = [
        ("sfrq", 1, 1, sfrq),
        ("sw", 1, 1, sw),
        ("np", 7, 1, np_val),
        ("tn", 2, 1, nucleus),
        ("solvent", 2, 1, solvent),
        ("seqfil", 2, 1, seqfil),
        ("at", 1, 1, np_val / (2.0 * sw)),
        ("gain", 7, 1, 30),
    ]
    if omit_keys:
        params = [(k, t, s, v) for k, t, s, v in params if k not in omit_keys]

    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", newline="\n") as f:
        for name, subtype, _size, value in params:
            # Line 1: name subtype basictype maxvalue minvalue stepsize Ggroup Dgroup protection active intptr
            if subtype == 2:  # string
                f.write(f"{name} 2 2 0 0 0 0 0 0 1 64\n")
                f.write(f'1 "{value}"\n')
            elif subtype == 7:  # integer
                f.write(f"{name} 7 1 1000000 0 1 0 0 0 1 64\n")
                f.write(f"1 {int(value)} \n")
            else:  # real
                f.write(f"{name} 1 1 1000000 0 0 0 0 0 1 64\n")
                f.write(f"1 {value} \n")
            f.write("0\n")


def write_varian_fid(path, fid_complex, np_val=2048, swap_endian=False, truncate_ratio=1.0):
    """Write Varian fid binary file (Big-endian float32 with file+block headers)."""
    normal_endian = ">"  # Varian is big-endian
    endian = "<" if swap_endian else normal_endian

    nblocks = 1
    ntraces = 1
    ebytes = 4  # float32
    tbytes = np_val * ebytes  # np includes real+imag
    bbytes = tbytes + 28  # + block header
    vers_id = 0
    status = 0x07  # S_DATA | S_SPEC | S_FLOAT
    nbheaders = 1

    # File header (32 bytes, always big-endian for nblocks etc.)
    file_header = struct.pack(">iiiiiiihhi",
        nblocks, ntraces, np_val, ebytes, tbytes, bbytes,
        vers_id, status, nbheaders, 0)  # last int is padding
    # Actually the file header is 32 bytes: 6*int32 + 2*int16 + 1*int32 = 6*4 + 2*2 + 4 = 32
    # nblocks(4) ntraces(4) np(4) ebytes(4) tbytes(4) bbytes(4) vers_id(2) status(2) nbheaders(4) = 32
    file_header = struct.pack(">iiiiii",
        nblocks, ntraces, np_val, ebytes, tbytes, bbytes)
    file_header += struct.pack(">hh", vers_id, status)
    file_header += struct.pack(">i", nbheaders)  # 32 bytes total

    # Block header (28 bytes)
    block_header = struct.pack(">hhhh", 0, 0, 0, 0)  # scale(2) status(2) index(2) mode(2)
    block_header += struct.pack(">i", 1)  # ctcount(4)
    block_header += struct.pack(">ff", 0.0, 0.0)  # lpval(4) rpval(4)
    block_header += struct.pack(">ff", 0.0, 0.0)  # lvl(4) tlt(4) = 28 bytes

    # Data: interleaved Re, Im as float32
    data = []
    for re_val, im_val in fid_complex:
        data.append(re_val)
        data.append(im_val)
    data_blob = struct.pack(f"{endian}{len(data)}f", *data)

    os.makedirs(os.path.dirname(path), exist_ok=True)
    blob = file_header + block_header + data_blob
    if truncate_ratio < 1.0:
        blob = blob[:int(len(blob) * truncate_ratio)]
    with open(path, "wb") as f:
        f.write(blob)


def generate_varian(out_dir, npts=1024, sfrq=599.73, sw=4000.0,
                    nucleus="H1", seqfil="s2pul",
                    omit_fid=False, omit_procpar=False, omit_keys=None,
                    np_override=None, swap_endian=False, truncate_ratio=1.0):
    """Generate a complete or corrupt Varian .fid directory."""
    fid_dir = out_dir
    if not fid_dir.endswith(".fid"):
        fid_dir = out_dir + ".fid"
    os.makedirs(fid_dir, exist_ok=True)

    fid_complex = generate_fid_complex(npts, sw_hz=sw)
    np_val = np_override if np_override is not None else npts * 2

    if not omit_procpar:
        write_varian_procpar(
            os.path.join(fid_dir, "procpar"),
            sfrq=sfrq, sw=sw, np_val=np_val,
            nucleus=nucleus, seqfil=seqfil,
            omit_keys=omit_keys
        )
    if not omit_fid:
        write_varian_fid(
            os.path.join(fid_dir, "fid"),
            fid_complex, np_val=np_val,
            swap_endian=swap_endian, truncate_ratio=truncate_ratio
        )
    return fid_dir


# ── JEOL Generator ────────────────────────────────────────────
def write_jeol_jdf(path, fid_complex, bf_hz=399780000.0, sw_hz=4000.0,
                   npts=1024, nucleus="1H", solvent="DMSO",
                   omit_blocks=None, swap_endian=False, truncate_ratio=1.0):
    """Write JEOL JDF file with preamble + param blocks + FID data."""
    normal_endian = "<"  # JEOL is little-endian
    endian = ">" if swap_endian else normal_endian
    endian_byte = 0 if swap_endian else 1  # 1=LE, 0=BE in JDF spec

    # Preamble (64 bytes)
    preamble = b"JEOL.NMR"  # 8 bytes magic
    preamble += struct.pack("<B", endian_byte)  # endian byte
    preamble += struct.pack("<H", 1)  # version
    preamble += struct.pack("<B", 2)  # data type byte size indicator
    preamble += b"\x00" * 52  # padding to 64 bytes

    # Parameter blocks (5 blocks × 64 bytes each)
    BLOCK_SIZE = 64
    block_specs = [
        ("X_OFFSET", 4, bf_hz),       # tc=4 (float64), BF in Hz
        ("X_SWEEP", 4, sw_hz),        # tc=4 (float64), SW in Hz
        ("X_PRESCANS", 3, nucleus),     # tc=3 (string), nucleus
        ("TOTAL_SCANS", 1, npts),      # tc=1 (uint32), number of points
        ("solvent", 3, solvent),        # tc=3 (string), solvent
    ]
    if omit_blocks:
        block_specs = [(n, t, v) for n, t, v in block_specs if n not in omit_blocks]

    param_blob = b""
    for name, tc, value in block_specs:
        block = b""
        block += struct.pack("<I", tc)  # type code (4 bytes)
        name_bytes = name.encode("ascii")[:28].ljust(28, b"\x00")
        block += name_bytes  # name (28 bytes)
        block += b"\x00" * 16  # flags (16 bytes)
        # value (8 bytes)
        if tc == 4:  # float64
            block += struct.pack("<d", float(value))
        elif tc == 1:  # uint32
            block += struct.pack("<I", int(value)) + b"\x00" * 4
        elif tc == 3:  # string
            s = str(value).encode("ascii")[:8].ljust(8, b"\x00")
            block += s
        else:
            block += b"\x00" * 8
        block += b"\x00" * 8  # padding
        assert len(block) == BLOCK_SIZE, f"Block size mismatch: {len(block)}"
        param_blob += block

    # Pad to reach data offset = 384
    target_offset = 64 + 5 * BLOCK_SIZE  # 64 + 320 = 384
    current = len(preamble) + len(param_blob)
    if current < target_offset:
        param_blob += b"\x00" * (target_offset - current)

    # FID data: sequential [real[0]..real[N-1], imag[0]..imag[N-1]] as float64
    reals = [r for r, _ in fid_complex]
    imags = [i for _, i in fid_complex]
    actual_npts = len(fid_complex)
    data_blob = struct.pack(f"{endian}{actual_npts}d", *reals)
    data_blob += struct.pack(f"{endian}{actual_npts}d", *imags)

    os.makedirs(os.path.dirname(path), exist_ok=True)
    full_blob = preamble + param_blob + data_blob
    if truncate_ratio < 1.0:
        # Truncate FID portion only, keep header intact
        header_size = target_offset
        fid_size = len(full_blob) - header_size
        trunc_fid = int(fid_size * truncate_ratio)
        full_blob = full_blob[:header_size + trunc_fid]

    with open(path, "wb") as f:
        f.write(full_blob)


def generate_jeol(out_dir, npts=1024, bf_hz=399780000.0, sw_hz=4000.0,
                  nucleus="1H",
                  omit_jdf=False, omit_blocks=None,
                  npts_override=None, swap_endian=False, truncate_ratio=1.0):
    """Generate a JEOL JDF file."""
    os.makedirs(out_dir, exist_ok=True)
    if omit_jdf:
        return  # Just create empty directory

    fid_complex = generate_fid_complex(npts, sw_hz=sw_hz)
    npts_param = npts_override if npts_override is not None else npts

    write_jeol_jdf(
        os.path.join(out_dir, "synthetic.jdf"),
        fid_complex, bf_hz=bf_hz, sw_hz=sw_hz,
        npts=npts_param, nucleus=nucleus,
        omit_blocks=omit_blocks, swap_endian=swap_endian,
        truncate_ratio=truncate_ratio
    )


# ── Category Generators ───────────────────────────────────────
ALL_CATEGORIES = [
    "corrupt_missing_fid",
    "corrupt_missing_params",
    "corrupt_missing_key",
    "corrupt_td_mismatch",
    "corrupt_truncated",
    "corrupt_endian",
    "param_variation",
]

def gen_corrupt_missing_fid(base):
    """Missing FID file: acqus/procpar present but no fid data."""
    entries = []
    d = os.path.join(base, "corrupt_missing_fid")

    # Bruker: acqus present, no fid
    generate_bruker(os.path.join(d, "bruker_no_fid"), omit_fid=True)
    entries.append(("SYN_CMF01", "Bruker", "Synthetic", "TopSpin_3.2", "1H", "zg", "1",
                    "synthetic", f"data/synthetic/corrupt_missing_fid/bruker_no_fid",
                    "pending", "Synthetic: missing fid file", True))

    # Varian: procpar present, no fid
    generate_varian(os.path.join(d, "varian_no_fid"), omit_fid=True)
    entries.append(("SYN_CMF02", "Varian", "Synthetic", "VnmrJ_synth", "1H", "s2pul", "1",
                    "synthetic", f"data/synthetic/corrupt_missing_fid/varian_no_fid.fid",
                    "pending", "Synthetic: missing fid file", True))

    # JEOL: empty directory (no JDF)
    generate_jeol(os.path.join(d, "jeol_no_jdf"), omit_jdf=True)
    entries.append(("SYN_CMF03", "JEOL", "Synthetic", "Delta_synth", "1H", "zg", "1",
                    "synthetic", f"data/synthetic/corrupt_missing_fid/jeol_no_jdf",
                    "pending", "Synthetic: missing JDF file (empty dir)", True))

    print(f"  corrupt_missing_fid: 3 datasets generated")
    return entries


def gen_corrupt_missing_params(base):
    """Missing parameter file: fid present but no acqus/procpar."""
    entries = []
    d = os.path.join(base, "corrupt_missing_params")

    # Bruker: fid present, no acqus
    generate_bruker(os.path.join(d, "bruker_no_acqus"), omit_acqus=True)
    entries.append(("SYN_CMP01", "Bruker", "Synthetic", "TopSpin_3.2", "1H", "zg", "1",
                    "synthetic", f"data/synthetic/corrupt_missing_params/bruker_no_acqus",
                    "pending", "Synthetic: missing acqus file", True))

    # Varian: fid present, no procpar
    generate_varian(os.path.join(d, "varian_no_procpar"), omit_procpar=True)
    entries.append(("SYN_CMP02", "Varian", "Synthetic", "VnmrJ_synth", "1H", "s2pul", "1",
                    "synthetic", f"data/synthetic/corrupt_missing_params/varian_no_procpar.fid",
                    "pending", "Synthetic: missing procpar file", True))

    print(f"  corrupt_missing_params: 2 datasets generated")
    return entries


def gen_corrupt_missing_key(base):
    """Key parameters removed from param file."""
    entries = []
    d = os.path.join(base, "corrupt_missing_key")

    # Bruker: no BF1
    generate_bruker(os.path.join(d, "bruker_no_bf1"), omit_keys=["BF1"])
    entries.append(("SYN_CMK01", "Bruker", "Synthetic", "TopSpin_3.2", "1H", "zg", "1",
                    "synthetic", f"data/synthetic/corrupt_missing_key/bruker_no_bf1",
                    "pending", "Synthetic: BF1 removed from acqus", True))

    # Bruker: no SW_h
    generate_bruker(os.path.join(d, "bruker_no_sw"), omit_keys=["SW_h"])
    entries.append(("SYN_CMK02", "Bruker", "Synthetic", "TopSpin_3.2", "1H", "zg", "1",
                    "synthetic", f"data/synthetic/corrupt_missing_key/bruker_no_sw",
                    "pending", "Synthetic: SW_h removed from acqus", True))

    # Bruker: no TD
    generate_bruker(os.path.join(d, "bruker_no_td"), omit_keys=["TD"])
    entries.append(("SYN_CMK03", "Bruker", "Synthetic", "TopSpin_3.2", "1H", "zg", "1",
                    "synthetic", f"data/synthetic/corrupt_missing_key/bruker_no_td",
                    "pending", "Synthetic: TD removed from acqus", True))

    # Varian: no sfrq
    generate_varian(os.path.join(d, "varian_no_sfrq"), omit_keys=["sfrq"])
    entries.append(("SYN_CMK04", "Varian", "Synthetic", "VnmrJ_synth", "1H", "s2pul", "1",
                    "synthetic", f"data/synthetic/corrupt_missing_key/varian_no_sfrq.fid",
                    "pending", "Synthetic: sfrq removed from procpar", True))

    # Varian: no sw
    generate_varian(os.path.join(d, "varian_no_sw"), omit_keys=["sw"])
    entries.append(("SYN_CMK05", "Varian", "Synthetic", "VnmrJ_synth", "1H", "s2pul", "1",
                    "synthetic", f"data/synthetic/corrupt_missing_key/varian_no_sw.fid",
                    "pending", "Synthetic: sw removed from procpar", True))

    # JEOL: no X_OFFSET (BF)
    generate_jeol(os.path.join(d, "jeol_no_xoffset"), omit_blocks=["X_OFFSET"])
    entries.append(("SYN_CMK06", "JEOL", "Synthetic", "Delta_synth", "1H", "zg", "1",
                    "synthetic", f"data/synthetic/corrupt_missing_key/jeol_no_xoffset",
                    "pending", "Synthetic: X_OFFSET block removed from JDF", True))

    # JEOL: no X_SWEEP (SW)
    generate_jeol(os.path.join(d, "jeol_no_xsweep"), omit_blocks=["X_SWEEP"])
    entries.append(("SYN_CMK07", "JEOL", "Synthetic", "Delta_synth", "1H", "zg", "1",
                    "synthetic", f"data/synthetic/corrupt_missing_key/jeol_no_xsweep",
                    "pending", "Synthetic: X_SWEEP block removed from JDF", True))

    print(f"  corrupt_missing_key: 7 datasets generated")
    return entries


def gen_corrupt_td_mismatch(base):
    """TD/np in params inflated to 2x actual fid size."""
    entries = []
    d = os.path.join(base, "corrupt_td_mismatch")
    real_npts = 1024

    # Bruker: TD=4096 but fid has only 1024 complex pts (2048 values)
    generate_bruker(os.path.join(d, "bruker_td_2x"), npts=real_npts, td_override=real_npts * 4)
    entries.append(("SYN_CTD01", "Bruker", "Synthetic", "TopSpin_3.2", "1H", "zg", "1",
                    "synthetic", f"data/synthetic/corrupt_td_mismatch/bruker_td_2x",
                    "pending", "Synthetic: TD=4096 but fid has 2048 values (1024 complex)", True))

    # Varian: np=4096 but fid has only 2048 values
    generate_varian(os.path.join(d, "varian_np_2x"), npts=real_npts, np_override=real_npts * 4)
    entries.append(("SYN_CTD02", "Varian", "Synthetic", "VnmrJ_synth", "1H", "s2pul", "1",
                    "synthetic", f"data/synthetic/corrupt_td_mismatch/varian_np_2x.fid",
                    "pending", "Synthetic: np=4096 but fid has 2048 values", True))

    # JEOL: TOTAL_SCANS=2048 but fid has only 1024 complex pts
    generate_jeol(os.path.join(d, "jeol_npts_2x"), npts=real_npts, npts_override=real_npts * 2)
    entries.append(("SYN_CTD03", "JEOL", "Synthetic", "Delta_synth", "1H", "zg", "1",
                    "synthetic", f"data/synthetic/corrupt_td_mismatch/jeol_npts_2x",
                    "pending", "Synthetic: TOTAL_SCANS=2048 but fid has 1024 complex pts", True))

    print(f"  corrupt_td_mismatch: 3 datasets generated")
    return entries


def gen_corrupt_truncated(base):
    """FID file truncated to 25% of expected size."""
    entries = []
    d = os.path.join(base, "corrupt_truncated")

    # Bruker: fid truncated to 25%
    generate_bruker(os.path.join(d, "bruker_trunc25"), truncate_ratio=0.25)
    entries.append(("SYN_CTR01", "Bruker", "Synthetic", "TopSpin_3.2", "1H", "zg", "1",
                    "synthetic", f"data/synthetic/corrupt_truncated/bruker_trunc25",
                    "pending", "Synthetic: fid truncated to 25% of expected size", True))

    # Varian: fid truncated to 25%
    generate_varian(os.path.join(d, "varian_trunc25"), truncate_ratio=0.25)
    entries.append(("SYN_CTR02", "Varian", "Synthetic", "VnmrJ_synth", "1H", "s2pul", "1",
                    "synthetic", f"data/synthetic/corrupt_truncated/varian_trunc25.fid",
                    "pending", "Synthetic: fid truncated to 25% (including headers)", True))

    # JEOL: jdf truncated to 25% of FID portion
    generate_jeol(os.path.join(d, "jeol_trunc25"), truncate_ratio=0.25)
    entries.append(("SYN_CTR03", "JEOL", "Synthetic", "Delta_synth", "1H", "zg", "1",
                    "synthetic", f"data/synthetic/corrupt_truncated/jeol_trunc25",
                    "pending", "Synthetic: JDF FID portion truncated to 25%", True))

    print(f"  corrupt_truncated: 3 datasets generated")
    return entries


def gen_corrupt_endian(base):
    """Byte order swapped (LE↔BE) in FID data, but param file claims original endianness."""
    entries = []
    d = os.path.join(base, "corrupt_endian")

    # Bruker: BYTORDA=0 (LE expected) but fid written as BE — true mismatch
    out = os.path.join(d, "bruker_endian_swap")
    os.makedirs(out, exist_ok=True)
    fid_complex = generate_fid_complex(1024, sw_hz=4000.0)
    write_bruker_acqus(os.path.join(out, "acqus"), bytorda=0)  # claims LE
    write_bruker_fid(os.path.join(out, "fid"), fid_complex, swap_endian=True)  # writes BE
    entries.append(("SYN_CEN01", "Bruker", "Synthetic", "TopSpin_3.2", "1H", "zg", "1",
                    "synthetic", f"data/synthetic/corrupt_endian/bruker_endian_swap",
                    "pending", "Synthetic: BYTORDA=0 (LE) but fid written as BE", True))

    # Varian: normally BE, swap to LE
    generate_varian(os.path.join(d, "varian_endian_swap"), swap_endian=True)
    entries.append(("SYN_CEN02", "Varian", "Synthetic", "VnmrJ_synth", "1H", "s2pul", "1",
                    "synthetic", f"data/synthetic/corrupt_endian/varian_endian_swap.fid",
                    "pending", "Synthetic: fid byte-order swapped (BE normally, now LE)", True))

    # JEOL: normally LE, swap to BE (endian byte=0)
    generate_jeol(os.path.join(d, "jeol_endian_swap"), swap_endian=True)
    entries.append(("SYN_CEN03", "JEOL", "Synthetic", "Delta_synth", "1H", "zg", "1",
                    "synthetic", f"data/synthetic/corrupt_endian/jeol_endian_swap",
                    "pending", "Synthetic: JDF endian byte=0 with BE FID data", True))

    print(f"  corrupt_endian: 3 datasets generated")
    return entries


def gen_param_variation(base):
    """Valid data with varying TD and SW. All should PASS validation."""
    entries = []
    d = os.path.join(base, "param_variation")

    variations = [
        # (label, npts, sw_hz)
        ("td8k_sw1k",   4096,  1000.0),
        ("td8k_sw5k",   4096,  5000.0),
        ("td8k_sw10k",  4096, 10000.0),
        ("td16k_sw5k",  8192,  5000.0),
        ("td32k_sw5k", 16384,  5000.0),
        ("td64k_sw5k", 32768,  5000.0),
    ]

    idx = 1
    for label, npts, sw in variations:
        for vendor in ["bruker", "varian", "jeol"]:
            tag = f"{vendor}_{label}"
            vid = f"SYN_PV{idx:02d}"

            if vendor == "bruker":
                generate_bruker(os.path.join(d, tag), npts=npts, sw_hz=sw)
                entries.append((vid, "Bruker", "Synthetic", "TopSpin_3.2", "1H", "zg", "1",
                                "synthetic", f"data/synthetic/param_variation/{tag}",
                                "pending", f"Variation: TD={npts*2}, SW={sw}Hz", False))
            elif vendor == "varian":
                fid_dir = generate_varian(os.path.join(d, tag), npts=npts, sw=sw)
                rel = os.path.relpath(fid_dir, PROJECT_ROOT).replace("\\", "/")
                entries.append((vid, "Varian", "Synthetic", "VnmrJ_synth", "1H", "s2pul", "1",
                                "synthetic", rel,
                                "pending", f"Variation: np={npts*2}, SW={sw}Hz", False))
            else:
                generate_jeol(os.path.join(d, tag), npts=npts, sw_hz=sw)
                entries.append((vid, "JEOL", "Synthetic", "Delta_synth", "1H", "zg", "1",
                                "synthetic", f"data/synthetic/param_variation/{tag}",
                                "pending", f"Variation: npts={npts}, SW={sw}Hz", False))
            idx += 1

    print(f"  param_variation: {len(entries)} datasets generated")
    return entries


# ── Registry Update ───────────────────────────────────────────
def update_registry(entries):
    """Append new entries to dataset_registry.csv."""
    # Read existing
    existing_ids = set()
    if os.path.isfile(REGISTRY_PATH):
        with open(REGISTRY_PATH, "r", newline="", encoding="utf-8") as f:
            reader = csv.reader(f)
            header = next(reader)
            for row in reader:
                if row:
                    existing_ids.add(row[0])

    new_count = 0
    with open(REGISTRY_PATH, "a", newline="", encoding="utf-8") as f:
        writer = csv.writer(f, quoting=csv.QUOTE_ALL)
        for entry in entries:
            ds_id = entry[0]
            if ds_id in existing_ids:
                continue
            # entry: (id, vendor, instrument, sw_ver, nucleus, exp, dim, source, path, status, notes, is_corrupted)
            row = list(entry[:11])  # drop is_corrupted for now (column not yet in CSV)
            writer.writerow(row)
            new_count += 1

    print(f"\nRegistry: {new_count} new entries appended ({len(existing_ids)} existing)")


# ── Main ──────────────────────────────────────────────────────
GENERATORS = {
    "corrupt_missing_fid":    gen_corrupt_missing_fid,
    "corrupt_missing_params": gen_corrupt_missing_params,
    "corrupt_missing_key":    gen_corrupt_missing_key,
    "corrupt_td_mismatch":    gen_corrupt_td_mismatch,
    "corrupt_truncated":      gen_corrupt_truncated,
    "corrupt_endian":         gen_corrupt_endian,
    "param_variation":        gen_param_variation,
}


def main():
    parser = argparse.ArgumentParser(description="Generate synthetic NMR data (corrupt + variation)")
    parser.add_argument("--category", "-c", choices=ALL_CATEGORIES,
                        help="Generate only this category")
    parser.add_argument("--register", "-r", action="store_true",
                        help="Append generated entries to dataset_registry.csv")
    args = parser.parse_args()

    cats = [args.category] if args.category else ALL_CATEGORIES

    print(f"=== Synthetic NMR Data Generator ===")
    print(f"Output: {SYNTH_DIR}")
    print(f"Categories: {', '.join(cats)}\n")

    all_entries = []
    for cat in cats:
        print(f"[{cat}]")
        entries = GENERATORS[cat](SYNTH_DIR)
        all_entries.extend(entries)

    print(f"\nTotal: {len(all_entries)} datasets generated")

    if args.register:
        update_registry(all_entries)
    else:
        print("(Use --register to append to registry)")


if __name__ == "__main__":
    main()
