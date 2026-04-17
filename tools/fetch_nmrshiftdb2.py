"""NMRShiftDB2 のバルクデータ (SD file) から JCAMP-DX スペクトルサンプルを取得する。

目的:
  - JDX-9: NMRShiftDB2 JCAMP-DX 方言追加検証
  - 500+ raw data あり spectra から代表的な JCAMP-DX ファイルを収集
  - 1H/13C/15N/19F/31P 等の多核種 JCAMP-DX バリエーション

使い方:
  python tools/fetch_nmrshiftdb2.py --scan                      # SD ファイル DL → rawdata 解析
  python tools/fetch_nmrshiftdb2.py --download --limit 20       # rawdata URL から JCAMP-DX DL
  python tools/fetch_nmrshiftdb2.py --scan --download --limit 20

SourceForge: https://sourceforge.net/projects/nmrshiftdb2/files/data/
REST API:    個別スペクトル JCAMP-DX エクスポート

改修履歴:
  2026-04-02: 新規作成 — Phase VI タスク A (JDX-9 NMRShiftDB2)
"""

import argparse
import csv
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime
from pathlib import Path

# Windows CP932 対策
if sys.stdout.encoding and sys.stdout.encoding.lower() not in ('utf-8', 'utf8'):
    import codecs
    sys.stdout = codecs.getwriter('utf-8')(sys.stdout.buffer, errors='replace')
if sys.stderr.encoding and sys.stderr.encoding.lower() not in ('utf-8', 'utf8'):
    import codecs
    sys.stderr = codecs.getwriter('utf-8')(sys.stderr.buffer, errors='replace')

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------
HEADERS = {
    "User-Agent": "Mozilla/5.0 NMR-collector/1.0 (research; contact: nmr-project)",
}

# NMRShiftDB2 individual spectrum JCAMP-DX export
# The web interface provides JCAMP-DX export per spectrum ID
NMRSHIFTDB_BASE = "https://nmrshiftdb.nmr.uni-koeln.de"
NMRSHIFTDB_JCAMP_URL = (
    f"{NMRSHIFTDB_BASE}/NmrshiftdbServlet"
    "?nmrshiftdbaction=exportSpectrumAsJcamp&spectrumId={spectrum_id}"
)

# SourceForge SD file (contains all spectra with metadata)
SF_SD_URL = "https://sourceforge.net/projects/nmrshiftdb2/files/data/nmrshiftdb2_3d.sd/download"

CANDIDATES_JSON = "data/list/nmrshiftdb2_candidates.json"
OUT_BASE = "data/external/nmrshiftdb2_jcampdx"


def fetch_raw(url, retries=3, delay=2.0, timeout_sec=120):
    """Fetch raw bytes."""
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers=HEADERS)
            with urllib.request.urlopen(req, timeout=timeout_sec) as resp:
                return resp.read()
        except (urllib.error.HTTPError, urllib.error.URLError, Exception) as e:
            print(f"  [WARN] Attempt {attempt+1}/{retries}: {e}")
            if attempt < retries - 1:
                time.sleep(delay * (attempt + 1))
    return None


def parse_sd_for_spectra(sd_path, limit=None):
    """Parse NMRShiftDB2 SD file to find spectra with raw data links."""
    print(f"  Parsing SD file: {sd_path}")
    
    candidates = []
    current_mol = {}
    in_data_block = False
    current_tag = None
    tag_value = ""
    mol_count = 0
    
    with open(sd_path, "r", encoding="utf-8", errors="replace") as f:
        for line in f:
            line_stripped = line.strip()
            
            if line_stripped == "$$$$":
                # End of molecule record
                mol_count += 1
                
                # Check if this molecule has rawdata
                rawdata = current_mol.get("rawdata", "")
                if rawdata:
                    spectrum_id = current_mol.get("spectrum_id", "")
                    nucleus = current_mol.get("nucleus", "unknown")
                    candidates.append({
                        "mol_number": current_mol.get("mol_number", ""),
                        "name": current_mol.get("name", ""),
                        "spectrum_id": spectrum_id,
                        "nucleus": nucleus,
                        "rawdata_url": rawdata,
                        "nmrshiftdb_id": current_mol.get("nmrshiftdb_id", ""),
                    })
                    
                    if limit and len(candidates) >= limit * 3:
                        # Collect more than needed for diversity
                        break
                
                current_mol = {}
                current_tag = None
                continue
            
            # Parse SD tags like > <TAG_NAME>
            tag_match = re.match(r'> <(.+?)>', line_stripped)
            if tag_match:
                current_tag = tag_match.group(1).lower()
                tag_value = ""
                continue
            
            if current_tag and line_stripped:
                tag_value = line_stripped
                if "rawdata" in current_tag:
                    current_mol["rawdata"] = tag_value
                elif "spectrum.id" in current_tag:
                    current_mol["spectrum_id"] = tag_value
                elif "spectrum.type" in current_tag or "nucleus" in current_tag:
                    current_mol["nucleus"] = tag_value
                elif "id" in current_tag and "nmrshiftdb" in current_tag:
                    current_mol["nmrshiftdb_id"] = tag_value
                elif current_tag == "name" or "molecule" in current_tag:
                    current_mol["name"] = tag_value
                current_tag = None
    
    print(f"  Parsed {mol_count} molecules, found {len(candidates)} with raw data")
    return candidates


def scan_via_api(limit=50):
    """Direct approach: scan known spectrum ID ranges for JCAMP-DX data."""
    print("=== NMRShiftDB2 JCAMP-DX Scan (Direct API) ===")
    
    # Try to fetch JCAMP-DX for a range of spectrum IDs
    # NMRShiftDB2 spectrum IDs are typically 8-digit numbers starting with 8xxxxxxx
    # Let's try some known patterns
    
    # First, try fetching a few known spectra to test the API
    test_ids = [80123983]  # From the FAIR page example
    
    candidates = []
    
    # Strategy: Try sequential spectrum IDs around known ones
    # Start from recent additions
    start_ids = list(range(80039000, 80040000, 10))  # Sample range
    if limit:
        start_ids = start_ids[:limit]
    
    print(f"  Probing {len(start_ids)} spectrum IDs...")
    
    for i, spec_id in enumerate(start_ids):
        if i % 10 == 0:
            print(f"\r  [{i+1}/{len(start_ids)}]", end="", flush=True)
        
        url = NMRSHIFTDB_JCAMP_URL.format(spectrum_id=spec_id)
        data = fetch_raw(url, retries=1, delay=0.5, timeout_sec=10)
        
        if data and len(data) > 100:
            data_str = data.decode("utf-8", errors="replace")
            
            # Check if it's actually JCAMP-DX
            if "##TITLE" in data_str or "##JCAMP" in data_str:
                # Extract metadata
                title_match = re.search(r'##TITLE=\s*(.*)', data_str)
                nucleus_match = re.search(r'##\.OBSERVE NUCLEUS=\s*(.*)', data_str)
                datatype_match = re.search(r'##DATA TYPE=\s*(.*)', data_str)
                
                candidates.append({
                    "spectrum_id": spec_id,
                    "title": title_match.group(1).strip() if title_match else "",
                    "nucleus": nucleus_match.group(1).strip() if nucleus_match else "",
                    "data_type": datatype_match.group(1).strip() if datatype_match else "",
                    "size": len(data),
                    "url": url,
                })
                print(f"\n  -> Found: ID={spec_id} nucleus={candidates[-1]['nucleus']} "
                      f"type={candidates[-1]['data_type']} ({len(data)} bytes)")
        
        time.sleep(0.3)  # Rate limiting
    
    print(f"\n\n  Found {len(candidates)} JCAMP-DX spectra")
    return candidates


def scan_sd_approach(args):
    """Download SD file and parse for raw data URLs.""" 
    print("=== NMRShiftDB2 Scan (SD file approach) ===")
    
    sd_path = os.path.join(OUT_BASE, "nmrshiftdb2_3d.sd")
    
    if not os.path.exists(sd_path):
        print(f"  SD file not found. Downloading from SourceForge...")
        print(f"  URL: {SF_SD_URL}")
        print(f"  This is ~78 MB, please wait...")
        
        os.makedirs(OUT_BASE, exist_ok=True)
        data = fetch_raw(SF_SD_URL, retries=3, delay=5.0, timeout_sec=600)
        
        if data is None:
            print(f"  [ERROR] Failed to download SD file")
            print(f"  Try manual download: {SF_SD_URL}")
            return []
        
        with open(sd_path, "wb") as f:
            f.write(data)
        print(f"  Downloaded: {sd_path} ({len(data):,} bytes)")
    else:
        print(f"  Using existing SD file: {sd_path}")
    
    # Parse SD file
    candidates = parse_sd_for_spectra(sd_path, limit=args.limit)
    
    # Save candidates
    os.makedirs(os.path.dirname(CANDIDATES_JSON), exist_ok=True)
    with open(CANDIDATES_JSON, "w", encoding="utf-8") as f:
        json.dump({
            "scan_date": datetime.now().isoformat(),
            "total_with_rawdata": len(candidates),
            "candidates": candidates,
        }, f, indent=2, ensure_ascii=False)
    print(f"  Saved: {CANDIDATES_JSON}")
    
    # Show summary by nucleus
    nucleus_counts = {}
    for c in candidates:
        nuc = c.get("nucleus", "unknown")
        nucleus_counts[nuc] = nucleus_counts.get(nuc, 0) + 1
    
    print(f"\n  === By nucleus ===")
    for nuc, cnt in sorted(nucleus_counts.items(), key=lambda x: -x[1]):
        print(f"    {nuc}: {cnt}")
    
    return candidates


def download_jcampdx(args):
    """Download JCAMP-DX files from raw data URLs or API."""
    if not os.path.exists(CANDIDATES_JSON):
        print(f"  [ERROR] No candidates. Run --scan first.")
        return
    
    with open(CANDIDATES_JSON, "r", encoding="utf-8") as f:
        data = json.load(f)
    
    candidates = data.get("candidates", [])
    if not candidates:
        print("  No candidates to download.")
        return
    
    # Select diverse samples
    limit = args.limit or 20
    
    # Group by nucleus and pick representatives
    by_nucleus = {}
    for c in candidates:
        nuc = c.get("nucleus", "unknown")
        if nuc not in by_nucleus:
            by_nucleus[nuc] = []
        by_nucleus[nuc].append(c)
    
    selected = []
    for nuc, items in by_nucleus.items():
        per_nuc = max(2, limit // len(by_nucleus))
        selected.extend(items[:per_nuc])
    
    selected = selected[:limit]
    print(f"=== Downloading {len(selected)} JCAMP-DX spectra ===")
    
    os.makedirs(OUT_BASE, exist_ok=True)
    downloaded = []
    
    for i, cand in enumerate(selected):
        url = cand.get("rawdata_url") or cand.get("url")
        if not url:
            # Try API export
            spec_id = cand.get("spectrum_id")
            if spec_id:
                url = NMRSHIFTDB_JCAMP_URL.format(spectrum_id=spec_id)
            else:
                continue
        
        nuc = cand.get("nucleus", "unknown").replace("/", "_")
        spec_id = cand.get("spectrum_id", f"unk_{i}")
        fname = f"nmrshiftdb2_{nuc}_{spec_id}.jdx"
        fpath = os.path.join(OUT_BASE, fname)
        
        if os.path.exists(fpath):
            print(f"  [{i+1}] {fname} — exists, skip")
            downloaded.append({"file": fname, "status": "exists"})
            continue
        
        if args.dry_run:
            print(f"  [{i+1}] {fname} — (dry run)")
            continue
        
        print(f"  [{i+1}] Fetching {fname}...")
        jdx_data = fetch_raw(url, retries=2, delay=1.0)
        
        if jdx_data and len(jdx_data) > 50:
            with open(fpath, "wb") as f:
                f.write(jdx_data)
            print(f"    -> {len(jdx_data):,} bytes")
            downloaded.append({
                "file": fname,
                "nucleus": cand.get("nucleus"),
                "size": len(jdx_data),
                "status": "ok",
            })
        else:
            print(f"    -> FAILED")
            downloaded.append({"file": fname, "status": "fail"})
        
        time.sleep(0.5)
    
    ok = sum(1 for d in downloaded if d["status"] == "ok")
    print(f"\n  Downloaded: {ok} / {len(selected)}")
    
    return downloaded


def main():
    parser = argparse.ArgumentParser(
        description="NMRShiftDB2 JCAMP-DX spectrum collector"
    )
    parser.add_argument("--scan", action="store_true", help="Scan for JCAMP-DX data")
    parser.add_argument("--download", action="store_true", help="Download JCAMP-DX files")
    parser.add_argument("--limit", type=int, default=20, help="Max spectra to process")
    parser.add_argument("--dry-run", action="store_true", help="Show actions without downloading")
    parser.add_argument("--method", choices=["sd", "api"], default="api",
                        help="Scan method: sd (bulk SD file) or api (direct API probe)")
    
    args = parser.parse_args()
    
    if not args.scan and not args.download:
        parser.print_help()
        return
    
    if args.scan:
        if args.method == "sd":
            scan_sd_approach(args)
        else:
            candidates = scan_via_api(args.limit)
            os.makedirs(os.path.dirname(CANDIDATES_JSON), exist_ok=True)
            with open(CANDIDATES_JSON, "w", encoding="utf-8") as f:
                json.dump({
                    "scan_date": datetime.now().isoformat(),
                    "candidates": candidates,
                }, f, indent=2, ensure_ascii=False)
            print(f"  Saved: {CANDIDATES_JSON}")
    
    if args.download:
        download_jcampdx(args)


if __name__ == "__main__":
    main()
