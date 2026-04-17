"""Generate a minimal synthetic nmrML test file for NML-5 smoke testing.

Output: data/synthetic/nmrml/synth_1H_500MHz.nmrML

The file is a minimal but valid nmrML 1.rc1 document containing:
  - 1D 1H FID at 500 MHz in D2O
  - Complex128 (double precision) FID encoded as Base64
  - Lorentzian peaks matching a simple metabolite (2 peaks)
"""

import base64
import math
import struct
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
OUT_DIR   = REPO_ROOT / "data" / "synthetic" / "nmrml"
OUT_DIR.mkdir(parents=True, exist_ok=True)


def make_fid_complex128(npts: int, bf_mhz: float, sw_hz: float) -> tuple[list, list]:
    """Generate a synthetic 1H FID (two Lorentzian peaks).

    Returns (re_list, im_list) each of length npts.
    """
    dt = 1.0 / sw_hz
    center_hz = sw_hz / 2.0  # carrier at centre of sweep

    # Two peaks offset from carrier (in Hz)
    peaks = [
        (2.1 * bf_mhz - center_hz, 10000, 0.3),   # 2.1 ppm peak
        (1.2 * bf_mhz - center_hz,  6000, 0.4),   # 1.2 ppm peak
    ]

    re = [0.0] * npts
    im = [0.0] * npts
    for k in range(npts):
        t = k * dt
        for (freq_off, amp, t2) in peaks:
            env = amp * math.exp(-t / t2)
            re[k] += env * math.cos(2 * math.pi * freq_off * t)
            im[k] += env * math.sin(2 * math.pi * freq_off * t)
    return re, im


def encode_complex128_b64(re: list, im: list) -> str:
    """Interleave re/im as 64-bit doubles, return Base64 string."""
    n = len(re)
    buf = bytearray(n * 2 * 8)  # 2 * n * 8 bytes (double = 8 bytes)
    for k in range(n):
        struct.pack_into('<d', buf, k * 16,      re[k])
        struct.pack_into('<d', buf, k * 16 + 8,  im[k])
    return base64.b64encode(bytes(buf)).decode('ascii')


NMRML_TEMPLATE = """\
<?xml version="1.0" encoding="UTF-8"?>
<nmrML xmlns="http://www.nmrml.org/schema"
       xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
       xsi:schemaLocation="http://www.nmrml.org/schema http://www.nmrml.org/schema/nmrML.xsd"
       version="1.0.rc1">
  <fileDescription>
    <title>Synthetic 1H 500 MHz FID (AnyNMR NML-5 smoke test)</title>
  </fileDescription>
  <acquisition>
    <acquisition1D>
      <acquisitionParameterSet numberOfDataPoints="{npts}"
                               byteFormat="Complex128"
                               byteOrderBig="false"
                               groupDelay="0">
        <acquisitionNucleus cvRef="NMRCV" accession="NMR:1000710"/>
        <effectiveExcitationField value="{bf}" unitName="megahertz"/>
        <sweepWidth value="{sw_hz}" unitName="Hz"/>
      </acquisitionParameterSet>
      <fidData encoding="base64" byteFormat="Complex128">{fid_b64}</fidData>
    </acquisition1D>
  </acquisition>
</nmrML>
"""


def main() -> None:
    npts   = 8192
    bf_mhz = 500.13
    sw_hz  = 6000.0

    re, im = make_fid_complex128(npts, bf_mhz, sw_hz)
    fid_b64 = encode_complex128_b64(re, im)

    content = NMRML_TEMPLATE.format(
        npts=npts,
        bf=bf_mhz,
        sw_hz=sw_hz,
        fid_b64=fid_b64,
    )

    out_path = OUT_DIR / "synth_1H_500MHz.nmrML"
    out_path.write_text(content, encoding='utf-8')
    print(f"  Created: {out_path.relative_to(REPO_ROOT)}  ({out_path.stat().st_size:,} bytes)")
    print(f"  npts={npts}  bf={bf_mhz} MHz  sw={sw_hz} Hz")
    print("Done.")


if __name__ == "__main__":
    main()
