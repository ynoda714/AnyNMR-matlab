"""
Download IUPAC JCAMP-DX official test data.

Source:
  https://github.com/IUPAC/JCAMP-DX
  ZIP: https://raw.githubusercontent.com/IUPAC/JCAMP-DX/main/jcamp-dx.org_test_data.zip

Destination:
  data/external/iupac_jcampdx/
"""

import urllib.request
import urllib.error
import zipfile
import pathlib
import sys

IUPAC_ZIP_URL = (
    "https://raw.githubusercontent.com/IUPAC/JCAMP-DX/main/"
    "jcamp-dx.org_test_data.zip"
)

DEST_DIR = pathlib.Path(__file__).resolve().parent.parent / "data" / "external" / "iupac_jcampdx"

# Expected NMR files (subset of the archive relevant for smoke tests)
EXPECTED_NMR_FILES = [
    "BRUKAFFN.DX",
    "BRUKDIF.DX",
    "BRUKNTUP.DX",
    "BRUKPAC.DX",
    "BRUKSQZ.DX",
    "TEST32.DX",
    "TESTFID.DX",
    "TESTNTUP.DX",
    "TESTSPEC.DX",
]


def download(url: str, dest: pathlib.Path) -> None:
    print(f"Downloading {url} ...")
    try:
        urllib.request.urlretrieve(url, dest)
    except urllib.error.URLError as exc:
        print(f"ERROR: Download failed: {exc}", file=sys.stderr)
        sys.exit(1)
    size_kb = dest.stat().st_size / 1024
    print(f"  Saved {size_kb:.1f} KB -> {dest}")


def extract(zip_path: pathlib.Path, dest_dir: pathlib.Path) -> list[str]:
    extracted = []
    with zipfile.ZipFile(zip_path, "r") as zf:
        for member in zf.namelist():
            filename = pathlib.Path(member).name
            if not filename:          # skip directory entries
                continue
            target = dest_dir / filename
            target.write_bytes(zf.read(member))
            extracted.append(filename)
            print(f"  {filename}")
    return extracted


def main() -> None:
    DEST_DIR.mkdir(parents=True, exist_ok=True)

    zip_path = DEST_DIR / "_iupac_test_data.zip"
    download(IUPAC_ZIP_URL, zip_path)

    print(f"Extracting to {DEST_DIR} ...")
    extracted = extract(zip_path, DEST_DIR)
    zip_path.unlink()

    # Verify expected NMR files
    missing = [f for f in EXPECTED_NMR_FILES if f not in extracted]
    if missing:
        print(f"WARNING: Expected NMR files not found in archive: {missing}", file=sys.stderr)
    else:
        print(f"All {len(EXPECTED_NMR_FILES)} expected NMR files verified.")

    print(f"Done. {len(extracted)} files extracted to:\n  {DEST_DIR}")


if __name__ == "__main__":
    main()
