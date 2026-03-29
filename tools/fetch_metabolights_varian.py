"""MetaboLights の Varian NMR スタディから FID を取得し、dataset_registry.csv に登録する。

使い方:
  # scan_metabolights_varian.py --dry-run で候補 JSON を作成後に実行:
  python tools/fetch_metabolights_varian.py                        # 全候補をダウンロード
  python tools/fetch_metabolights_varian.py --nucleus 13C          # 13C のみ
  python tools/fetch_metabolights_varian.py --study MTBLS123       # 1スタディ指定
  python tools/fetch_metabolights_varian.py --dry-run              # 取得対象を確認のみ
  python tools/fetch_metabolights_varian.py --limit 2 --register   # 取得 + レジストリ登録

改修履歴:
  2026-03-22: 完全リライト — 候補 JSON 読み込み / FTP ダウンロード / registry 登録 対応
"""

import argparse
import csv
import io
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
import zipfile
from datetime import datetime

HEADERS = {"Accept": "application/json", "User-Agent": "Mozilla/5.0 NMR-collector"}
API_BASE = "https://www.ebi.ac.uk/metabolights/ws/studies"
FTP_BASE = "https://ftp.ebi.ac.uk/pub/databases/metabolights/studies/public"
CANDIDATES_JSON = "data/list/metabolights_varian_candidates.json"
REGISTRY_CSV    = "data/list/dataset_registry.csv"
OUT_BASE        = "data/external"

# procpar から取得するパラメータ
PROCPAR_KEYS = {
    "sfrq":    ("params.bf",   float),
    "sw":      ("params.sw_hz", float),
    "np":      ("params.npts", int),
    "tn":      ("params.nucleus", str),
    "seqfil":  ("info.experiment", str),
    "console": ("instrument", str),
}


# ---------------------------------------------------------------------------
# HTTP helpers
# ---------------------------------------------------------------------------

def get_url(url, timeout=20, retries=2):
    for attempt in range(retries + 1):
        try:
            req = urllib.request.Request(url, headers=HEADERS)
            with urllib.request.urlopen(req, timeout=timeout) as r:
                raw = r.read()
                if "json" in r.headers.get("Content-Type", ""):
                    return json.loads(raw)
                return raw
        except (urllib.error.URLError, TimeoutError, OSError) as e:
            if attempt < retries:
                time.sleep(2 * (attempt + 1))
            else:
                return None
    return None


def download_bytes(url, dest_path, timeout=60):
    os.makedirs(os.path.dirname(dest_path) or ".", exist_ok=True)
    req = urllib.request.Request(url, headers=HEADERS)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            data = r.read()
        with open(dest_path, "wb") as fh:
            fh.write(data)
        return True
    except Exception as e:
        print(f"    DL failed {url}: {e}")
        return False


# ---------------------------------------------------------------------------
# File discovery
# ---------------------------------------------------------------------------

def list_study_raw_files(study_id):
    """スタディのファイルリストから Varian raw ファイル候補を返す。
    
    MetaboLights の FID は ZIP パッケージか procpar/fid の直接パスで格納される。
    assay TSV の 'Free Induction Decay Data File' 列を優先して使用。
    """
    data = get_url(f"{API_BASE}/{study_id}/files?include_raw_data=true", timeout=20)
    if not data:
        return [], []
    files = data.get("study", [])
    
    # procpar / fid の直接パス
    direct = [
        f.get("file", "") for f in files
        if "procpar" in f.get("file", "").lower()
        or f.get("file", "").lower().endswith("/fid")
    ]
    # ZIP ファイル (FID パッケージ)
    zips = [
        f.get("file", "") for f in files
        if f.get("file", "").lower().endswith(".zip")
        and not f.get("directory", False)
    ]
    return direct, zips


def get_fid_files_from_assay(study_id):
    """assay TSV から FID ファイルパスと核種情報を返す。"""
    data = get_url(f"{API_BASE}/{study_id}/files?include_raw_data=true", timeout=15)
    if not data:
        return [], {}
    files = data.get("study", [])
    assay_files = [
        f["file"] for f in files
        if not f.get("directory", False)
        and re.match(r"a_.*\.txt$", f.get("file", ""), re.IGNORECASE)
    ]

    fid_paths = []
    nucleus_map = {}  # path → nucleus label

    for af in assay_files:
        url = f"{FTP_BASE}/{study_id}/{af}"
        content = get_url(url, timeout=15)
        if not isinstance(content, bytes):
            continue
        try:
            lines = content.decode("utf-8", errors="replace").strip().split("\n")
        except Exception:
            continue
        if len(lines) < 2:
            continue
        header = [h.strip() for h in lines[0].split("\t")]

        # 列インデックス
        raw_cols = [i for i, h in enumerate(header) if "free induction" in h.lower()]
        nuc_cols = [i for i, h in enumerate(header)
                    if h.strip().lower() == "label"
                    or "nmr nucleus" in h.lower()]
        inst_cols = [i for i, h in enumerate(header) if "instrument" in h.lower()]

        for line in lines[1:]:
            cols = [c.strip() for c in line.split("\t")]
            raw_val = cols[raw_cols[0]] if raw_cols and raw_cols[0] < len(cols) else ""
            nuc_val = cols[nuc_cols[0]] if nuc_cols and nuc_cols[0] < len(cols) else ""
            inst_val = cols[inst_cols[0]] if inst_cols and inst_cols[0] < len(cols) else ""
            if raw_val and raw_val not in fid_paths:
                fid_paths.append(raw_val)
                nucleus_map[raw_val] = {"nucleus": nuc_val, "instrument": inst_val}
    return fid_paths, nucleus_map


def group_fid_dirs(file_paths):
    """
    procpar/fid パスを .fid/ ディレクトリ単位にグループ化。
    procpar と fid の両方が揃うディレクトリのみ返す。
    """
    dirs: dict[str, set] = {}
    for p in file_paths:
        parent = p.rsplit("/", 1)[0] if "/" in p else ""
        dirs.setdefault(parent, set()).add(os.path.basename(p))
    return [d for d, names in dirs.items() if "procpar" in names and "fid" in names]


# ---------------------------------------------------------------------------
# procpar parsing
# ---------------------------------------------------------------------------

def parse_procpar_bytes(content_bytes):
    """procpar バイナリから主要パラメータを抽出。"""
    try:
        text = content_bytes.decode("utf-8", errors="replace")
    except Exception:
        return {}
    params = {}
    lines = text.split("\n")
    i = 0
    while i < len(lines) - 1:
        header_line = lines[i].strip()
        value_line  = lines[i + 1].strip()
        parts = header_line.split()
        if parts:
            key = parts[0].lower()
            if key in PROCPAR_KEYS:
                # value_line 例: "1 500.00" (n_values value...)
                vals = value_line.split()
                if len(vals) >= 2:
                    raw_val = vals[1].strip('"')
                    try:
                        _, (_, cast) = key, PROCPAR_KEYS.get(key, ("", str))
                        params[key] = cast(raw_val)
                    except (ValueError, TypeError):
                        params[key] = raw_val
        i += 1
    return params


def extract_varian_from_zip(zip_bytes, dest_dir, dry_run=False):
    """
    ZIP バイナリから procpar + fid ペアを展開。
    Varian FID ディレクトリが ZIP 内に含まれる場合を想定。
    戻り値: (ローカルディレクトリリスト, procpar のバイナリ)
    """
    try:
        with zipfile.ZipFile(io.BytesIO(zip_bytes)) as zf:
            names = zf.namelist()
    except zipfile.BadZipFile as e:
        print(f"    ZIP エラー: {e}")
        return [], None

    # procpar を含むディレクトリを特定
    procpar_dirs = set()
    fid_dirs = set()
    for name in names:
        if name.lower().endswith("/procpar") or name.lower() == "procpar":
            procpar_dirs.add(name.rsplit("/", 1)[0] if "/" in name else "")
        if name.lower().endswith("/fid") or name.lower() == "fid":
            fid_dirs.add(name.rsplit("/", 1)[0] if "/" in name else "")

    # procpar + fid の両方があるディレクトリ
    paired_dirs = procpar_dirs & fid_dirs
    if not paired_dirs:
        print(f"    ZIP 内に Varian FID ペア未検出 (files: {len(names)})")
        return [], None

    extracted_dirs = []
    first_procpar = None

    with zipfile.ZipFile(io.BytesIO(zip_bytes)) as zf:
        for vdir in sorted(paired_dirs):
            folder_name = os.path.basename(vdir) if vdir else "fid"
            local_dir = os.path.join(dest_dir, folder_name)

            if dry_run:
                print(f"    [dry-run] ZIP内: {vdir}/ → {local_dir}")
                extracted_dirs.append(local_dir)
                continue

            os.makedirs(local_dir, exist_ok=True)
            for fname in ("procpar", "fid"):
                zip_path = f"{vdir}/{fname}" if vdir else fname
                try:
                    data = zf.read(zip_path)
                    dest = os.path.join(local_dir, fname)
                    with open(dest, "wb") as fh:
                        fh.write(data)
                    print(f"    ✓ ZIP:{zip_path} → {dest} ({len(data):,} bytes)")
                    if fname == "procpar" and first_procpar is None:
                        first_procpar = data
                except KeyError:
                    print(f"    ✗ ZIP:{zip_path} not found")
            extracted_dirs.append(local_dir)

    return extracted_dirs, first_procpar


# ---------------------------------------------------------------------------
# Download
# ---------------------------------------------------------------------------

def download_fid_path(study_id, fid_path, out_dir, dry_run=False):
    """
    fid_path: FTP 相対パス。ZIP の場合は展開、直接ディレクトリの場合は procpar/fid をDL。
    戻り値: ([(local_dir, procpar_params), ...]) — 複数ある場合もある
    """
    url = f"{FTP_BASE}/{study_id}/{fid_path}"
    results = []

    if fid_path.lower().endswith(".zip"):
        # ZIP ファイル
        if dry_run:
            print(f"    [dry-run] ZIP: {fid_path}")
            return [(os.path.join(out_dir, os.path.splitext(os.path.basename(fid_path))[0]), {})]
        print(f"  DL ZIP: {fid_path}")
        zip_bytes = get_url(url, timeout=120)
        if not isinstance(zip_bytes, bytes):
            print(f"    ZIP DL 失敗")
            return []
        print(f"    ZIP サイズ: {len(zip_bytes):,} bytes")
        sub_dir = os.path.join(out_dir, os.path.splitext(os.path.basename(fid_path))[0])
        dirs, first_procpar = extract_varian_from_zip(zip_bytes, sub_dir, dry_run=dry_run)
        for local_dir in dirs:
            params = parse_procpar_bytes(first_procpar) if first_procpar else {}
            results.append((local_dir, params))
    else:
        # 直接 procpar/fid ディレクトリ
        return [download_fid_dir(study_id, fid_path, out_dir, dry_run)]

    return results


def download_fid_dir(study_id, fid_dir, out_dir, dry_run=False):
    """
    fid_dir (例: FILES/sample.fid) から procpar + fid を取得。
    戻り値: (local_dir, procpar_params) or (None, None)
    """
    sample_name = os.path.basename(fid_dir)
    local_dir = os.path.join(out_dir, sample_name)

    if dry_run:
        print(f"    [dry-run] {study_id}/{fid_dir} → {local_dir}")
        return local_dir, {}

    procpar_content = None
    ok_count = 0
    for fname in ("procpar", "fid"):
        url  = f"{FTP_BASE}/{study_id}/{fid_dir}/{fname}"
        dest = os.path.join(local_dir, fname)
        if os.path.exists(dest):
            ok_count += 1
            if fname == "procpar":
                with open(dest, "rb") as f:
                    procpar_content = f.read()
            continue
        content = get_url(url, timeout=60)
        if isinstance(content, bytes) and len(content) > 0:
            os.makedirs(local_dir, exist_ok=True)
            with open(dest, "wb") as fh:
                fh.write(content)
            print(f"    ✓ {fname}  ({len(content):,} bytes)")
            ok_count += 1
            if fname == "procpar":
                procpar_content = content
        else:
            print(f"    ✗ {fname}")

    if ok_count < 2:
        return None, None

    params = parse_procpar_bytes(procpar_content) if procpar_content else {}
    return local_dir, params


def normalize_nucleus(raw):
    """procpar の tn 値や assay Label を標準 NMR 核種表記に変換。
    例: H1 → 1H, P31 → 31P, carbon-13 atom → 13C, hydrogen molecular entity → 1H
    """
    if not raw:
        return ""
    r = raw.strip().lower()
    # procpar tn 形式: H1, C13, P31, F19 など
    procpar_map = {"h1": "1H", "c13": "13C", "p31": "31P", "f19": "19F",
                   "n15": "15N", "d": "2H", "al27": "27Al", "si29": "29Si"}
    if r in procpar_map:
        return procpar_map[r]
    # MetaboLights Label 形式
    if "carbon" in r and "13" in r:
        return "13C"
    if "hydrogen" in r or "proton" in r:
        return "1H"
    if "phosphorus" in r:
        return "31P"
    if "fluorine" in r:
        return "19F"
    return raw.strip()

# ---------------------------------------------------------------------------
# Registry
# ---------------------------------------------------------------------------
    if not os.path.exists(path):
        return [], []
    with open(path, newline="", encoding="utf-8") as f:
        reader = csv.DictReader(f)
        rows = list(reader)
        fieldnames = reader.fieldnames or []
    return rows, fieldnames


def save_registry(path, rows, fieldnames):
    with open(path, "w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames, extrasaction="ignore")
        writer.writeheader()
        writer.writerows(rows)


def next_dataset_id(rows, prefix="V"):
    """V001, V002 ... の次の ID を返す。"""
    nums = []
    for r in rows:
        did = r.get("dataset_id", "")
        if did.startswith(prefix):
            try:
                nums.append(int(did[len(prefix):]))
            except ValueError:
                pass
    return f"{prefix}{(max(nums, default=0) + 1):03d}"


def register_entry(rows, fieldnames, local_dir, study_id, params, nucleus_override=None):
    """新しいエントリを registry に追加。既存パスなら skip。戻り値: dataset_id or None."""
    # パスの正規化
    rel_path = local_dir.replace("\\", "/")
    # 重複チェック
    for r in rows:
        if r.get("rel_path", "").replace("\\", "/") == rel_path:
            return None  # 既登録

    # 核種: procpar の tn 優先 → nucleus_override (assay Label) → fallback
    raw_nucleus = params.get("tn", "") or nucleus_override or ""
    nucleus = normalize_nucleus(raw_nucleus)

    bf_mhz     = params.get("sfrq", "")
    sw_hz      = params.get("sw", "")
    npts       = params.get("np", "")
    seqfil     = params.get("seqfil", "")
    instrument = params.get("console", "")

    freq_note = f"{bf_mhz:.1f} MHz" if isinstance(bf_mhz, float) else ""

    dataset_id = next_dataset_id(rows, "V")
    entry = {f: "" for f in fieldnames}
    entry.update({
        "dataset_id":       dataset_id,
        "vendor":           "Varian",
        "instrument":       instrument or "Varian/Agilent",
        "software_version": "VnmrJ",
        "nucleus":          nucleus,
        "experiment":       seqfil,
        "dim":              "1",
        "source_dataset":   study_id,
        "rel_path":         rel_path,
        "status":           "pending",
        "notes":            freq_note,
    })
    rows.append(entry)
    return dataset_id


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

def build_parser():
    p = argparse.ArgumentParser(
        description="MetaboLights Varian NMR FID を取得し dataset_registry.csv に登録"
    )
    p.add_argument("--candidates-json", default=CANDIDATES_JSON,
                   help="scan_metabolights_varian.py が出力した候補 JSON")
    p.add_argument("--study", type=str, default=None,
                   help="1スタディのみ処理 (例: MTBLS123)")
    p.add_argument("--nucleus", type=str, default=None,
                   help="核種フィルタ (例: 13C). candidates JSON の nuclei フィールドから判定")
    p.add_argument("--limit", type=int, default=4,
                   help="1スタディあたり最大取得 FID 数 (default: 4)")
    p.add_argument("--out", type=str, default=OUT_BASE,
                   help=f"ダウンロード先ルートディレクトリ (default: {OUT_BASE})")
    p.add_argument("--dry-run", action="store_true", default=False,
                   help="ダウンロードせず対象リストのみ表示")
    p.add_argument("--register", action="store_true", default=False,
                   help="ダウンロード後に dataset_registry.csv へ自動登録")
    return p


def main():
    args = build_parser().parse_args()

    # --- 候補 JSON 読み込み ---
    if not os.path.exists(args.candidates_json):
        print(f"ERROR: 候補 JSON が見つかりません: {args.candidates_json}")
        print("先に scan_metabolights_varian.py --dry-run を実行してください。")
        sys.exit(1)

    with open(args.candidates_json, encoding="utf-8") as f:
        data = json.load(f)
    candidates = data.get("candidates", [])

    # --- フィルタ ---
    if args.study:
        candidates = [c for c in candidates if c["study_id"] == args.study]
    print(f"=== MetaboLights Varian Fetcher ===")
    print(f"  候補スタディ : {len(candidates)} 件")
    print(f"  核種フィルタ : {args.nucleus or 'なし'}")
    print(f"  limit        : {args.limit}")
    print(f"  モード       : {'dry-run' if args.dry_run else 'download'}")
    print()

    if not candidates:
        print("候補が 0 件です。scan_metabolights_varian.py を再実行してください。")
        return

    # --- registry 読み込み ---
    if args.register:
        reg_rows, reg_fields = load_registry(REGISTRY_CSV)
        new_ids = []

    total_ok = 0
    total_fail = 0
    total_skip = 0

    for entry in candidates:
        sid = entry["study_id"]
        entry_nuclei_text = " ".join(entry.get("nuclei", [])).lower()

        # 核種フィルタ: candidates JSON の nuclei に核種情報がある場合
        if args.nucleus:
            nuc_lower = args.nucleus.lower().replace(" ", "")
            synonyms = {"13c": ["13c", "carbon-13", "carbon13"],
                        "1h":  ["1h", "proton"],
                        "31p": ["31p", "phosphorus"]}
            check_list = synonyms.get(nuc_lower, [nuc_lower])
            if entry_nuclei_text and not any(s in entry_nuclei_text for s in check_list):
                total_skip += 1
                continue

        nuc_suffix = f"_{args.nucleus.lower()}" if args.nucleus else ""
        out_dir = os.path.join(args.out, f"{sid}_varian{nuc_suffix}")
        print(f"--- {sid} → {out_dir} ---")

        # assay TSV から FID パスと核種情報を取得
        fid_paths, nucleus_map = get_fid_files_from_assay(sid)

        # assay に情報がなければ file API から取得
        if not fid_paths:
            direct, zips = list_study_raw_files(sid)
            fid_dirs = group_fid_dirs(direct)
            if fid_dirs:
                fid_paths = fid_dirs
            elif zips:
                fid_paths = zips
            elif entry.get("raw_files"):
                fid_paths = entry["raw_files"]

        if not fid_paths:
            print(f"  FID ファイル未検出 → スキップ")
            total_skip += 1
            continue

        # 核種フィルタ (assay から得た nucleus 情報で絞り込み)
        if args.nucleus and nucleus_map:
            nuc_lower_check = re.compile(
                r"13c|carbon.?13" if args.nucleus.upper() == "13C"
                else args.nucleus.lower(),
                re.IGNORECASE
            )
            filtered_paths = [
                p for p in fid_paths
                if nuc_lower_check.search(nucleus_map.get(p, {}).get("nucleus", ""))
            ]
            if filtered_paths:
                fid_paths = filtered_paths
                print(f"  核種フィルタ後: {len(fid_paths)} 件")
            else:
                print(f"  核種フィルタ後 0 件 (nucleus_map={list(nucleus_map.values())[:3]})")

        print(f"  FID ファイル: {len(fid_paths)} 件")
        downloaded = 0
        for fid_path in fid_paths:
            if downloaded >= args.limit:
                print(f"  (limit={args.limit} に達したため残りスキップ)")
                break

            results = download_fid_path(sid, fid_path, out_dir, dry_run=args.dry_run)
            for local_dir, params in results:
                if local_dir:
                    downloaded += 1
                    total_ok += 1
                    if args.register and not args.dry_run:
                        nuc_override = args.nucleus or (
                            nucleus_map.get(fid_path, {}).get("nucleus", "").split()[0]
                            if nucleus_map.get(fid_path, {}).get("nucleus") else None
                        )
                        did = register_entry(reg_rows, reg_fields, local_dir, sid, params,
                                             nucleus_override=nuc_override)
                        if did:
                            new_ids.append(did)
                            print(f"    → registry: {did}")
                else:
                    total_fail += 1
        time.sleep(0.5)

    # --- registry 保存 ---
    if args.register and not args.dry_run:
        save_registry(REGISTRY_CSV, reg_rows, reg_fields)
        print(f"\nregistry 登録: {len(new_ids)} 件 → {REGISTRY_CSV}")
        if new_ids:
            print(f"  IDs: {new_ids}")

    print(f"\n=== 結果: OK={total_ok} / FAIL={total_fail} / SKIP={total_skip} ===")
    if total_ok > 0 and not args.dry_run:
        print("次のステップ: バッチ検証コマンド:")
        ids_str = ",".join(f"'{i}'" for i in (new_ids if args.register else []))
        print(f"  matlab -batch \"addpath(genpath('src')); addpath('tests/batch'); "
              f"run_batch_validation('filter_vendor','Varian','update_registry',true);\"")


if __name__ == "__main__":
    main()
