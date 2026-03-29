"""BMRB から metabolomics NMR 生データ (FID) を取得し、dataset_registry.csv に登録する。

対象ギャップ:
  G1: Varian 13C 1D
  G2: Varian DD2/Agilent
  G4: Bruker TopSpin 4.x 13C (TopSpin 3.x 13C も収集)

使い方:
  python tools/fetch_bmrb.py --scan                          # 全 entry スキャン → candidates JSON
  python tools/fetch_bmrb.py --scan --vendor bruker          # Bruker のみスキャン
  python tools/fetch_bmrb.py --scan --vendor varian          # Varian のみスキャン
  python tools/fetch_bmrb.py --scan --nucleus 13C --limit 200
  python tools/fetch_bmrb.py --scan --ts-min 3.0             # TopSpin 3.x 以上 (Bruker)
  python tools/fetch_bmrb.py --download                      # candidates から DL + registry 登録
  python tools/fetch_bmrb.py --download --vendor bruker --limit 5
  python tools/fetch_bmrb.py --download --dry-run            # DL 対象確認のみ
  python tools/fetch_bmrb.py --scan --download               # スキャン → DL を一括実行

BMRB API:    https://api.bmrb.io/v2/
FTP mirror:  https://bmrb.io/ftp/pub/bmrb/metabolomics/entry_directories/

改修履歴:
  2026-03-22: 新規作成 — M3.5 Phase II タスク B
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

# ---------------------------------------------------------------------------
# 定数
# ---------------------------------------------------------------------------

HEADERS = {"Accept": "application/json", "User-Agent": "Mozilla/5.0 NMR-collector"}

BMRB_API     = "https://api.bmrb.io/v2"
BMRB_FTP     = "https://bmrb.io/ftp/pub/bmrb/metabolomics/entry_directories"
CANDIDATES_JSON = "data/list/bmrb_candidates.json"
REGISTRY_CSV    = "data/list/dataset_registry.csv"
OUT_BASE        = "data/external"

# Bruker acqus パース用正規表現
# BMRB の acqus は ##TITLE= Parameter file, TopSpin X.Y.Z 形式
TOPSPIN_RE = re.compile(
    r"(?:##TITLE=.*?TopSpin\s+([\d.]+)"
    r"|##\$TOPSPIN\s*=\s*<?\s*([\d.]+))",
    re.IGNORECASE
)
NUC1_RE    = re.compile(r"##\$NUC1\s*=\s*<?\s*([^>\s\r\n]+)>?")
PULPROG_RE = re.compile(r"##\$PULPROG\s*=\s*<([^>]*)>")
INSTRUM_RE = re.compile(r"##\$INSTRUM\s*=\s*<([^>]*)>")
BF1_RE     = re.compile(r"##\$BF1\s*=\s*([\d.]+)")
SWH_RE     = re.compile(r"##\$SW_h\s*=\s*([\d.]+)")
TD_RE      = re.compile(r"##\$TD\s*=\s*(\d+)")

# Varian procpar パース用
PROCPAR_SFRQ_RE = re.compile(r"^sfrq\b", re.MULTILINE)
PROCPAR_TN_RE   = re.compile(r"^tn\b", re.MULTILINE)


# ---------------------------------------------------------------------------
# HTTP ユーティリティ
# ---------------------------------------------------------------------------

def get_url(url: str, timeout: int = 20, retries: int = 2):
    """URL を取得。JSON は dict に変換、それ以外は bytes を返す。失敗時は None。"""
    for attempt in range(retries + 1):
        try:
            req = urllib.request.Request(url, headers=HEADERS)
            with urllib.request.urlopen(req, timeout=timeout) as r:
                raw = r.read()
                ctype = r.headers.get("Content-Type", "")
                if "json" in ctype:
                    return json.loads(raw)
                return raw
        except (urllib.error.URLError, urllib.error.HTTPError, TimeoutError, OSError) as e:
            if attempt < retries:
                time.sleep(1.5 * (attempt + 1))
            else:
                return None
    return None


def list_dir_links(url: str, timeout: int = 10):
    """Apache ディレクトリ一覧から href を返す (../ と / 開始を除外)。"""
    raw = get_url(url, timeout=timeout, retries=1)
    if not raw:
        return []
    html = raw.decode("utf-8", errors="replace") if isinstance(raw, bytes) else ""
    links = re.findall(r'href="([^"]+)"', html)
    return [lk.rstrip("/") for lk in links
            if not lk.startswith("..") and not lk.startswith("/")]


def download_file(url: str, dest: str, timeout: int = 60) -> bool:
    """指定 URL をファイルに保存。成功なら True。"""
    os.makedirs(os.path.dirname(dest) if os.path.dirname(dest) else ".", exist_ok=True)
    try:
        req = urllib.request.Request(url, headers=HEADERS)
        with urllib.request.urlopen(req, timeout=timeout) as r:
            data = r.read()
        with open(dest, "wb") as fh:
            fh.write(data)
        return True
    except Exception as e:
        print(f"    DL failed {url}: {e}")
        return False


# ---------------------------------------------------------------------------
# Bruker acqus パース
# ---------------------------------------------------------------------------

def parse_acqus(text: str) -> dict:
    result = {}
    for name, rx in [("nuc1", NUC1_RE), ("pulprog", PULPROG_RE),
                     ("instrum", INSTRUM_RE), ("bf1", BF1_RE),
                     ("swh", SWH_RE), ("td", TD_RE)]:
        m = rx.search(text)
        result[name] = m.group(1).strip() if m else ""
    # TopSpin は複数グループ (TITLE行 または $TOPSPIN 行)
    m = TOPSPIN_RE.search(text)
    if m:
        result["topspin"] = (m.group(1) or m.group(2) or "").strip()
    else:
        result["topspin"] = ""
    return result


# ---------------------------------------------------------------------------
# Varian procpar パース
# ---------------------------------------------------------------------------

def parse_procpar(text: str) -> dict:
    """procpar テキストから主要パラメータを抽出。"""
    params = {}
    lines = text.split("\n")
    i = 0
    targets = {
        "sfrq":   ("bf", float),
        "sw":     ("sw_hz", float),
        "np":     ("npts", int),
        "tn":     ("nucleus", str),
        "seqfil": ("experiment", str),
        "console":("instrument", str),
    }
    while i < len(lines) - 1:
        parts = lines[i].strip().split()
        if parts and parts[0].lower() in targets:
            key = parts[0].lower()
            val_parts = lines[i + 1].strip().split()
            if len(val_parts) >= 2:
                raw = val_parts[1].strip('"')
                _, (dest, cast) = key, targets[key]
                try:
                    params[dest] = cast(raw)
                except (ValueError, TypeError):
                    params[dest] = raw
        i += 1
    return params


# ---------------------------------------------------------------------------
# BMRB entry スキャン
# ---------------------------------------------------------------------------

def get_all_entries() -> list[str]:
    """BMRB metabolomics 全 entry ID를 取得。"""
    url = f"{BMRB_API}/list_entries?database=metabolomics"
    data = get_url(url, timeout=30)
    if data is None:
        print(f"[ERROR] BMRB entry list の取得に失敗しました: {url}", file=sys.stderr)
        return []
    if isinstance(data, list):
        return data
    if isinstance(data, dict):
        return data.get("entries", data.get("result", []))
    return []


def scan_entry_bruker(entry_id: str, base_url: str, ts_min: float = 0.0,
                      nucleus_filter: str = "") -> list[dict]:
    """
    1 BMRB エントリ内の Bruker データを列挙し acqus を取得してフィルタリング。

    BMRB FTP 構造:
      {entry}/nmr/{set_name}/{exp_num}/acqus  & fid
    戻り値: 候補辞書のリスト (空の場合は [])。
    """
    candidates = []

    # まず nmr/ を確認 (BMRB 標準), 次に timedomain_data/, ルート直下の順で試す
    root_candidates = [
        f"{base_url}/nmr",
        f"{base_url}/timedomain_data",
        base_url,
    ]

    def _try_dir(dir_url: str) -> bool:
        """dir_url 配下から acqus+fid ペアを探す。見つかれば candidates に追加して True。"""
        files = set(list_dir_links(f"{dir_url}/", timeout=6))
        if "acqus" in files and "fid" in files:
            raw = get_url(f"{dir_url}/acqus", timeout=8)
            if not raw:
                return False
            text = raw.decode("utf-8", errors="replace") if isinstance(raw, bytes) else raw
            info = parse_acqus(text)
            ts_ver = info.get("topspin", "")
            nuc1   = info.get("nuc1", "").strip("<> ")
            if not _bruker_ts_ok(ts_ver, ts_min):
                return False
            if nucleus_filter:
                target = nucleus_filter.upper()
                if target == "13C" and not any(x in nuc1.upper() for x in ("13C", "C13")):
                    return False
                elif target == "1H" and not any(x in nuc1.upper() for x in ("1H", "H1")):
                    return False
            candidates.append({
                "entry_id": entry_id,
                "vendor": "Bruker",
                "data_url": dir_url,
                "topspin": ts_ver,
                "nuc1": nuc1,
                "pulprog": info.get("pulprog", ""),
                "instrum": info.get("instrum", ""),
                "bf1": info.get("bf1", ""),
                "swh": info.get("swh", ""),
                "td": info.get("td", ""),
            })
            return True
        return False

    for root_url in root_candidates:
        top_links = list_dir_links(f"{root_url}/", timeout=8)
        if not top_links:
            continue

        # acqus が直接ある (ルート直下)
        if _try_dir(root_url):
            break

        # set01/set02 等のサブディレクトリ (BMRB nmr/ 構造)
        set_dirs = [lk for lk in top_links
                    if not lk.startswith(".") and "." not in lk]
        for sdir in set_dirs[:3]:
            sdir_url = f"{root_url}/{sdir}"
            sdir_links = list_dir_links(f"{sdir_url}/", timeout=6)

            # 実験番号ディレクトリ (数値名)
            exp_dirs = [lk for lk in sdir_links if lk.isdigit()]
            # 非数値ディレクトリ (Varian .fid 等)
            other_dirs = [lk for lk in sdir_links
                          if not lk.isdigit() and not lk.startswith(".") and "." not in lk]

            for exp in (exp_dirs + other_dirs)[:8]:
                if _try_dir(f"{sdir_url}/{exp}"):
                    break
            if candidates:
                break

        if candidates:
            break

    return candidates


def scan_entry_varian(entry_id: str, base_url: str) -> list[dict]:
    """
    1 BMRB エントリ内の Varian データを列挙し、procpar を取得してフィルタリング。
    """
    candidates = []
    sub_candidates = [
        f"{base_url}/timedomain_data",
        base_url,
    ]

    for root_url in sub_candidates:
        top_links = list_dir_links(f"{root_url}/", timeout=8)
        if not top_links:
            continue

        # procpar が直接あるケース
        if "procpar" in set(top_links) and "fid" in set(top_links):
            raw = get_url(f"{root_url}/procpar", timeout=8)
            if raw:
                text = raw.decode("utf-8", errors="replace") if isinstance(raw, bytes) else raw
                info = parse_procpar(text)
                candidates.append({
                    "entry_id": entry_id,
                    "vendor": "Varian",
                    "data_url": root_url,
                    "nucleus": info.get("nucleus", ""),
                    "experiment": info.get("experiment", ""),
                    "instrument": info.get("instrument", ""),
                    "bf": info.get("bf", ""),
                    "sw_hz": info.get("sw_hz", ""),
                    "npts": info.get("npts", ""),
                })
                break

        # .fid サブディレクトリを確認
        fid_dirs = [lk for lk in top_links
                    if lk.lower().endswith(".fid") or (
                        lk not in ("timedomain_data", "pdata") and
                        not lk.startswith(".")
                    )]
        for fdir in fid_dirs[:5]:
            fdir_url = f"{root_url}/{fdir}"
            fdir_files = set(list_dir_links(f"{fdir_url}/", timeout=6))
            if "procpar" in fdir_files and "fid" in fdir_files:
                raw = get_url(f"{fdir_url}/procpar", timeout=8)
                if not raw:
                    continue
                text = raw.decode("utf-8", errors="replace") if isinstance(raw, bytes) else raw
                info = parse_procpar(text)
                candidates.append({
                    "entry_id": entry_id,
                    "vendor": "Varian",
                    "data_url": fdir_url,
                    "nucleus": info.get("nucleus", ""),
                    "experiment": info.get("experiment", ""),
                    "instrument": info.get("instrument", ""),
                    "bf": info.get("bf", ""),
                    "sw_hz": info.get("sw_hz", ""),
                    "npts": info.get("npts", ""),
                })
                break
        if candidates:
            break

    return candidates


def get_13c_entry_ids() -> list[str]:
    """BMRB chemical_shift_search API を使って 13C データを持つ entry ID を取得。"""
    url = f"{BMRB_API}/search/chemical_shifts?atom_type=C&database=metabolomics"
    result = get_url(url, timeout=30, retries=1)
    if not result or not isinstance(result, dict):
        return []
    cols = result.get("columns", [])
    data = result.get("data", [])
    entry_col = next((i for i, c in enumerate(cols) if c.endswith(".Entry_ID")), None)
    if entry_col is None:
        return []
    return sorted({str(row[entry_col]) for row in data
                   if row[entry_col] and str(row[entry_col]).startswith("bmse")})


def _bruker_ts_ok(ts_ver: str, ts_min: float) -> bool:
    """TopSpin バージョン文字列が ts_min 以上かチェック (空文字列は通過)。"""
    if not ts_ver or ts_min <= 0:
        return True
    try:
        return float(ts_ver.split(".")[0] + "." + "".join(ts_ver.split(".")[1:])) >= ts_min
    except ValueError:
        return True


# ---------------------------------------------------------------------------
# スキャンメイン
# ---------------------------------------------------------------------------

def cmd_scan(args) -> list[dict]:
    print("=" * 60)
    print("BMRB: スキャン開始")
    print(f"  vendor   = {args.vendor or 'all'}")
    print(f"  nucleus  = {args.nucleus or 'all'}")
    print(f"  limit    = {args.limit}")
    print(f"  ts_min   = {args.ts_min}")
    print("=" * 60)

    entries = get_all_entries()
    if not entries:
        print("[ERROR] BMRB entry リストが空です。ネットワーク接続を確認してください。", file=sys.stderr)
        return []

    # bmse = 実験データ、bmst = 理論計算データ → bmse のみスキャン
    bmse_entries = [e for e in entries if e.startswith("bmse")]

    # 13C を対象とする場合は chemical_shift_search API で候補 entry を事前絞り込み
    if args.nucleus and args.nucleus.upper() == "13C":
        print("[INFO] BMRB chemical_shift_search API で 13C エントリを事前取得中...")
        c13_entries = get_13c_entry_ids()
        if c13_entries:
            # 13C シフトを持つ bmse エントリに絞る
            bmse_entries = [e for e in bmse_entries if e in set(c13_entries)]
            print(f"  13C エントリに絞り込み: {len(bmse_entries)} 件")
        else:
            print("  [WARN] chemical_shift_search API から結果を取得できませんでした。全エントリをスキャンします。")

    # 新しい entry から降順で見る (最新ほど高機能機器のデータを期待)
    entries_to_scan = list(reversed(bmse_entries))
    if args.limit:
        entries_to_scan = entries_to_scan[:args.limit * 3]  # フィルタ落ちを考慮

    print(f"対象 entry 数: {len(entries_to_scan)} (全 {len(entries)} 件)")

    candidates: list[dict] = []
    found_count = 0

    for i, entry_id in enumerate(entries_to_scan):
        if args.limit and found_count >= args.limit:
            break

        base_url = f"{BMRB_FTP}/{entry_id}"
        progress = f"[{i+1}/{len(entries_to_scan)}] {entry_id}"

        do_bruker = True  # デフォルトは両方スキャン
        do_varian = True

        # vendor フラグで絞り込み
        if args.vendor and args.vendor.lower() == "bruker":
            do_varian = False
        elif args.vendor and args.vendor.lower() == "varian":
            do_bruker = False

        found_here: list[dict] = []

        if do_bruker:
            b = scan_entry_bruker(entry_id, base_url, ts_min=args.ts_min,
                                  nucleus_filter=args.nucleus or "")
            found_here.extend(b)

        if do_varian:
            v = scan_entry_varian(entry_id, base_url)
            for item in v:
                nuc = item.get("nucleus", "").upper()
                if args.nucleus:
                    target = args.nucleus.upper()
                    # Varian 核種名は "C13", "H1" 等の表記が多い
                    if target == "13C" and not any(x in nuc for x in ("C13", "13C", "CARBON")):
                        continue
                    elif target == "1H" and not any(x in nuc for x in ("H1", "1H", "PROTON")):
                        continue
                found_here.append(item)

        if found_here:
            print(f"  {progress}: {len(found_here)} 件")
            for item in found_here:
                v = item.get("vendor", "")
                if v == "Bruker":
                    print(f"    Bruker TS={item.get('topspin','?')}  NUC1={item.get('nuc1','?')}"
                          f"  PULPROG={item.get('pulprog','?')}  BF1={item.get('bf1','?')} MHz")
                else:
                    print(f"    Varian  nucleus={item.get('nucleus','?')}  "
                          f"experiment={item.get('experiment','?')}  bf={item.get('bf','?')} MHz")
            candidates.extend(found_here)
            found_count += len(found_here)
        else:
            # 進捗を 10 件ごとに表示
            if (i + 1) % 10 == 0:
                print(f"  {progress}: スキップ中... (ヒット {found_count} 件)")

        time.sleep(0.1)  # Rate limit

    print(f"\n=== スキャン完了: {len(candidates)} 件 ===")

    # 保存
    os.makedirs(os.path.dirname(CANDIDATES_JSON), exist_ok=True)
    with open(CANDIDATES_JSON, "w", encoding="utf-8") as fh:
        json.dump(candidates, fh, indent=2, ensure_ascii=False)
    print(f"候補を保存: {CANDIDATES_JSON}")

    return candidates


# ---------------------------------------------------------------------------
# ダウンロードメイン
# ---------------------------------------------------------------------------

def next_registry_id(vendor: str, rows: list[dict]) -> str:
    """vendor に対応するレジストリ ID の次番号を返す。"""
    prefix = "B" if vendor == "Bruker" else "V"
    existing = [r["dataset_id"] for r in rows
                if r.get("dataset_id", "").startswith(prefix)
                and re.match(r"[A-Z]\d+$", r.get("dataset_id", ""))]
    if not existing:
        return f"{prefix}018" if prefix == "B" else f"{prefix}007"
    nums = []
    for eid in existing:
        try:
            nums.append(int(eid[1:]))
        except ValueError:
            pass
    return f"{prefix}{max(nums)+1:03d}"


def _clean_field(name: str) -> str:
    """フィールド名から BOM と余分なダブルクォートを除去する。"""
    return re.sub(r'[\ufeff"]+', "", name).strip()


def read_registry(path: str) -> tuple[list[str], list[dict]]:
    """registry CSV を読み込む。(fieldnames, rows) を返す。BOM・重複列対応。

    csv.reader 経由で読み込むことで BOM 埋め込みやフィールド名重複を安全に処理する。
    """
    if not os.path.exists(path):
        return [], []
    with open(path, newline="", encoding="utf-8") as fh:
        raw_rows = list(csv.reader(fh))
    if not raw_rows:
        return [], []

    raw_header = raw_rows[0]
    # 正規化: BOM・クォートを除去
    header = [_clean_field(f) for f in raw_header]
    # 重複フィールドは最初の出現のみ採用
    seen: set[str] = set()
    keep_idx: list[int] = []
    for i, f in enumerate(header):
        if f not in seen:
            seen.add(f)
            keep_idx.append(i)
    fieldnames = [header[i] for i in keep_idx]

    rows: list[dict] = []
    for row in raw_rows[1:]:
        d: dict[str, str] = {}
        for i in keep_idx:
            key = header[i]
            val = row[i] if i < len(row) else ""
            d[key] = val
        rows.append(d)
    return fieldnames, rows


def write_registry(path: str, fieldnames: list[str], rows: list[dict]) -> None:
    with open(path, "w", newline="", encoding="utf-8") as fh:
        writer = csv.DictWriter(fh, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)


def cmd_download(args, candidates: list[dict]) -> None:
    print("=" * 60)
    print("BMRB: ダウンロード開始")
    print(f"  vendor   = {args.vendor or 'all'}")
    print(f"  dry_run  = {args.dry_run}")
    print(f"  limit    = {args.limit}")
    print("=" * 60)

    if not candidates:
        cand_path = CANDIDATES_JSON
        if not os.path.exists(cand_path):
            print(f"[ERROR] 候補ファイルが見つかりません: {cand_path}", file=sys.stderr)
            print("  先に --scan を実行してください。", file=sys.stderr)
            sys.exit(1)
        with open(cand_path, encoding="utf-8") as fh:
            candidates = json.load(fh)
        print(f"候補ファイル読み込み: {len(candidates)} 件")

    # vendor フィルタ
    if args.vendor:
        candidates = [c for c in candidates
                      if c.get("vendor", "").lower() == args.vendor.lower()]
        print(f"vendor フィルタ後: {len(candidates)} 件")

    # nucleus フィルタ
    if args.nucleus:
        target = args.nucleus.upper()
        filtered = []
        for c in candidates:
            nuc = (c.get("nuc1", "") + c.get("nucleus", "")).strip().upper()
            nuc = nuc.strip("<>")
            if target == "13C" and any(x in nuc for x in ("13C", "C13", "CARBON")):
                filtered.append(c)
            elif target == "1H" and any(x in nuc for x in ("1H", "H1", "PROTON")):
                filtered.append(c)
            else:
                filtered.append(c)  # 核種不明は通過
        candidates = filtered
        print(f"nucleus フィルタ後: {len(candidates)} 件")

    # 既存レジストリ読み込み
    fieldnames, rows = read_registry(REGISTRY_CSV)
    registered_urls = {r.get("notes", "") for r in rows}  # notes に URL を入れる

    dl_count = 0
    reg_count = 0

    for cand in candidates:
        if args.limit and dl_count >= args.limit:
            break

        entry_id = cand["entry_id"]
        vendor   = cand["vendor"]
        data_url = cand["data_url"]

        # 重複チェック
        if data_url in registered_urls:
            print(f"  SKIP (已登録): {entry_id} {data_url}")
            continue

        print(f"\n  [{vendor}] {entry_id}")
        print(f"  URL: {data_url}")

        if vendor == "Bruker":
            dest_dir = os.path.join(OUT_BASE, "bmrb_bruker", entry_id)
            files_to_dl = ["acqus", "fid"]
            optional_files = ["acqp", "procs", "pdata"]
        else:
            dest_dir = os.path.join(OUT_BASE, "bmrb_varian", entry_id)
            files_to_dl = ["procpar", "fid"]
            optional_files = []

        if args.dry_run:
            print(f"  [dry-run] → {dest_dir}")
            for fname in files_to_dl:
                print(f"    {data_url}/{fname}")
            dl_count += 1
            continue

        # ダウンロード実行
        success = True
        for fname in files_to_dl:
            src = f"{data_url}/{fname}"
            dst = os.path.join(dest_dir, fname)
            if os.path.exists(dst):
                print(f"    EXIST: {fname}")
                continue
            ok = download_file(src, dst)
            if not ok and fname in ("acqus", "procpar", "fid"):
                print(f"    [ERROR] 必須ファイル {fname} の取得に失敗")
                success = False
                break
            print(f"    OK: {fname} → {dst}")

        if not success:
            continue

        dl_count += 1

        # registry に追加
        if not args.skip_register:
            new_id = next_registry_id(vendor, rows)

            # パラメータ取得
            if vendor == "Bruker":
                nucleus   = cand.get("nuc1", "").strip("<>") or "?"
                bf_str    = cand.get("bf1", "")
                sw_str    = cand.get("swh", "")
                softver   = f"TopSpin {cand.get('topspin', '?')}"
                experiment = cand.get("pulprog", "")
                instrum   = cand.get("instrum", "") or "Bruker"
            else:
                nucleus   = cand.get("nucleus", "") or "?"
                # Varian tn 例: "C13" → "13C"
                if nucleus.upper() in ("C13", "CARBON"):
                    nucleus = "13C"
                elif nucleus.upper() in ("H1", "PROTON"):
                    nucleus = "1H"
                bf_str     = str(cand.get("bf", ""))
                sw_str     = str(cand.get("sw_hz", ""))
                softver    = "VnmrJ"
                experiment = cand.get("experiment", "")
                instrum    = cand.get("instrument", "") or "Varian"

            rel_path = dest_dir.replace("\\", "/")

            new_row = {
                "dataset_id":       new_id,
                "vendor":           vendor,
                "instrument":       instrum,
                "software_version": softver,
                "nucleus":          nucleus,
                "experiment":       experiment,
                "dim":              "1",
                "source_dataset":   f"BMRB:{entry_id}",
                "rel_path":         rel_path,
                "status":           "pending",
                "notes":            data_url,
            }

            # fieldnames に不足列があれば追加
            for k in new_row:
                if k not in fieldnames:
                    fieldnames.append(k)

            rows.append(new_row)
            if not args.dry_run:
                write_registry(REGISTRY_CSV, fieldnames, rows)
                registered_urls.add(data_url)
            print(f"  Registry: {new_id} → {status_display(new_row)}")
            reg_count += 1

    print(f"\n=== ダウンロード完了: {dl_count} 件 / Registry 追加: {reg_count} 件 ===")


def status_display(row: dict) -> str:
    return (f"{row.get('vendor','?')} {row.get('nucleus','?')} "
            f"{row.get('experiment','?')} [{row.get('status','?')}]")


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------

def build_parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(
        description="BMRB metabolomics NMR 生データ取得ツール",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=__doc__.split("\n使い方:")[1].split("\nBMRB")[0].strip()
    )
    ap.add_argument("--scan",     action="store_true", help="BMRB entry をスキャンして candidates JSON を作成")
    ap.add_argument("--download", action="store_true", help="candidates からダウンロード + registry 登録")
    ap.add_argument("--vendor",   choices=["bruker", "varian", "all"], default=None,
                    help="対象ベンダー (省略時=all)")
    ap.add_argument("--nucleus",  default=None, help="核種フィルタ (例: 13C, 1H)")
    ap.add_argument("--limit",    type=int, default=None,
                    help="最大取得件数 (scan=スキャン候補上限, download=DL上限)")
    ap.add_argument("--ts-min",   type=float, default=0.0,
                    help="Bruker: 最低 TopSpin バージョン (例: 3.0, 4.0)")
    ap.add_argument("--dry-run",  action="store_true", help="DL せずに対象を表示するのみ")
    ap.add_argument("--skip-register", action="store_true", help="registry への登録をスキップ")
    return ap


def main():
    ap = build_parser()
    args = ap.parse_args()

    if not args.scan and not args.download:
        ap.print_help()
        print("\n[INFO] --scan または --download を指定してください。", file=sys.stderr)
        sys.exit(1)

    candidates: list[dict] = []

    if args.scan:
        candidates = cmd_scan(args)

    if args.download:
        cmd_download(args, candidates)


if __name__ == "__main__":
    main()
