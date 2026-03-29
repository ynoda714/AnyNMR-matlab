"""Metabolomics Workbench で 1D NMR スタディを検索・ダウンロードするスクリプト。

目的:
  - Varian/Agilent 13C 1D (G1: Varian 13C 1D ギャップ解消)
  - Varian DD2/Agilent 1D (G2: Varian DD2/Agilent ギャップ解消)
  - Bruker TopSpin 4.x 13C 1D (G4: Bruker TS4.x 13C ギャップ解消)
  - Bruker 1H 1D (補完)

使い方:
  python tools/fetch_workbench_1d.py --scan                  # 全 NMR スタディをスキャン
  python tools/fetch_workbench_1d.py --scan --vendor varian  # Varian のみスキャン
  python tools/fetch_workbench_1d.py --scan --nucleus 13C    # 13C のみスキャン
  python tools/fetch_workbench_1d.py --scan --dry-run        # 候補表示のみ (ダウンロードなし)
  python tools/fetch_workbench_1d.py --download              # candidates.json を元にダウンロード
  python tools/fetch_workbench_1d.py --download --register   # ダウンロード + レジストリ登録
  python tools/fetch_workbench_1d.py --scan --download --register  # 一括実行

API:
  https://www.metabolomicsworkbench.org/rest/study/study_title/NMR/summary
  https://www.metabolomicsworkbench.org/rest/study/study_id/{id}/analysis
  https://www.metabolomicsworkbench.org/studydownload/{study_id}.zip
"""

import argparse
import csv
import json
import os
import re
import sys
import time
import urllib.request
import urllib.error
import zipfile
import io
from datetime import datetime

# -------------------------------------------------------------------------
# 定数
# -------------------------------------------------------------------------
HEADERS = {"User-Agent": "Mozilla/5.0 NMR-collector"}
REST_BASE = "https://www.metabolomicsworkbench.org/rest"
DL_BASE = "https://www.metabolomicsworkbench.org/studydownload"
OUT_DIR = "data/external"
SCAN_RESULT = "data/list/workbench_1d_candidates.json"
REGISTRY_CSV = "data/list/dataset_registry.csv"

# 実験タイプ判定: 1D に分類するキーワード (小文字比較)
KEYWORDS_1D = [
    "1d", "1h nmr", "proton nmr", "carbon-13", "13c nmr", "noesy1d",
    "noesypr1d", "zg", "presat", "jres", "dept", "1h-1d", "13c-1d",
    "hnoesy", "1d-cosy",
]
# 明確に 2D と分類するキーワード — SKIP
KEYWORDS_2D = [
    "cosy", "hsqc", "hmbc", "tocsy", "noesy2d", "2d", "heteronuclear",
    "1h-1h", "1h-13c", "hsqc-tocsy", "hmbcgpndqf",
]

# ベンダー判定 regex
VENDOR_RE = {
    # \bvarian\b で 'ovarian' 等の誤検知を防止
    "varian":  re.compile(r"\bvarian\b|\binova\b|\bmercury\b|\bvnmrs\b|\bagilent\b|\bdd2\b|\bvnmr\b", re.IGNORECASE),
    "bruker":  re.compile(r"\bbruker\b|avance|ascend|\bneo\b|\bdrx\b|\bdpx\b|\bamx\b", re.IGNORECASE),
    "jeol":    re.compile(r"\bjeol\b|\becz\b|\beca\b|\bdelta\b", re.IGNORECASE),
}

# 核種判定 regex
NUCLEUS_RE = {
    "1H":  re.compile(r"\b1h\b|proton|hydrogen.?1", re.IGNORECASE),
    "13C": re.compile(r"\b13c\b|carbon.?13|13.?carbon", re.IGNORECASE),
    "31P": re.compile(r"\b31p\b|phosphorus.?31", re.IGNORECASE),
    "19F": re.compile(r"\b19f\b|fluorine.?19", re.IGNORECASE),
}

# ギャップ優先度マッピング (vendor + nucleus → priority)
GAP_PRIORITY = {
    ("varian", "13C"): "G1-HIGH",
    ("varian", ""):    "G2-HIGH",  # vendor=varian, nucleus 不明
    ("bruker", "13C"): "G4-MED",
    ("bruker", "1H"):  "supplement",
    ("jeol",   "1H"):  "supplement",
}


# ZIP 内ファイル名パターンでベンダーを判定
_ZIP_VENDOR_PATTERNS = {
    "varian": re.compile(r"procpar|^fid$", re.IGNORECASE),
    "bruker": re.compile(r"\bacqus\b|\bfid\b.*\bbruker|fid$", re.IGNORECASE),
    "jeol":   re.compile(r"\.jdf$", re.IGNORECASE),
}
# Varian procpar の核種パラメータ
_VARIAN_TN_RE = re.compile(r"(?m)^tn\s*\n\S+\s+[\"']?([\w]+)[\"']?")
# Bruker acqus の核種パラメータ
_BRUKER_NUC1_RE = re.compile(r"##\$NUC1\s*=\s*<?([^>\n]+)>?")


# -------------------------------------------------------------------------
# HTTP ユーティリティ
# -------------------------------------------------------------------------
def get_url(url, timeout=20, retries=2):
    for attempt in range(retries + 1):
        try:
            req = urllib.request.Request(url, headers=HEADERS)
            with urllib.request.urlopen(req, timeout=timeout) as r:
                raw = r.read()
                ctype = r.headers.get("Content-Type", "")
                if "json" in ctype or raw.lstrip().startswith(b"{") or raw.lstrip().startswith(b"["):
                    try:
                        return json.loads(raw)
                    except json.JSONDecodeError:
                        return raw
                return raw
        except (urllib.error.URLError, TimeoutError, OSError) as e:
            if attempt < retries:
                print(f"  [RETRY {attempt + 1}] {url}: {e}", file=sys.stderr)
                time.sleep(2 * (attempt + 1))
            else:
                raise


def get_raw_bytes(url, timeout=120):
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


# -------------------------------------------------------------------------
# Metabolomics Workbench API
# -------------------------------------------------------------------------
def fetch_all_nmr_studies():
    """NMR 研究一覧を取得。dict {study_id: {...}} 形式で返す。"""
    url = f"{REST_BASE}/study/study_title/NMR/summary"
    print(f"Fetching NMR studies from: {url}")
    data = get_url(url, timeout=30)
    if isinstance(data, dict):
        return data
    return {}


def fetch_analysis(study_id):
    """スタディの analysis 情報を返す。"""
    url = f"{REST_BASE}/study/study_id/{study_id}/analysis"
    try:
        data = get_url(url, timeout=10)
        if isinstance(data, dict):
            return data
        if isinstance(data, list) and data:
            return data[0]
    except Exception:
        pass
    return {}


def fetch_study_summary(study_id):
    """スタディの summary 情報を返す。"""
    url = f"{REST_BASE}/study/study_id/{study_id}/summary"
    try:
        data = get_url(url, timeout=10)
        if isinstance(data, dict):
            return data
    except Exception:
        pass
    return {}


# -------------------------------------------------------------------------
# 判定ロジック
# -------------------------------------------------------------------------
def classify_dim(exp_type_raw):
    """実験タイプ文字列を 'skip_2d' / '1d' / 'unknown' に分類。"""
    exp = exp_type_raw.lower()
    if any(k in exp for k in KEYWORDS_2D):
        return "skip_2d"
    if any(k in exp for k in KEYWORDS_1D):
        return "1d"
    return "unknown"


def detect_vendor(text):
    """テキストからベンダー名を推定。"""
    for name, pat in VENDOR_RE.items():
        if pat.search(text):
            return name
    return "unknown"


def detect_nucleus(text):
    """テキストから核種を推定。"""
    for nucleus, pat in NUCLEUS_RE.items():
        if pat.search(text):
            return nucleus
    return ""


def get_priority(vendor, nucleus):
    key = (vendor, nucleus)
    if key in GAP_PRIORITY:
        return GAP_PRIORITY[key]
    if vendor == "varian":
        return "G2-HIGH"
    return "low"


# -------------------------------------------------------------------------
# スキャン
# -------------------------------------------------------------------------
def scan_1d_studies(vendor_filter=None, nucleus_filter=None, include_unknown_dim=False):
    """Metabolomics Workbench の 1D NMR スタディを収集してリストを返す。"""
    all_studies = fetch_all_nmr_studies()
    print(f"Total NMR studies returned: {len(all_studies)}")

    candidates = []
    skipped_2d = 0
    skipped_wrong_filter = 0

    for i, (key, study) in enumerate(all_studies.items()):
        if not isinstance(study, dict):
            continue

        sid = study.get("study_id", key)
        title = study.get("study_title", "")

        # analysis 情報取得
        analysis = fetch_analysis(sid)
        exp_type = analysis.get("nmr_experiment_type", "")
        instrument = analysis.get("nmr_instrument_type", "") or ""
        freq = analysis.get("spectrometer_frequency", "") or ""
        analysis_id = analysis.get("analysis_id", "")

        # 次元判定
        search_text = f"{title} {exp_type} {instrument}"
        dim_class = classify_dim(search_text)

        if dim_class == "skip_2d":
            skipped_2d += 1
            if i % 10 == 0:
                sys.stdout.write(f"\r  [{i}/{len(all_studies)}] scanned, 2D-skip={skipped_2d}, candidates={len(candidates)}  ")
                sys.stdout.flush()
            time.sleep(0.05)
            continue

        # ベンダー・核種判定
        vendor = detect_vendor(f"{instrument} {title} {exp_type}")
        nucleus = detect_nucleus(f"{exp_type} {title}")

        # フィルタ適用
        if vendor_filter and vendor.lower() != vendor_filter.lower():
            skipped_wrong_filter += 1
            continue
        if nucleus_filter and nucleus.upper() != nucleus_filter.upper() and nucleus:
            # nucleus="" の場合は不明として含める
            skipped_wrong_filter += 1
            continue

        # unknown dim は --include-unknown オプションで制御
        if dim_class == "unknown" and not include_unknown_dim:
            if i % 10 == 0:
                sys.stdout.write(f"\r  [{i}/{len(all_studies)}] scanned, 2D-skip={skipped_2d}, candidates={len(candidates)}  ")
                sys.stdout.flush()
            time.sleep(0.05)
            continue

        priority = get_priority(vendor, nucleus)

        entry = {
            "study_id": sid,
            "analysis_id": analysis_id,
            "exp_type": exp_type,
            "instrument": instrument,
            "freq_mhz": freq,
            "vendor": vendor,
            "nucleus": nucleus,
            "dim_class": dim_class,
            "priority": priority,
            "title": title,
        }
        candidates.append(entry)

        print(f"\n  1D FOUND [{priority}]: {sid} | {exp_type} | {instrument} | {title[:50]}")

        if i % 10 == 0:
            sys.stdout.write(f"\r  [{i}/{len(all_studies)}] scanned, 2D-skip={skipped_2d}, candidates={len(candidates)}  ")
            sys.stdout.flush()
        time.sleep(0.05)

    print(f"\n\nScan complete: {len(candidates)} 1D candidates, {skipped_2d} 2D skipped, {skipped_wrong_filter} filtered out")
    return candidates


# -------------------------------------------------------------------------
# ダウンロード
# -------------------------------------------------------------------------
def probe_zip_content(study_id, max_size_mb=60):
    """ZIP ファイル一覧を取得してベンダー・核種を推定する。
    
    max_size_mb を超えるスタディはスキップ。
    Returns dict: {'vendor': str, 'nucleus': str, 'file_count': int, 'size_mb': float}
    """
    url = f"{DL_BASE}/{study_id}.zip"
    # HEAD でサイズ確認
    try:
        req = urllib.request.Request(url, headers=HEADERS, method="HEAD")
        with urllib.request.urlopen(req, timeout=10) as r:
            size_bytes = int(r.headers.get("Content-Length", 0))
    except Exception as e:
        return {"vendor": "unknown", "nucleus": "", "error": str(e), "size_mb": 0}

    size_mb = size_bytes / 1024 / 1024
    if size_mb > max_size_mb:
        return {"vendor": "unknown", "nucleus": "", "skipped": f"{size_mb:.0f}MB > {max_size_mb}MB limit", "size_mb": size_mb}

    # ZIP ダウンロードして内容を解析
    try:
        data = get_raw_bytes(url, timeout=120)
        vendor, nucleus = _detect_from_zip_bytes(data)
        file_names = _list_zip_files(data)
        return {"vendor": vendor, "nucleus": nucleus, "file_count": len(file_names), "size_mb": size_mb}
    except Exception as e:
        return {"vendor": "unknown", "nucleus": "", "error": str(e), "size_mb": size_mb}


def _list_zip_files(data):
    """ZIP (入れ子含む) の全ファイル名リストを返す。"""
    all_files = []
    try:
        with zipfile.ZipFile(io.BytesIO(data)) as zf:
            outer_names = zf.namelist()
            all_files.extend(outer_names)
            # 入れ子 zip を展開
            for name in outer_names:
                if name.endswith(".zip"):
                    try:
                        inner = zf.read(name)
                        with zipfile.ZipFile(io.BytesIO(inner)) as zf2:
                            all_files.extend(zf2.namelist())
                    except Exception:
                        pass
    except Exception:
        pass
    return all_files


def _detect_from_zip_bytes(data):
    """ZIP データからベンダーと核種を検出する。"""
    file_names = _list_zip_files(data)
    joined = "\n".join(file_names)

    vendor = "unknown"
    nucleus = ""

    # ファイル名パターンでベンダー判定
    if re.search(r"procpar", joined, re.IGNORECASE):
        vendor = "varian"
    elif re.search(r"\bacqus\b", joined, re.IGNORECASE):
        vendor = "bruker"
    elif re.search(r"\.jdf\b", joined, re.IGNORECASE):
        vendor = "jeol"

    # 核種をファイル内容から取得
    try:
        with zipfile.ZipFile(io.BytesIO(data)) as zf:
            outer_names = zf.namelist()
            for oname in outer_names:
                if oname.endswith(".zip"):
                    inner = zf.read(oname)
                    nucleus = _extract_nucleus_from_zip(inner, vendor) or nucleus
                    if nucleus:
                        break
            if not nucleus:
                nucleus = _extract_nucleus_from_zip(data, vendor)
    except Exception:
        pass

    return vendor, nucleus


def _extract_nucleus_from_zip(zip_data, vendor):
    """zip_data の procpar/acqus から核種を抽出。"""
    try:
        with zipfile.ZipFile(io.BytesIO(zip_data)) as zf:
            names = zf.namelist()
            if vendor == "varian":
                procs = [n for n in names if n.endswith("procpar")]
                for p in procs[:3]:
                    try:
                        txt = zf.read(p).decode("utf-8", errors="replace")
                        lines = txt.splitlines()
                        for i, line in enumerate(lines):
                            if line.split() and line.split()[0] == "tn" and i + 1 < len(lines):
                                # 値行の形式: "1 \"H1\"" → count + value
                                val_line = lines[i + 1].strip()
                                parts = val_line.split(None, 1)
                                raw_val = parts[1].strip().strip('"\'') if len(parts) >= 2 else parts[0].strip().strip('"\'')
                                nuc = _normalize_nucleus(raw_val)
                                if nuc:
                                    return nuc
                    except Exception:
                        pass
            elif vendor == "bruker":
                acqus_files = [n for n in names if re.search(r"\bacqus\b", n, re.IGNORECASE)]
                for a in acqus_files[:3]:
                    try:
                        txt = zf.read(a).decode("utf-8", errors="replace")
                        m = _BRUKER_NUC1_RE.search(txt)
                        if m:
                            return _normalize_nucleus(m.group(1).strip())
                    except Exception:
                        pass
    except Exception:
        pass
    return ""


def _normalize_nucleus(raw):
    """H1/1H/proton → 1H、C13/13C/carbon-13 → 13C に正規化。"""
    raw = raw.strip().upper()
    if re.match(r"H1|1H|PROTON", raw):
        return "1H"
    if re.match(r"C13|13C|CARBON", raw):
        return "13C"
    if re.match(r"P31|31P", raw):
        return "31P"
    if re.match(r"F19|19F", raw):
        return "19F"
    return ""


def download_and_extract(study_id, dest_dir, dry_run=False):
    """ZIP をダウンロードして展開。dry_run=True のときはサイズ確認のみ。"""
    url = f"{DL_BASE}/{study_id}.zip"
    print(f"  URL: {url}")

    if dry_run:
        try:
            req = urllib.request.Request(url, headers=HEADERS, method="HEAD")
            with urllib.request.urlopen(req, timeout=15) as r:
                size = r.headers.get("Content-Length", "?")
                print(f"  [dry-run] Content-Length: {size} bytes")
        except Exception as e:
            print(f"  [dry-run] HEAD request failed: {e}")
        return []

    os.makedirs(dest_dir, exist_ok=True)

    # 既存チェック
    existing = os.listdir(dest_dir)
    if existing:
        print(f"  Already exists ({len(existing)} items) — skipping download")
        return existing

    print(f"  Downloading ...")
    try:
        data = get_raw_bytes(url, timeout=300)
    except Exception as e:
        print(f"  ERROR downloading {url}: {e}")
        return []

    size_mb = len(data) / 1024 / 1024
    print(f"  Downloaded: {size_mb:.1f} MB")

    try:
        with zipfile.ZipFile(io.BytesIO(data)) as zf:
            names = zf.namelist()
            print(f"  ZIP: {len(names)} files")
            for n in names[:20]:
                print(f"    {n}")
            if len(names) > 20:
                print(f"    ... ({len(names) - 20} more)")
            zf.extractall(dest_dir)
        print(f"  Extracted to: {dest_dir}")
        return names
    except zipfile.BadZipFile as e:
        print(f"  ERROR: Bad ZIP file: {e}")
        # 生データとして保存
        raw_path = os.path.join(dest_dir, f"{study_id}.zip.raw")
        with open(raw_path, "wb") as f:
            f.write(data)
        print(f"  Saved raw bytes to: {raw_path}")
        return []


# -------------------------------------------------------------------------
# レジストリ登録
# -------------------------------------------------------------------------
def load_registry():
    if not os.path.exists(REGISTRY_CSV):
        return []
    with open(REGISTRY_CSV, encoding="utf-8") as f:
        return list(csv.DictReader(f))


def save_registry(rows):
    if not rows:
        return
    fieldnames = list(rows[0].keys())
    with open(REGISTRY_CSV, "w", encoding="utf-8", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)


def existing_ids(rows):
    return {r["dataset_id"] for r in rows}


def next_wb1d_id(rows):
    """WB1D プレフィックスの次の ID 番号を返す。"""
    nums = []
    for r in rows:
        m = re.match(r"WB1D(\d+)", r.get("dataset_id", ""))
        if m:
            nums.append(int(m.group(1)))
    return max(nums, default=0) + 1


def register_wb1d(study_id, rel_path, vendor, nucleus, exp_type, instrument, freq, dim, notes=""):
    rows = load_registry()
    ids = existing_ids(rows)

    # 同じ rel_path がすでに登録済みか確認
    for r in rows:
        if r.get("rel_path", "") == rel_path:
            print(f"  Already registered: {r['dataset_id']} ({rel_path})")
            return r["dataset_id"]

    n = next_wb1d_id(rows)
    new_id = f"WB1D{n:03d}"

    new_row = {
        "dataset_id": new_id,
        "vendor": vendor,
        "instrument": instrument,
        "software_version": "",
        "nucleus": nucleus,
        "experiment": exp_type,
        "dim": dim,
        "source_dataset": f"metabolomics_workbench_{study_id}",
        "rel_path": rel_path,
        "status": "pending",
        "notes": notes,
    }

    # 既存の fieldnames に合わせる (列数不一致防止)
    if rows:
        for k in rows[0].keys():
            if k not in new_row:
                new_row[k] = ""
        new_row = {k: new_row.get(k, "") for k in rows[0].keys()}

    rows.append(new_row)
    save_registry(rows)
    print(f"  Registered: {new_id} → {rel_path}")
    return new_id


# -------------------------------------------------------------------------
# メイン処理
# -------------------------------------------------------------------------
def do_scan(args):
    candidates = scan_1d_studies(
        vendor_filter=args.vendor,
        nucleus_filter=args.nucleus,
        include_unknown_dim=args.include_unknown,
    )

    # --probe-zips: ZIP 内容を解析してベンダー/核種を再判定
    if args.probe_zips:
        print(f"\n=== ZIP Probe (max {args.probe_max_mb}MB each) ===")
        for c in candidates:
            sid = c["study_id"]
            sys.stdout.write(f"\r  Probing {sid}...   ")
            sys.stdout.flush()
            result = probe_zip_content(sid, max_size_mb=args.probe_max_mb)
            if "skipped" in result:
                c["probe_note"] = result["skipped"]
                continue
            if "error" in result:
                c["probe_note"] = f"error: {result['error']}"
                continue

            # 検出された vendor/nucleus で上書き
            if result["vendor"] != "unknown":
                c["vendor"] = result["vendor"]
            if result["nucleus"]:
                c["nucleus"] = result["nucleus"]
            c["probe_note"] = f"size={result['size_mb']:.1f}MB files={result.get('file_count', '?')}"

            # 優先度を再計算
            c["priority"] = get_priority(c["vendor"], c["nucleus"])

            if c["priority"] != "low":
                print(f"\n  [{c['priority']}] {sid} vendor={c['vendor']} nucleus={c['nucleus']} | {c['title'][:50]}")

        print(f"\nProbe complete.")

    # 優先度でソート (HIGH > MED > supplement > low)
    priority_order = {"G1-HIGH": 0, "G2-HIGH": 1, "G4-MED": 2, "supplement": 3, "low": 4}
    candidates.sort(key=lambda x: priority_order.get(x["priority"], 9))

    os.makedirs("data/list", exist_ok=True)
    with open(SCAN_RESULT, "w", encoding="utf-8") as f:
        json.dump(candidates, f, ensure_ascii=False, indent=2)
    print(f"\nSaved {len(candidates)} candidates to: {SCAN_RESULT}")

    # サマリ表示
    print("\n--- Priority Summary ---")
    from collections import Counter
    ctr = Counter(c["priority"] for c in candidates)
    for p, n in sorted(ctr.items(), key=lambda x: priority_order.get(x[0], 9)):
        print(f"  {p:15s}: {n}")

    return candidates


def do_download(args, candidates=None):
    if candidates is None:
        if not os.path.exists(SCAN_RESULT):
            print(f"ERROR: {SCAN_RESULT} not found. Run --scan first.")
            sys.exit(1)
        with open(SCAN_RESULT, encoding="utf-8") as f:
            candidates = json.load(f)

    print(f"\nDownload targets: {len(candidates)} studies")

    # 優先度フィルタ (HIGH/MED を優先)
    if args.priority_only:
        high_candidates = [c for c in candidates if "HIGH" in c["priority"] or "MED" in c["priority"]]
        print(f"  Priority filter applied: {len(high_candidates)} studies (HIGH/MED only)")
        candidates = high_candidates

    # 最大件数フィルタ
    if args.limit and args.limit > 0:
        candidates = candidates[:args.limit]
        print(f"  Limit applied: {len(candidates)} studies")

    for c in candidates:
        sid = c["study_id"]
        vendor = c["vendor"]
        nucleus = c["nucleus"] or "unknown"
        exp_type = c["exp_type"] or "unknown"
        print(f"\n=== {sid} [{c['priority']}] vendor={vendor} nucleus={nucleus} ===")
        print(f"  exp_type  : {exp_type}")
        print(f"  instrument: {c['instrument']}")
        print(f"  title     : {c['title'][:60]}")

        # フォルダ名生成 (study_id + vendor hint)
        folder_name = f"{sid}_wb_1d_{vendor[:4].lower()}"
        dest_dir = os.path.join(OUT_DIR, folder_name)

        extracted = download_and_extract(sid, dest_dir, dry_run=args.dry_run)

        if not args.dry_run and args.register and extracted:
            rel_path = dest_dir.replace("\\", "/")
            register_wb1d(
                study_id=sid,
                rel_path=rel_path,
                vendor=vendor,
                nucleus=nucleus,
                exp_type=exp_type,
                instrument=c["instrument"],
                freq=c["freq_mhz"],
                dim="1",
                notes=f"Metabolomics Workbench | {c['title'][:50]}",
            )

    print("\nDownload complete.")


# -------------------------------------------------------------------------
# CLI
# -------------------------------------------------------------------------
def main():
    parser = argparse.ArgumentParser(
        description="Metabolomics Workbench 1D NMR スタディ取得ツール"
    )
    parser.add_argument("--scan", action="store_true",
                        help="1D NMR スタディをスキャンして candidates.json に保存")
    parser.add_argument("--download", action="store_true",
                        help="candidates.json からダウンロード実行")
    parser.add_argument("--vendor", default=None,
                        help="ベンダーフィルタ: varian / bruker / jeol")
    parser.add_argument("--nucleus", default=None,
                        help="核種フィルタ: 1H / 13C / 31P / 19F")
    parser.add_argument("--dry-run", action="store_true",
                        help="ダウンロードを実際には実行しない (サイズ確認のみ)")
    parser.add_argument("--register", action="store_true",
                        help="ダウンロード後に dataset_registry.csv へ登録")
    parser.add_argument("--priority-only", action="store_true",
                        help="HIGH/MED 優先度スタディのみダウンロード")
    parser.add_argument("--include-unknown", action="store_true",
                        help="次元が不明 (unknown) のスタディも候補に含める")
    parser.add_argument("--probe-zips", action="store_true",
                        help="ZIP 内容を解析してベンダー/核種を再判定 (--scan と併用)")
    parser.add_argument("--probe-max-mb", type=float, default=100,
                        help="ZIP プローブの最大サイズ (MB, default: 100)")
    parser.add_argument("--limit", type=int, default=0,
                        help="ダウンロード最大件数 (0=無制限)")

    args = parser.parse_args()

    if not args.scan and not args.download:
        parser.print_help()
        sys.exit(0)

    candidates = None

    if args.scan:
        print("=" * 60)
        print("SCAN: Metabolomics Workbench 1D NMR Studies")
        print("=" * 60)
        candidates = do_scan(args)

    if args.download:
        print("=" * 60)
        print("DOWNLOAD: Metabolomics Workbench 1D NMR Data")
        print("=" * 60)
        do_download(args, candidates)


if __name__ == "__main__":
    main()
