"""BMRB macromolecule entries から time-domain (raw FID) データをスキャン・取得する。

目的:
  - NUC-3: 15N raw FID データ取得 (パーサー検証用)
  - BMRB macromolecule 433 entries の time-domain データをプローブ
  - Bruker fid+acqus 形式で 15N 実験データを特定・ダウンロード

使い方:
  python tools/fetch_bmrb_timedomain.py --scan                  # 全 time-domain entry の FTP 構造をスキャン
  python tools/fetch_bmrb_timedomain.py --scan --limit 20       # 上位 20 エントリのみ
  python tools/fetch_bmrb_timedomain.py --scan --nucleus 15N    # 15N を含む entry のみ
  python tools/fetch_bmrb_timedomain.py --download              # candidates.json から DL
  python tools/fetch_bmrb_timedomain.py --download --limit 5    # 最大 5 件 DL
  python tools/fetch_bmrb_timedomain.py --scan --download       # スキャン → DL 一括

BMRB FTP: https://bmrb.io/ftp/pub/bmrb/entry_directories/bmrXXXXX/
Time-domain list: https://bmrb.io/data_library/timedomain.shtml
API: https://api.bmrb.io/v2/

改修履歴:
  2026-04-02: 新規作成 — Phase VI タスク B (NUC-3 15N data)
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
import tarfile
import zipfile
import io
import shutil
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
    "Accept": "application/json",
    "User-Agent": "Mozilla/5.0 NMR-collector/1.0 (research; contact: nmr-project)",
}

BMRB_API = "https://api.bmrb.io/v2"
BMRB_FTP = "https://bmrb.io/ftp/pub/bmrb/entry_directories"
CANDIDATES_JSON = "data/list/bmrb_timedomain_candidates.json"
REGISTRY_CSV = "data/list/dataset_registry.csv"
OUT_BASE = "data/external"

# Known time-domain entry IDs (from timedomain.shtml)
# These are macromolecule entries (bmr prefix) with raw FID data
TIMEDOMAIN_ENTRIES = [
    4678, 5106, 5166, 5307, 5329, 5335, 5589, 5596, 5597, 5656,
    5691, 5842, 5843, 5844, 5845, 5859, 6011, 6052, 6128, 6138,
    6173, 6176, 6209, 6240, 6318, 6337, 6338, 6339, 6340, 6341,
    6344, 6396, 6432, 6443, 6448, 6464, 6505, 6514, 6515, 6546,
    6585, 6682, 6782, 6860, 6866, 6926, 6957, 6980, 7007, 7084,
    7170, 7175, 7191, 7192, 10336, 11017, 11556, 15063, 15088, 15089,
    15100, 15139, 15167, 15203, 15217, 15258, 15264, 15265, 15281,
    15317, 15335, 15338, 15339, 15341, 15350, 15386, 15417, 15430,
    15456, 15462, 15476, 15482, 15491, 15528, 15542, 15568, 15573,
    15593, 15603, 15610, 15652, 15683, 15720, 15750, 15819, 15821,
    15822, 15825, 15829, 15833, 15837, 15844, 15846, 15849, 15902,
    15999, 16051, 16064, 16072, 16084, 16091, 16093, 16096, 16097,
    16099, 16100, 16101, 16102, 16113, 16186, 16214, 16216, 16238,
    16250, 16251, 16255, 16267, 16272, 16283, 16298, 16313, 16336,
    16338, 16348, 16349, 16355, 16364, 16368, 16373, 16376, 16377,
    16384, 16385, 16387, 16476, 16486, 16498, 16556, 16561, 16562,
    16569, 16572, 16640, 16647, 16648, 16686, 16688, 16691, 16782,
    16790, 16806, 16833, 16860, 16942, 16998, 17008, 17020, 17030,
    17031, 17092, 17169, 17175, 17176, 17191, 17192, 17207, 17242,
    17263, 17323, 17359, 17370, 17389, 17390, 17429, 17484, 17508,
    17524, 17530, 17611, 17613, 17670, 17683, 17736, 17754, 17809,
    17965, 17971, 18032, 18112, 18145, 18154, 18156, 18158, 18161,
    18180, 18215, 18263, 18337, 18352, 18372, 18380, 18465, 18468,
    18469, 18487, 18489, 18496, 18511, 18561, 18563, 18662, 18698,
    18976, 18989, 19068, 19165, 19213, 19214, 19288, 19328, 19329,
    19331, 19376, 19749, 20014, 25061, 25067, 25850, 25868, 26334,
    27037, 27038, 27271, 27493, 30312, 30722, 31122, 34717, 50141,
    50207, 50208, 50262, 50405, 50412, 50424, 50532, 50533, 50534,
    50535, 50536, 50568, 50569, 50633, 50634, 50635, 50636, 50653,
    50654, 50657, 50658, 50659, 50660, 50661, 50662, 50663, 50664,
    50665, 50666, 50667, 50668, 50670, 50671, 50672, 50673, 50696,
    50922, 50923, 50924, 50925, 50926, 50927, 50928, 50929, 50930,
    50931, 50932, 50933, 51094, 51129, 51130, 51133, 51134, 51139,
    51145, 51146, 51161, 51259, 51299, 51324, 51348, 51349, 51350,
    51351, 51356, 51358, 51438, 51448, 51478, 51515, 51534, 51540,
    51598, 51610, 51612, 51619, 51637, 51648, 51653, 51656, 51717,
    51723, 51756, 51758, 51780, 51782, 51804, 51805, 51806, 51807,
    51879, 51978, 51979, 52005, 52008, 52026, 52057, 52064, 52228,
    52235, 52237, 52243, 52278, 52279, 52285, 52366, 52367, 52368,
    52475, 52533, 52542, 52544, 52545, 52581, 52653, 52669, 52735,
    52755, 52756, 52761, 52765, 52773, 52774, 52775, 52776, 52780,
    52781, 52782, 52783, 52784, 52797, 52798, 52799, 52800, 52802,
    52803, 52804, 52805, 52806, 52807, 52808, 52809, 52810, 52811,
    52889, 52913, 52955, 52957, 52958, 53017, 53020, 53021, 53026,
    53027, 53028, 53029, 53030, 53031, 53032, 53033, 53034, 53035,
    53036, 53082, 53129, 53193, 53194, 53234, 53248, 53263, 53264,
    53316, 53355, 53356, 53357, 53371, 53374, 53388, 53402, 53420,
    53421, 53423, 53464, 53465,
]


def api_get(url, retries=3, delay=1.0):
    """GET + retry + rate limit."""
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers=HEADERS)
            with urllib.request.urlopen(req, timeout=30) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except (urllib.error.HTTPError, urllib.error.URLError, Exception) as e:
            if attempt < retries - 1:
                time.sleep(delay * (attempt + 1))
            else:
                print(f"  [WARN] API failed: {url} -> {e}")
                return None


def fetch_raw(url, retries=3, delay=1.0):
    """Fetch raw bytes."""
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers=HEADERS)
            with urllib.request.urlopen(req, timeout=60) as resp:
                return resp.read()
        except (urllib.error.HTTPError, urllib.error.URLError, Exception) as e:
            if attempt < retries - 1:
                time.sleep(delay * (attempt + 1))
            else:
                return None


def probe_entry_ftp(entry_id):
    """Probe an entry's timedomain_data/ directory for NMR experiment files."""
    bmr_id = f"bmr{entry_id}"
    ftp_url = f"{BMRB_FTP}/{bmr_id}/"
    
    # BMRB stores time-domain data in timedomain_data/ subdirectory
    td_url = f"{ftp_url}timedomain_data/"
    html = fetch_raw(td_url)
    if html is None:
        return None
    
    html_str = html.decode("utf-8", errors="replace")
    
    # Parse directory listing for:
    # - .tgz / .tar.gz archives (Bruker experiments)
    # - .tar archives
    # - .fid/ directories (Varian experiments)
    archives = re.findall(r'href="([^"]+\.(?:tgz|tar\.gz|tar))"', html_str)
    varian_dirs = re.findall(r'href="([^"]+\.fid)/"', html_str)
    
    # Parse file sizes from the listing
    file_info = []
    for arch in archives:
        # Try to extract size from HTML (Apache directory listing format)
        size_match = re.search(
            re.escape(arch) + r'.*?(\d+(?:\.\d+)?[KMG]?)\s*$',
            html_str, re.MULTILINE
        )
        size_str = size_match.group(1) if size_match else "?"
        
        # Detect experiment type from filename
        name_lower = arch.lower()
        exp_type = "unknown"
        nucleus_hint = "unknown"
        
        if "nhsqc" in name_lower or "nsqc" in name_lower or "15n" in name_lower:
            exp_type = "15N-HSQC"
            nucleus_hint = "15N"
        elif "hnco" in name_lower:
            exp_type = "HNCO"
            nucleus_hint = "15N"
        elif "hncacb" in name_lower or "hnca" in name_lower:
            exp_type = "HNCACB"
            nucleus_hint = "15N"
        elif "cbcanh" in name_lower or "cbcaconh" in name_lower:
            exp_type = "CBCA(CO)NH"
            nucleus_hint = "15N"
        elif "noesy15n" in name_lower or "noesy_15n" in name_lower:
            exp_type = "15N-NOESY"
            nucleus_hint = "15N"
        elif "chsqc" in name_lower or "csqc" in name_lower:
            exp_type = "13C-HSQC"
            nucleus_hint = "13C"
        elif "cosy" in name_lower:
            exp_type = "COSY"
            nucleus_hint = "1H"
        elif "tocsy" in name_lower:
            exp_type = "TOCSY"
            nucleus_hint = "1H"
        elif "noesy" in name_lower:
            exp_type = "NOESY"
            nucleus_hint = "1H"
        
        file_info.append({
            "filename": arch,
            "size_str": size_str,
            "exp_type": exp_type,
            "nucleus_hint": nucleus_hint,
            "url": f"{td_url}{arch}",
        })
    
    for vdir in varian_dirs:
        file_info.append({
            "filename": vdir + "/",
            "size_str": "dir",
            "exp_type": "Varian",
            "nucleus_hint": "unknown",
            "url": f"{td_url}{vdir}/",
            "is_varian_dir": True,
        })
    
    return {
        "entry_id": entry_id,
        "bmr_id": bmr_id,
        "td_url": td_url,
        "files": file_info,
    }


def probe_experiment(entry_id, exp_dir):
    """Probe a specific experiment directory for acqus/fid and identify nucleus."""
    bmr_id = f"bmr{entry_id}"
    exp_url = f"{BMRB_FTP}/{bmr_id}/nmr/{exp_dir}/"
    
    html = fetch_raw(exp_url)
    if html is None:
        return None
    
    html_str = html.decode("utf-8", errors="replace")
    
    # Check for Bruker-style files
    has_acqus = "acqus" in html_str
    has_fid = "fid" in html_str or "ser" in html_str
    has_acqu2s = "acqu2s" in html_str
    has_ser = "ser" in html_str
    
    # Check for Varian-style files
    has_procpar = "procpar" in html_str
    
    result = {
        "exp_dir": exp_dir,
        "exp_url": exp_url,
        "has_acqus": has_acqus,
        "has_fid": has_fid,
        "has_ser": has_ser,
        "has_acqu2s": has_acqu2s,
        "has_procpar": has_procpar,
        "vendor": "unknown",
        "nucleus": "unknown",
        "pulprog": "unknown",
        "dim": 1,
    }
    
    if has_acqus:
        result["vendor"] = "Bruker"
        # Try to read acqus to get nucleus/pulprog
        acqus_data = fetch_raw(f"{exp_url}acqus")
        if acqus_data:
            acqus_str = acqus_data.decode("utf-8", errors="replace")
            # Parse nucleus
            nuc1_match = re.search(r'##\$NUC1=\s*<([^>]+)>', acqus_str)
            if nuc1_match:
                result["nucleus"] = nuc1_match.group(1)
            # Parse pulprog
            pp_match = re.search(r'##\$PULPROG=\s*<([^>]+)>', acqus_str)
            if pp_match:
                result["pulprog"] = pp_match.group(1)
            # Parse BF1
            bf_match = re.search(r'##\$BF1=\s*([\d.]+)', acqus_str)
            if bf_match:
                result["bf1"] = float(bf_match.group(1))
            # Parse TD
            td_match = re.search(r'##\$TD=\s*(\d+)', acqus_str)
            if td_match:
                result["td"] = int(td_match.group(1))
            # Parse SW_h
            sw_match = re.search(r'##\$SW_h=\s*([\d.]+)', acqus_str)
            if sw_match:
                result["sw_hz"] = float(sw_match.group(1))
            # Parse TopSpin version
            ts_match = re.search(r'##\$ORIGIN=\s*(.*)', acqus_str)
            if ts_match:
                result["origin"] = ts_match.group(1).strip()
        
        if has_acqu2s or has_ser:
            result["dim"] = 2
    
    elif has_procpar:
        result["vendor"] = "Varian"
        # Read procpar for nucleus
        procpar_data = fetch_raw(f"{exp_url}procpar")
        if procpar_data:
            procpar_str = procpar_data.decode("utf-8", errors="replace")
            tn_match = re.search(r'^tn \d+ \d+\n"([^"]+)"', procpar_str, re.MULTILINE)
            if tn_match:
                result["nucleus"] = tn_match.group(1)
    
    return result


def scan_entries(args):
    """Scan BMRB time-domain entries for 15N (or specified nucleus) FID data."""
    entries = TIMEDOMAIN_ENTRIES
    if args.recent:
        entries = [e for e in entries if e >= 50000]
    if args.limit:
        entries = entries[:args.limit]
    target_nucleus = args.nucleus.upper() if args.nucleus else None
    
    print(f"=== BMRB Time-Domain Scan ===")
    print(f"  Entries to scan: {len(entries)}")
    if target_nucleus:
        print(f"  Target nucleus: {target_nucleus}")
    print()
    
    candidates = []
    stats = {"total": 0, "with_td": 0, "target_hits": 0, "total_files": 0}
    
    for i, entry_id in enumerate(entries):
        stats["total"] += 1
        pct = (i + 1) / len(entries) * 100
        print(f"\r  [{i+1}/{len(entries)}] ({pct:.0f}%) bmr{entry_id}        ", end="", flush=True)
        
        info = probe_entry_ftp(entry_id)
        if info is None or not info["files"]:
            time.sleep(0.5)
            continue
        
        stats["with_td"] += 1
        stats["total_files"] += len(info["files"])
        
        # Filter files by target nucleus
        matching = []
        for finfo in info["files"]:
            if target_nucleus:
                if target_nucleus in finfo["nucleus_hint"].upper():
                    matching.append(finfo)
                    stats["target_hits"] += 1
            else:
                matching.append(finfo)
        
        if matching:
            candidates.append({
                "entry_id": entry_id,
                "bmr_id": info["bmr_id"],
                "td_url": info["td_url"],
                "total_files": len(info["files"]),
                "matching_files": matching,
            })
        
        time.sleep(0.8)  # Rate limiting between entries
    
    print(f"\n\n=== Scan Results ===")
    print(f"  Total scanned:     {stats['total']}")
    print(f"  With timedomain:   {stats['with_td']}")
    print(f"  Total files found: {stats['total_files']}")
    if target_nucleus:
        print(f"  {target_nucleus} hits:       {stats['target_hits']}")
    print(f"  Candidate entries: {len(candidates)}")
    
    # Save candidates
    os.makedirs(os.path.dirname(CANDIDATES_JSON), exist_ok=True)
    with open(CANDIDATES_JSON, "w", encoding="utf-8") as f:
        json.dump({
            "scan_date": datetime.now().isoformat(),
            "target_nucleus": target_nucleus,
            "stats": stats,
            "candidates": candidates,
        }, f, indent=2, ensure_ascii=False)
    print(f"\n  Saved: {CANDIDATES_JSON}")
    
    # Print summary table
    if candidates:
        print(f"\n  === Matching Files ===")
        print(f"  {'Entry':>10}  {'Filename':<50}  {'Exp Type':<15}  {'Nucleus':<8}")
        print(f"  {'-'*10}  {'-'*50}  {'-'*15}  {'-'*8}")
        for c in candidates:
            for finfo in c["matching_files"]:
                fname = finfo["filename"][:50]
                print(f"  {c['bmr_id']:>10}  {fname:<50}  {finfo['exp_type']:<15}  "
                      f"{finfo['nucleus_hint']:<8}")
    
    return candidates


def download_candidates(args):
    """Download candidate entries from BMRB FTP (tgz/tar archives or .fid dirs)."""
    if not os.path.exists(CANDIDATES_JSON):
        print(f"  [ERROR] No candidates file: {CANDIDATES_JSON}")
        print(f"  Run --scan first.")
        return
    
    with open(CANDIDATES_JSON, "r", encoding="utf-8") as f:
        data = json.load(f)
    
    candidates = data.get("candidates", [])
    if not candidates:
        print("  No candidates to download.")
        return
    
    limit = args.limit or len(candidates)
    candidates = candidates[:limit]
    
    # Flatten to individual files, optionally limit total files
    all_files = []
    for cand in candidates:
        for finfo in cand["matching_files"]:
            all_files.append({
                "entry_id": cand["entry_id"],
                "bmr_id": cand["bmr_id"],
                "td_url": cand["td_url"],
                **finfo,
            })
    
    # Optional: limit by file size (skip huge archives > 20MB by default)
    MAX_SIZE_MB = 20
    
    print(f"=== Download {len(all_files)} files from {len(candidates)} entries ===")
    
    downloaded = []
    for fi, fobj in enumerate(all_files):
        bmr_id = fobj["bmr_id"]
        fname = fobj["filename"]
        url = fobj["url"]
        
        # Determine output directory
        base_name = re.sub(r'\.(tgz|tar\.gz|tar|gz|zip)$', '', fname, flags=re.IGNORECASE)
        out_dir = os.path.join(OUT_BASE, f"bmrb_td_{bmr_id}", base_name)
        
        if os.path.exists(out_dir) and os.listdir(out_dir):
            print(f"  [{fi+1}/{len(all_files)}] {bmr_id}/{fname} — already exists, skip")
            downloaded.append({
                "bmr_id": bmr_id,
                "filename": fname,
                "out_dir": out_dir,
                "status": "exists",
            })
            continue
        
        if args.dry_run:
            print(f"  [{fi+1}/{len(all_files)}] {bmr_id}/{fname} — "
                  f"{fobj['exp_type']} {fobj['nucleus_hint']} (dry run)")
            continue
        
        print(f"  [{fi+1}/{len(all_files)}] Downloading {bmr_id}/{fname} "
              f"({fobj['exp_type']} {fobj['nucleus_hint']})...")
        
        # Download the file
        raw = fetch_raw(url)
        if raw is None:
            print(f"    -> FAILED to download")
            downloaded.append({
                "bmr_id": bmr_id,
                "filename": fname,
                "out_dir": out_dir,
                "status": "download_failed",
            })
            time.sleep(1)
            continue
        
        size_mb = len(raw) / (1024 * 1024)
        print(f"    -> Downloaded {len(raw):,} bytes ({size_mb:.1f} MB)")
        
        if size_mb > MAX_SIZE_MB:
            print(f"    -> Skipping extraction (>{MAX_SIZE_MB} MB). Saving raw archive.")
            os.makedirs(out_dir, exist_ok=True)
            with open(os.path.join(out_dir, fname), "wb") as fp:
                fp.write(raw)
            downloaded.append({
                "bmr_id": bmr_id,
                "filename": fname,
                "out_dir": out_dir,
                "status": "archive_only",
                "size_mb": round(size_mb, 1),
            })
            time.sleep(1)
            continue
        
        # Extract archive
        os.makedirs(out_dir, exist_ok=True)
        status = "ok"
        
        try:
            if fname.endswith(('.tgz', '.tar.gz')):
                with tarfile.open(fileobj=io.BytesIO(raw), mode='r:gz') as tf:
                    # Security: check for path traversal
                    for member in tf.getmembers():
                        if member.name.startswith('/') or '..' in member.name:
                            print(f"    -> UNSAFE path in archive: {member.name}, skipping")
                            status = "unsafe_path"
                            break
                    else:
                        tf.extractall(path=out_dir)
                        n_files = len(tf.getmembers())
                        print(f"    -> Extracted {n_files} files to {out_dir}")
                        
            elif fname.endswith('.tar'):
                with tarfile.open(fileobj=io.BytesIO(raw), mode='r:') as tf:
                    for member in tf.getmembers():
                        if member.name.startswith('/') or '..' in member.name:
                            print(f"    -> UNSAFE path in archive: {member.name}, skipping")
                            status = "unsafe_path"
                            break
                    else:
                        tf.extractall(path=out_dir)
                        n_files = len(tf.getmembers())
                        print(f"    -> Extracted {n_files} files to {out_dir}")
            
            elif fname.endswith('.zip'):
                with zipfile.ZipFile(io.BytesIO(raw)) as zf:
                    for info in zf.infolist():
                        if info.filename.startswith('/') or '..' in info.filename:
                            print(f"    -> UNSAFE path in archive: {info.filename}, skipping")
                            status = "unsafe_path"
                            break
                    else:
                        zf.extractall(path=out_dir)
                        n_files = len(zf.infolist())
                        print(f"    -> Extracted {n_files} files to {out_dir}")
            
            else:
                # Plain file (e.g. .fid directory listing — unlikely in BMRB)
                with open(os.path.join(out_dir, fname), "wb") as fp:
                    fp.write(raw)
                print(f"    -> Saved as plain file")
                
        except Exception as e:
            print(f"    -> Extraction error: {e}")
            status = "extract_failed"
        
        downloaded.append({
            "bmr_id": bmr_id,
            "filename": fname,
            "out_dir": out_dir,
            "exp_type": fobj["exp_type"],
            "nucleus_hint": fobj["nucleus_hint"],
            "size_mb": round(size_mb, 1),
            "status": status,
        })
        
        time.sleep(1)
    
    # Print summary
    print(f"\n=== Download Summary ===")
    ok = sum(1 for d in downloaded if d["status"] == "ok")
    exist = sum(1 for d in downloaded if d["status"] == "exists")
    fail = sum(1 for d in downloaded if d["status"] in ("download_failed", "extract_failed"))
    skip = sum(1 for d in downloaded if d["status"] == "archive_only")
    print(f"  OK: {ok}  Already: {exist}  Archive-only: {skip}  Failed: {fail}")
    
    # Save download log
    log_path = CANDIDATES_JSON.replace(".json", "_downloaded.json")
    with open(log_path, "w", encoding="utf-8") as f:
        json.dump({
            "download_date": datetime.now().isoformat(),
            "downloaded": downloaded,
        }, f, indent=2, ensure_ascii=False)
    print(f"  Log: {log_path}")
    
    return downloaded


def main():
    parser = argparse.ArgumentParser(
        description="BMRB macromolecule time-domain NMR data scanner/downloader"
    )
    parser.add_argument("--scan", action="store_true", help="Scan time-domain entries")
    parser.add_argument("--download", action="store_true", help="Download candidates")
    parser.add_argument("--limit", type=int, default=None, help="Max entries to process")
    parser.add_argument("--nucleus", type=str, default=None, help="Target nucleus (e.g., 15N, 13C)")
    parser.add_argument("--dry-run", action="store_true", help="Show actions without downloading")
    parser.add_argument("--recent", action="store_true", help="Only scan entries >= 50000")
    
    args = parser.parse_args()
    
    if not args.scan and not args.download:
        parser.print_help()
        return
    
    if args.scan:
        scan_entries(args)
    
    if args.download:
        download_candidates(args)


if __name__ == "__main__":
    main()
