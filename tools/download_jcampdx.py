"""Download JCAMP-DX NMR spectra for AnyNMR smoke tests.

Sources (all open-access, programmatic download permitted):
  1. SDBS (産総研) — individual .jdx files via direct CGI URL
       NOTE: SDBS prohibits robot mass-download.  This script downloads
       ONLY the minimum files required for smoke tests (<=10 files).
       Always observe a 5-second delay between requests.
  2. jcamp Python library test data (GitHub, MIT licensed)
       https://github.com/nzhagen/jcamp — NMR spectra used as reference
       test data for JCAMP-DX parsers.
  3. Robert Lancashire reference test files (via jcamp repo)
       Canonical JCAMP-DX test suite published by R. J. Lancashire.

Output layout
-------------
  data/external/sdbs/
      sdbs_<sdbsno>_<nucleus>_<name>.jdx    SDBS files
  data/external/jcampdx_ref/
      <name>.jdx                             jcamp-lib / Lancashire reference

Usage
-----
  # Download all (SDBS + reference):
  python tools/download_jcampdx.py

  # SDBS only (default, small set):
  python tools/download_jcampdx.py --sdbs

  # Reference test files only (no rate-limit needed):
  python tools/download_jcampdx.py --ref

  # Dry-run (show URLs, no download):
  python tools/download_jcampdx.py --dry-run

SDBS manual download (fallback if CGI is blocked)
--------------------------------------------------
  Visit https://sdbs.db.aist.go.jp/sdbs/cgi-bin/direct_frame_top.cgi
  Search for the compound, open spectrum, click "Download JCAMP-DX".
  Save to  data/external/sdbs/<sdbsno>_1H.jdx  etc.

  Recommended compounds:
    Ethanol      SDBS-NMR-CDS-00-117  (1H + 13C)
    Chloroform   SDBS-NMR-CDS-00-117  (1H)
    Acetone      SDBS-NMR-CDS-01-801  (1H + 13C)
"""

import argparse
import os
import re
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
REPO_ROOT  = Path(__file__).resolve().parents[1]
SDBS_DIR   = REPO_ROOT / "data" / "external" / "sdbs"
REF_DIR    = REPO_ROOT / "data" / "external" / "jcampdx_ref"

# ---------------------------------------------------------------------------
# SDBS target list  (SDBS No., nucleus, safe filename label)
# Only the minimum set required for JDX-8 smoke test.
# Observed delay: 5 s between requests (SDBS policy: no robot mass-download).
# ---------------------------------------------------------------------------
SDBS_TARGETS = [
    # (sdbsno, nucleus_tag, label)
    (1316,  "1H",  "ethanol_1H"),
    (1644,  "13C", "ethanol_13C"),
    (2800,  "1H",  "acetone_1H"),
    (11748, "13C", "acetone_13C"),
]

SDBS_CGI_URL = "https://sdbs.db.aist.go.jp/sdbs/cgi-bin/cre_jdx.cgi?sdbsno={sdbsno}"
SDBS_REFERER = "https://sdbs.db.aist.go.jp/"
SDBS_DELAY_S = 5  # seconds between requests — respect SDBS policy

# ---------------------------------------------------------------------------
# jcamp library reference NMR files (MIT-licensed, GitHub)
# ---------------------------------------------------------------------------
JCAMP_REPO_RAW = "https://raw.githubusercontent.com/nzhagen/jcamp/master/"
REF_NMR_FILES = [
    # (remote path in repo, local filename)
    ("data/hnmr_spectra/ethanol_nmr.jdx",                          "ethanol_1H_jcamplib.jdx"),
    ("data/Robert_J_Lancashire_test_data/ofid1.jdx",               "lancashire_ofid1_1H_fid.jdx"),
    ("data/Robert_J_Lancashire_test_data/ofid2.jdx",               "lancashire_ofid2_1H_fid.jdx"),
    ("data/Robert_J_Lancashire_test_data/sqzdec1.jdx",             "lancashire_sqzdec1.jdx"),
    ("data/Robert_J_Lancashire_test_data/dupdec1.jdx",             "lancashire_dupdec1.jdx"),
    ("data/test/1HQuinine.jdx",                                    "quinine_1H_jcamplib.jdx"),
    ("data/test/brukdif.jdx",                                      "bruker_dif_jcamplib.jdx"),
]

UA = "Mozilla/5.0 AnyNMR-smoke-test (academic; +https://github.com/ynoda714/AnyNMR)"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

def _make_request(url: str, referer: str | None = None) -> urllib.request.Request:
    headers = {"User-Agent": UA}
    if referer:
        headers["Referer"] = referer
    return urllib.request.Request(url, headers=headers)


def _download(url: str, dest: Path, dry_run: bool = False,
              referer: str | None = None, retries: int = 3) -> bool:
    """Download *url* to *dest*.  Returns True on success."""
    if dry_run:
        print(f"  [dry-run] {url}")
        print(f"         -> {dest.relative_to(REPO_ROOT)}")
        return True

    dest.parent.mkdir(parents=True, exist_ok=True)

    for attempt in range(1, retries + 1):
        try:
            req = _make_request(url, referer)
            with urllib.request.urlopen(req, timeout=20) as r:
                data = r.read()
            # Basic sanity: JCAMP-DX starts with "##"
            text = data[:200].decode("latin-1", errors="replace")
            if not text.lstrip().startswith("##"):
                print(f"  WARN: response does not look like JCAMP-DX ({url[:60]})")
                return False
            dest.write_bytes(data)
            print(f"  OK  {dest.name}  ({len(data):,} bytes)")
            return True
        except urllib.error.HTTPError as e:
            print(f"  HTTP {e.code} on {url[:60]}")
            if e.code in (403, 404):
                return False  # no retry for permanent errors
        except Exception as e:
            print(f"  attempt {attempt}/{retries} failed: {e}")
            if attempt < retries:
                time.sleep(2 ** attempt)
    return False


def _is_jcampdx(path: Path) -> bool:
    """Quick check: file starts with '##' (JCAMP-DX signature)."""
    try:
        with open(path, "rb") as fh:
            return fh.read(10).lstrip().startswith(b"##")
    except OSError:
        return False


# ---------------------------------------------------------------------------
# SDBS download
# ---------------------------------------------------------------------------

def download_sdbs(dry_run: bool = False) -> dict:
    """Download SDBS JCAMP-DX files (minimum smoke-test set).

    Returns dict mapping local path -> success(bool).
    """
    SDBS_DIR.mkdir(parents=True, exist_ok=True)
    results = {}

    print(f"\n── SDBS download ({len(SDBS_TARGETS)} files) ──")
    print(f"   Output: {SDBS_DIR.relative_to(REPO_ROOT)}")
    print("   Delay:  5 s between requests (SDBS policy)\n")

    for i, (sdbsno, nucleus, label) in enumerate(SDBS_TARGETS):
        fname = f"sdbs_{sdbsno}_{label}.jdx"
        dest  = SDBS_DIR / fname

        if dest.exists() and _is_jcampdx(dest):
            print(f"  SKIP (exists) {fname}")
            results[str(dest)] = True
            continue

        url = SDBS_CGI_URL.format(sdbsno=sdbsno)
        ok  = _download(url, dest, dry_run=dry_run, referer=SDBS_REFERER)
        results[str(dest)] = ok

        if not ok and not dry_run:
            print(f"  NOTE: SDBS may require browser session or is temporarily unavailable.")
            print(f"        Manual fallback: visit https://sdbs.db.aist.go.jp/")
            print(f"        Search SDBS No. {sdbsno}, click 'Download JCAMP-DX',")
            print(f"        save as  {dest.relative_to(REPO_ROOT)}")

        if i < len(SDBS_TARGETS) - 1 and not dry_run:
            time.sleep(SDBS_DELAY_S)

    return results


# ---------------------------------------------------------------------------
# Reference NMR files (jcamp lib / Lancashire)
# ---------------------------------------------------------------------------

def download_ref(dry_run: bool = False) -> dict:
    """Download MIT-licensed reference JCAMP-DX NMR files from GitHub."""
    REF_DIR.mkdir(parents=True, exist_ok=True)
    results = {}

    print(f"\n── Reference NMR JCAMP-DX ({len(REF_NMR_FILES)} files) ──")
    print(f"   Source: nzhagen/jcamp (MIT License)")
    print(f"   Output: {REF_DIR.relative_to(REPO_ROOT)}\n")

    for remote, local in REF_NMR_FILES:
        dest = REF_DIR / local
        if dest.exists() and _is_jcampdx(dest):
            print(f"  SKIP (exists) {local}")
            results[str(dest)] = True
            continue

        url = JCAMP_REPO_RAW + remote
        ok  = _download(url, dest, dry_run=dry_run)
        results[str(dest)] = ok
        if not dry_run:
            time.sleep(0.5)  # polite delay

    return results


# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------

def _print_summary(sdbs_res: dict, ref_res: dict) -> None:
    all_res = {**sdbs_res, **ref_res}
    n_ok   = sum(all_res.values())
    n_fail = len(all_res) - n_ok
    print(f"\n── Summary: {n_ok} downloaded / {n_fail} failed / {len(all_res)} total ──")

    if n_fail:
        print("\nFailed files:")
        for path, ok in all_res.items():
            if not ok:
                rel = Path(path).relative_to(REPO_ROOT)
                print(f"  {rel}")
        print("\nFor SDBS failures: download manually (see script header for instructions).")
    else:
        print("All files ready for smoke tests.")


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------

def main() -> None:
    ap = argparse.ArgumentParser(
        description="Download JCAMP-DX NMR test data for AnyNMR smoke tests."
    )
    ap.add_argument("--sdbs",    action="store_true", help="Download SDBS files only")
    ap.add_argument("--ref",     action="store_true", help="Download reference files only")
    ap.add_argument("--dry-run", action="store_true", help="Show URLs, no download")
    args = ap.parse_args()

    do_sdbs = args.sdbs or (not args.sdbs and not args.ref)  # default: both
    do_ref  = args.ref  or (not args.sdbs and not args.ref)

    sdbs_res: dict = {}
    ref_res:  dict = {}

    if do_sdbs:
        sdbs_res = download_sdbs(dry_run=args.dry_run)
    if do_ref:
        ref_res = download_ref(dry_run=args.dry_run)

    _print_summary(sdbs_res, ref_res)


if __name__ == "__main__":
    main()
