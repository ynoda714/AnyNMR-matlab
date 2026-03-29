#!/usr/bin/env python3
"""Download and extract TopSpin 4.x Bruker NMR data from Harvard Dataverse.

Sources confirmed to contain TopSpin 4.x acqus+fid:
  1. DVN/PTELHW (313_IQC90) — TopSpin 4.3.0, 1100.66 MHz 1H zg, TD=262144
  2. DVN/HXRZIY (359_DifHifsaQnmr) — TopSpin 4.2.0, 80.145 MHz 1H zgig, TD=16384

Extracts: acqus+fid pairs for each TopSpin 4.x experiment found.
Output: data/external/HV_<id>_topspin4/
"""
import json
import sys
import io
import urllib.request
import ssl
import zipfile
import tempfile
import os
import re
import csv

sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8", errors="replace")
sys.stderr = io.TextIOWrapper(sys.stderr.buffer, encoding="utf-8", errors="replace")

UA = "NMR-Analyzer-Research/0.1 (academic; topspin4-search)"
ctx = ssl.create_default_context()
BASE_OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "data", "external")

def _get_json(url):
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept": "application/json"})
    with urllib.request.urlopen(req, timeout=60, context=ctx) as resp:
        return json.loads(resp.read().decode())

def _download(url, filepath):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=300, context=ctx) as resp:
        with open(filepath, "wb") as f:
            total = 0
            while True:
                chunk = resp.read(65536)
                if not chunk:
                    break
                f.write(chunk)
                total += len(chunk)
    return total


def extract_topspin4_from_zip(zip_path, out_dir, dataset_label):
    """Extract all TopSpin 4.x acqus+fid pairs from a zip archive.
    
    Returns list of dicts: {exp_name, topspin_ver, bf1, nuc1, pulprog, td, out_path}
    """
    results = []
    with zipfile.ZipFile(zip_path, 'r') as zf:
        names = zf.namelist()
        acqus_files = [n for n in names if n.endswith("/acqus") or n == "acqus"]
        
        for acqus_path in acqus_files:
            content = zf.read(acqus_path).decode(errors="replace")
            ts_m = re.search(r"topspin\s*([\d.]+)", content, re.IGNORECASE)
            if not ts_m or not ts_m.group(1).startswith("4"):
                continue
            
            ts_ver = ts_m.group(1)
            # Parse key parameters
            bf_m = re.search(r"##\$BF1\s*=\s*([\d.]+)", content)
            td_m = re.search(r"##\$TD\s*=\s*(\d+)", content)
            nuc_m = re.search(r"##\$NUC1\s*=\s*<([^>]*)>", content)
            pp_m = re.search(r"##\$PULPROG\s*=\s*<([^>]*)>", content)
            sw_m = re.search(r"##\$SW_h\s*=\s*([\d.]+)", content)
            grpdly_m = re.search(r"##\$GRPDLY\s*=\s*([-\d.]+)", content)
            dtypa_m = re.search(r"##\$DTYPA\s*=\s*(\d+)", content)
            bytorda_m = re.search(r"##\$BYTORDA\s*=\s*(\d+)", content)
            
            bf1 = float(bf_m.group(1)) if bf_m else 0
            td = int(td_m.group(1)) if td_m else 0
            nuc1 = nuc_m.group(1) if nuc_m else "?"
            pulprog = pp_m.group(1) if pp_m else "?"
            sw_hz = float(sw_m.group(1)) if sw_m else 0
            grpdly = float(grpdly_m.group(1)) if grpdly_m else 0
            dtypa = int(dtypa_m.group(1)) if dtypa_m else 0
            bytorda = int(bytorda_m.group(1)) if bytorda_m else 0
            
            # Look for corresponding fid file
            acqus_dir = os.path.dirname(acqus_path) if "/" in acqus_path else ""
            fid_path = (acqus_dir + "/fid") if acqus_dir else "fid"
            
            if fid_path not in names:
                print(f"  [SKIP] TopSpin {ts_ver} acqus at {acqus_path} — no fid file")
                # Also check for ser (2D)
                ser_path = (acqus_dir + "/ser") if acqus_dir else "ser"
                if ser_path in names:
                    print(f"    (ser file found — 2D experiment, skipping)")
                continue
            
            # We only want 1D 1H for primary coverage
            # But also extract 13C if TopSpin 4.x
            
            # Create output directory
            # Clean experiment name from zip path
            exp_parts = acqus_dir.replace("\\", "/").split("/")
            exp_name = "_".join(p for p in exp_parts if p)
            if not exp_name:
                exp_name = "exp"
            
            exp_out = os.path.join(out_dir, exp_name)
            os.makedirs(exp_out, exist_ok=True)
            
            # Extract acqus
            with open(os.path.join(exp_out, "acqus"), "wb") as f:
                f.write(zf.read(acqus_path))
            
            # Extract fid
            with open(os.path.join(exp_out, "fid"), "wb") as f:
                f.write(zf.read(fid_path))
            
            fid_size = zf.getinfo(fid_path).file_size
            
            print(f"  EXTRACTED: {exp_name}")
            print(f"    TopSpin={ts_ver}, BF1={bf1:.2f}MHz, NUC1={nuc1}, PULPROG={pulprog}")
            print(f"    TD={td}, SW_h={sw_hz:.1f}Hz, GRPDLY={grpdly}, DTYPA={dtypa}, BYTORDA={bytorda}")
            print(f"    fid size: {fid_size} bytes")
            print(f"    -> {exp_out}")
            
            results.append({
                "exp_name": exp_name,
                "topspin_ver": ts_ver,
                "bf1": bf1,
                "nuc1": nuc1,
                "pulprog": pulprog,
                "td": td,
                "sw_hz": sw_hz,
                "grpdly": grpdly,
                "fid_size": fid_size,
                "out_path": exp_out,
                "dataset_label": dataset_label,
            })
    
    return results


# =====================================================================
# Main
# =====================================================================
targets = [
    {
        "doi": "doi:10.7910/DVN/PTELHW",
        "label": "HV_PTELHW_topspin4",
        "desc": "313_IQC90 — qNMR data with TopSpin 4.3.0 (1100 MHz)",
    },
    {
        "doi": "doi:10.7910/DVN/HXRZIY",
        "label": "HV_HXRZIY_topspin4",
        "desc": "359_DifHifsaQnmr — qNMR data with TopSpin 4.2.0 (80 MHz)",
    },
]

all_extracted = []

for target in targets:
    print("=" * 60)
    print(f"Dataset: {target['desc']}")
    print(f"DOI: {target['doi']}")
    print("=" * 60)
    
    out_dir = os.path.join(BASE_OUT, target["label"])
    os.makedirs(out_dir, exist_ok=True)
    
    # Get file list
    url = f"https://dataverse.harvard.edu/api/datasets/:persistentId/?persistentId={target['doi']}"
    ds = _get_json(url)
    files = ds.get("data", {}).get("latestVersion", {}).get("files", [])
    
    # Download each zip that might contain NMR data 
    for f in files:
        df = f.get("dataFile", {})
        fname = df.get("filename", "")
        fid = df.get("id", "")
        size = df.get("filesize", 0)
        
        if not fname.endswith(".zip"):
            continue
        # Only NMR-related zips
        if not any(k in fname.upper() for k in ["NMR", "RAW"]):
            continue
        if size > 500 * 1024 * 1024:
            print(f"\n  [SKIP] {fname} ({size/1024/1024:.0f}MB) — too large")
            continue
        
        print(f"\n  Downloading: {fname} ({size/1024/1024:.1f} MB)")
        
        with tempfile.NamedTemporaryFile(suffix=".zip", delete=False) as tmp:
            tmp_path = tmp.name
        
        try:
            _download(f"https://dataverse.harvard.edu/api/access/datafile/{fid}", tmp_path)
            results = extract_topspin4_from_zip(tmp_path, out_dir, target["label"])
            all_extracted.extend(results)
        except Exception as e:
            print(f"  [ERR] {e}")
        finally:
            try:
                os.unlink(tmp_path)
            except:
                pass


# =====================================================================
# Summary
# =====================================================================
print("\n" + "=" * 60)
print("EXTRACTION SUMMARY")
print("=" * 60)
print(f"Total TopSpin 4.x experiments extracted: {len(all_extracted)}")
for r in all_extracted:
    print(f"  {r['dataset_label']}/{r['exp_name']}: TS{r['topspin_ver']} {r['bf1']:.0f}MHz {r['nuc1']} {r['pulprog']} TD={r['td']}")

# TopSpin 4.x 1H summary
ts4_1h = [r for r in all_extracted if r["nuc1"] == "1H"]
ts4_13c = [r for r in all_extracted if r["nuc1"] == "13C"]
print(f"\n  1H experiments: {len(ts4_1h)}")
print(f"  13C experiments: {len(ts4_13c)}")
print(f"  Other: {len(all_extracted) - len(ts4_1h) - len(ts4_13c)}")

# Save metadata
meta_path = os.path.join(BASE_OUT, "topspin4_extracted.json")
with open(meta_path, "w", encoding="utf-8") as f:
    json.dump(all_extracted, f, indent=2, ensure_ascii=False)
print(f"\nMetadata saved: {meta_path}")
