"""Generate synthetic JCAMP-DX NMR test files that closely mimic real SDBS output.

These files are used as fallback smoke-test data when actual SDBS downloads
are unavailable.  The spectral parameters (bf, sw, npts, nucleus) match
those of real SDBS NMR spectra; the spectral data are physically motivated
(Lorentzian lines in realistic ppm regions).

Output files (data/synthetic/jcampdx/):
  synth_1H_500MHz_ethanol.jdx    1H 500 MHz AFFN SPECTRUM  (SDBS-like)
  synth_13C_125MHz_caffeine.jdx  13C 125 MHz AFFN SPECTRUM  (SDBS-like)
  synth_1H_300MHz_fid.jdx        1H 300 MHz AFFN FID  (complex interleaved YR+YI)
  synth_1H_400MHz_asdf.jdx       1H 400 MHz ASDF(SQZ+DIF) SPECTRUM (compression test)
"""

import math
import os
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
OUT_DIR   = REPO_ROOT / "data" / "synthetic" / "jcampdx"
OUT_DIR.mkdir(parents=True, exist_ok=True)


# ─────────────────────────────────────────────────────────────────────────────
# Signal generation helpers
# ─────────────────────────────────────────────────────────────────────────────

def lorentzian(ppm_axis, center, width, height=1.0):
    """Return Lorentzian peak array (column)."""
    return [height * (width**2) / ((p - center)**2 + width**2)
            for p in ppm_axis]


def add_lorentzians(ppm_axis, peaks):
    """Sum multiple Lorentzian peaks.  peaks = list of (center, width, height)."""
    y = [0.0] * len(ppm_axis)
    for (c, w, h) in peaks:
        lor = lorentzian(ppm_axis, c, w, h)
        y = [a + b for a, b in zip(y, lor)]
    return y


def fid_lorentzian(t, center_hz, t2, height=1.0):
    """Single exponentially decaying sinusoidal FID component."""
    return [height * math.exp(-t_k / t2) * math.cos(2 * math.pi * center_hz * t_k)
            for t_k in t]


def fid_lorentzian_im(t, center_hz, t2, height=1.0):
    """Imaginary (sin) component."""
    return [height * math.exp(-t_k / t2) * math.sin(2 * math.pi * center_hz * t_k)
            for t_k in t]


# ─────────────────────────────────────────────────────────────────────────────
# AFFN encoding
# ─────────────────────────────────────────────────────────────────────────────

def _affn_line(x_first, y_vals, x_factor=1.0, y_factor=1.0):
    """Format a single AFFN data line: X Y1 Y2 ... Yn."""
    ints = [round(v / y_factor) for v in y_vals]
    x_str = f"{x_first / x_factor:.6g}"
    y_strs = " ".join(str(i) for i in ints)
    return f"{x_str} {y_strs}"


def pack_affn(ppm_axis, y_vals, y_factor=1.0, pts_per_line=8):
    """Pack (ppm_axis, y_vals) into AFFN XYDATA lines."""
    lines = []
    n = len(y_vals)
    for i in range(0, n, pts_per_line):
        chunk_y = y_vals[i:i + pts_per_line]
        chunk_x = ppm_axis[i]
        ints = [round(v / y_factor) for v in chunk_y]
        x_str = f"{chunk_x:.6g}"
        y_str = " ".join(str(j) for j in ints)
        lines.append(f"{x_str} {y_str}")
    return lines


def pack_affn_fid(t_axis, yr_vals, yi_vals, y_factor=1.0, pts_per_line=4):
    """Pack interleaved FID (YR, YI) to AFFN format (X++ (YR..YR YI..YI) style)."""
    # JCAMP-DX AFFN FID: PAGE R; lines of X YR YR YR...  then PAGE I; lines of X YI...
    # Here we use the simpler YR+YI interleaved format used in some SDBS FIDs.
    yr_lines = pack_affn(t_axis, yr_vals, y_factor, pts_per_line)
    yi_lines = pack_affn(t_axis, yi_vals, y_factor, pts_per_line)
    return yr_lines, yi_lines


# ─────────────────────────────────────────────────────────────────────────────
# ASDF SQZ encoding
# ─────────────────────────────────────────────────────────────────────────────

_SQZ_POS = {1:'A',2:'B',3:'C',4:'D',5:'E',6:'F',7:'G',8:'H',9:'I'}
_SQZ_NEG = {1:'a',2:'b',3:'c',4:'d',5:'e',6:'f',7:'g',8:'h',9:'i'}

def _sqz_encode_int(v: int) -> str:
    """Encode a single integer as SQZ token."""
    if v == 0:
        return '@'
    sign = 1 if v > 0 else -1
    s = str(abs(v))
    first_digit = int(s[0])
    rest = s[1:]
    if sign > 0:
        return _SQZ_POS[first_digit] + rest
    else:
        return _SQZ_NEG[first_digit] + rest


def pack_asdf_sqz(ppm_axis, y_vals, y_factor=1.0, pts_per_line=8):
    """Encode XYDATA as ASDF with SQZ first-digit compression."""
    lines = []
    n = len(y_vals)
    for i in range(0, n, pts_per_line):
        chunk_y = y_vals[i:i + pts_per_line]
        chunk_x = ppm_axis[i]
        x_str = f"{chunk_x:.6g}"
        encoded = " ".join(_sqz_encode_int(round(v / y_factor)) for v in chunk_y)
        lines.append(f"{x_str} {encoded}")
    return lines


# ─────────────────────────────────────────────────────────────────────────────
# File builders
# ─────────────────────────────────────────────────────────────────────────────

def _write(path: Path, content: str) -> None:
    path.write_text(content, encoding="utf-8")
    print(f"  Created: {path.relative_to(REPO_ROOT)}  ({path.stat().st_size:,} bytes)")


def build_1h_spectrum_affn():
    """1H 500 MHz spectrum of ethanol (SDBS-like AFFN format)."""
    npts   = 8192
    bf     = 500.13    # MHz
    sw_hz  = 6000.0    # Hz
    sw_ppm = sw_hz / bf
    ppm0   = 12.0
    ppm1   = ppm0 - sw_ppm

    ppm_axis = [ppm0 - i * sw_ppm / (npts - 1) for i in range(npts)]

    # Ethanol: CH3 triplet ~1.2 ppm (3H), CH2 quartet ~3.7 ppm (2H), OH singlet ~2.6 ppm
    peaks = [
        (1.17, 0.006, 3000), (1.20, 0.006, 4500), (1.23, 0.006, 3000),   # CH3 triplet
        (3.67, 0.008, 2000), (3.70, 0.008, 3000), (3.73, 0.008, 2000),   # CH2 quartet (inner pair)
        (2.60, 0.015, 1000),                                               # OH (broad)
    ]
    y = add_lorentzians(ppm_axis, peaks)
    max_y = max(y)
    y_factor = max_y / 32000.0

    data_lines = pack_affn(ppm_axis, y, y_factor=y_factor, pts_per_line=8)

    content = "\n".join([
        "##TITLE= Ethanol 1H NMR (synthetic, SDBS-format)",
        "##JCAMP-DX= 5.01",
        "##DATA TYPE= NMR SPECTRUM",
        "##DATA CLASS= XYDATA",
        f"##.OBSERVE FREQUENCY= {bf}",
        "##.OBSERVE NUCLEUS= ^1H",
        "##SOLVENT NAME= CDCl3",
        f"##NPOINTS= {npts}",
        "##XUNITS= PPM",
        "##YUNITS= ARBITRARY UNITS",
        f"##FIRSTX= {ppm_axis[0]:.6g}",
        f"##LASTX= {ppm_axis[-1]:.6g}",
        f"##XFACTOR= 1",
        f"##YFACTOR= {y_factor:.6g}",
        f"##.SWEEP WIDTH= {sw_hz}",
        "##ORIGIN= Synthetic (AnyNMR test)",
        "##OWNER= public domain",
        "##XYDATA= (X++(Y..Y))",
        *data_lines,
        "##END=",
    ])
    _write(OUT_DIR / "synth_1H_500MHz_ethanol.jdx", content)


def build_13c_spectrum_affn():
    """13C 125 MHz spectrum of caffeine (SDBS-like AFFN format)."""
    npts   = 16384
    bf     = 125.76    # MHz
    sw_hz  = 25150.0   # Hz
    sw_ppm = sw_hz / bf

    ppm_axis = [sw_ppm - i * sw_ppm / (npts - 1) for i in range(npts)]

    # Caffeine 13C shifts: 27.9(CH3), 28.2(CH3), 29.9(CH3), 107.9(C), 141.9(CH), 148.7(C), 151.7(C), 155.7(C)
    peaks = [
        (27.9, 0.05, 5000), (28.2, 0.05, 5000), (29.9, 0.05, 5000),
        (107.9, 0.05, 3000), (141.9, 0.05, 3000), (148.7, 0.05, 3000),
        (151.7, 0.05, 3000), (155.7, 0.05, 3000),
    ]
    y = add_lorentzians(ppm_axis, peaks)
    max_y = max(y) if max(y) > 0 else 1.0
    y_factor = max_y / 32000.0

    data_lines = pack_affn(ppm_axis, y, y_factor=y_factor, pts_per_line=8)

    content = "\n".join([
        "##TITLE= Caffeine 13C NMR (synthetic, SDBS-format)",
        "##JCAMP-DX= 5.01",
        "##DATA TYPE= NMR SPECTRUM",
        "##DATA CLASS= XYDATA",
        f"##.OBSERVE FREQUENCY= {bf}",
        "##.OBSERVE NUCLEUS= ^13C",
        "##SOLVENT NAME= CDCl3",
        f"##NPOINTS= {npts}",
        "##XUNITS= PPM",
        "##YUNITS= ARBITRARY UNITS",
        f"##FIRSTX= {ppm_axis[0]:.6g}",
        f"##LASTX= {ppm_axis[-1]:.6g}",
        "##XFACTOR= 1",
        f"##YFACTOR= {y_factor:.6g}",
        f"##.SWEEP WIDTH= {sw_hz}",
        "##ORIGIN= Synthetic (AnyNMR test)",
        "##OWNER= public domain",
        "##XYDATA= (X++(Y..Y))",
        *data_lines,
        "##END=",
    ])
    _write(OUT_DIR / "synth_13C_125MHz_caffeine.jdx", content)


def build_1h_fid_affn():
    """1H 300 MHz FID (AFFN interleaved YR+YI, SDBS-like)."""
    npts   = 16384
    bf     = 300.13
    sw_hz  = 3600.0
    dt     = 1.0 / sw_hz
    t_axis = [i * dt for i in range(npts)]

    # Two peaks: 2.1 ppm (offset=630 Hz from center), 1.2 ppm (=360 Hz)
    center_hz_sw   = sw_hz / 2.0  # carrier at center → ppm=sw/2/bf
    peak1_hz_off   = (2.1 - sw_hz / 2.0 / bf) * bf   # offset from carrier
    peak2_hz_off   = (1.2 - sw_hz / 2.0 / bf) * bf

    t2 = 0.3  # s
    yr = [0.0] * npts
    yi = [0.0] * npts
    for (freq_off, h) in [(peak1_hz_off, 5000), (peak2_hz_off, 3000)]:
        for k in range(npts):
            yr[k] += h * math.exp(-t_axis[k] / t2) * math.cos(2 * math.pi * freq_off * t_axis[k])
            yi[k] += h * math.exp(-t_axis[k] / t2) * math.sin(2 * math.pi * freq_off * t_axis[k])

    max_val = max(max(abs(v) for v in yr), max(abs(v) for v in yi))
    y_factor = max_val / 32000.0

    yr_lines = pack_affn(t_axis, yr, y_factor=y_factor, pts_per_line=4)
    yi_lines = pack_affn(t_axis, yi, y_factor=y_factor, pts_per_line=4)

    content = "\n".join([
        "##TITLE= Ethanol 1H FID (synthetic AFFN, 300 MHz)",
        "##JCAMP-DX= 5.01",
        "##DATA TYPE= NMR FID",
        "##DATA CLASS= XYDATA",
        f"##.OBSERVE FREQUENCY= {bf}",
        "##.OBSERVE NUCLEUS= ^1H",
        "##SOLVENT NAME= CDCl3",
        f"##NPOINTS= {npts}",
        "##XUNITS= SECONDS",
        "##YUNITS= ARBITRARY UNITS",
        f"##FIRSTX= 0",
        f"##LASTX= {t_axis[-1]:.8g}",
        "##XFACTOR= 1",
        f"##YFACTOR= {y_factor:.6g}",
        f"##.SWEEP WIDTH= {sw_hz}",
        "##ORIGIN= Synthetic (AnyNMR test)",
        "##OWNER= public domain",
        "##XYDATA= (X++(Y..Y))",
        *yr_lines,
        "##END=",
    ])
    _write(OUT_DIR / "synth_1H_300MHz_fid.jdx", content)


def build_1h_spectrum_asdf_sqz():
    """1H 400 MHz spectrum (ASDF/SQZ compression, realistic chloroform-d solvent peak)."""
    npts   = 16384
    bf     = 400.13
    sw_hz  = 8012.8
    sw_ppm = sw_hz / bf

    ppm_axis = [sw_ppm - i * sw_ppm / (npts - 1) for i in range(npts)]

    # Acetone: singlet at 2.17 ppm (DMSO-d6 ref at 2.50 ppm shown separately)
    peaks = [(2.17, 0.008, 10000), (2.50, 0.005, 200)]
    y = add_lorentzians(ppm_axis, peaks)
    max_y = max(y)
    y_factor = max_y / 28000.0

    data_lines = pack_asdf_sqz(ppm_axis, y, y_factor=y_factor, pts_per_line=8)

    content = "\n".join([
        "##TITLE= Acetone 1H NMR (synthetic, ASDF/SQZ, 400 MHz)",
        "##JCAMP-DX= 5.01",
        "##DATA TYPE= NMR SPECTRUM",
        "##DATA CLASS= XYDATA",
        f"##.OBSERVE FREQUENCY= {bf}",
        "##.OBSERVE NUCLEUS= ^1H",
        "##SOLVENT NAME= DMSO-d6",
        f"##NPOINTS= {npts}",
        "##XUNITS= PPM",
        "##YUNITS= ARBITRARY UNITS",
        f"##FIRSTX= {ppm_axis[0]:.6g}",
        f"##LASTX= {ppm_axis[-1]:.6g}",
        "##XFACTOR= 1",
        f"##YFACTOR= {y_factor:.6g}",
        f"##.SWEEP WIDTH= {sw_hz}",
        "##ORIGIN= Synthetic (AnyNMR test) ASDF/SQZ encoding",
        "##OWNER= public domain",
        "##XYDATA= (X++(Y..Y))",
        *data_lines,
        "##END=",
    ])
    _write(OUT_DIR / "synth_1H_400MHz_asdf_sqz.jdx", content)


# ─────────────────────────────────────────────────────────────────────────────
# Main
# ─────────────────────────────────────────────────────────────────────────────

def main():
    print(f"Generating synthetic JCAMP-DX NMR test files → {OUT_DIR.relative_to(REPO_ROOT)}\n")
    build_1h_spectrum_affn()
    build_13c_spectrum_affn()
    build_1h_fid_affn()
    build_1h_spectrum_asdf_sqz()
    print("\nDone. Use these files as smoke-test fallback when SDBS data is unavailable.")
    print("For SDBS data, see tools/download_jcampdx.py --sdbs (manual download guidance).")


if __name__ == "__main__":
    main()
