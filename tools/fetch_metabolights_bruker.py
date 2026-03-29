"""MetaboLights から Bruker NMR raw データを取得するスクリプト。

目的:
  - TopSpin 4.x の 1H zg/noesypr1d データ (最優先ギャップ)
  - presat (zgpr/zg30pr) データ
  - 13C zg データ (G3/G4 ギャップ解消)
  - acqus + fid が存在するディレクトリのみダウンロード

使い方:
  python tools/fetch_metabolights_bruker.py --scan          # スタディ候補をスキャン
  python tools/fetch_metabolights_bruker.py --download      # 候補からダウンロード
  python tools/fetch_metabolights_bruker.py --scan --limit 50
  python tools/fetch_metabolights_bruker.py --scan --nucleus 13C --limit 200
  python tools/fetch_metabolights_bruker.py --download --nucleus 13C --register
  python tools/fetch_metabolights_bruker.py --scan --nucleus 13C --dry-run  # ヒット確認のみ

改修履歴:
  2026-03-22: --nucleus 13C フィルタ + ##$NUC1 パース + registry 登録機能追加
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
from datetime import datetime

HEADERS = {"Accept": "application/json", "User-Agent": "Mozilla/5.0 NMR-collector"}
FTP_BASE = "https://ftp.ebi.ac.uk/pub/databases/metabolights/studies/public"
API_BASE = "https://www.ebi.ac.uk/metabolights/ws/studies"
OUT_DIR = "data/external"
SCAN_RESULT = "data/list/metabolights_bruker_candidates.json"
REGISTRY_CSV = "data/list/dataset_registry.csv"

# Bruker NMR を示すキーワード
BRUKER_KEYWORDS = re.compile(r"bruker|avance|ascend|neo\b", re.IGNORECASE)
# Bruker 質量分析計 (NMR ではない) — これにマッチかつ NMR_INSTRUMENT_RE にミスマッチなら MS と判定
BRUKER_MS_RE = re.compile(
    r"microtof|microtof-q|esquire|daltonics|solarix|qtof|autoflex|ultraflextreme"
    r"|impact|compactHD",
    re.IGNORECASE,
)
# NMR 機器の明示的キーワード (instrument 名に含まれれば NMR と判定)
NMR_INSTRUMENT_RE = re.compile(
    r"avance|neo\b|drx\b|dpx\b|amx\b|dmx\b|ux\b|av\d|aviii|nmr.*spectrometer"
    r"|spectrometer.*nmr|\bnmr\b|ascend|ultrashield|zspec",
    re.IGNORECASE,
)
# Bruker 賠量分析計 (阿注意: NMR ではない)
# これにマッチした場合は Bruker NMR ではなく MS と判定
BRUKER_MS_RE = re.compile(
    r"microtof|microtof-q|esquire|daltonics|solarix|qtof|autoflex|ultraflextreme"
    r"|impact|compact.*hd",
    re.IGNORECASE,
)
# NMR 機器の明示的キーワード (instrument 名に含まれれば NMR と判定)
NMR_INSTRUMENT_RE = re.compile(
    r"avance|neo\b|drx\b|dpx\b|amx\b|drx|dmx\b|ux\b|av\d|aviii|nmr.*spectrometer"
    r"|spectrometer.*nmr|\bnmr\b|ascend|ultrashield|zspec",
    re.IGNORECASE,
)
# presat 系パルスプログラム
PRESAT_PULPROG = re.compile(r"zgpr|zg30pr|noesypr1d|noesygppr1d|presat", re.IGNORECASE)
# TopSpin バージョン抽出
TOPSPIN_RE = re.compile(r"##\$TOPSPIN\s*=\s*<?\s*([\d.]+)")
# NUC1 抽出 (##$NUC1= <13C> または ##$NUC1= 13C)
NUC1_RE = re.compile(r"##\$NUC1\s*=\s*<?([^>\n]+)>?")
# INSTRUM 抽出
INSTRUM_RE = re.compile(r"##\$INSTRUM\s*=\s*<([^>]*)>")
# BF1 (基本周波数 MHz)
BF1_RE = re.compile(r"##\$BF1\s*=\s*([\d.]+)")
# SW_h (sweep width Hz)
SWH_RE = re.compile(r"##\$SW_h\s*=\s*([\d.]+)")
# TD (time domain points)
TD_RE = re.compile(r"##\$TD\s*=\s*(\d+)")
# PULPROG
PULPROG_RE = re.compile(r"##\$PULPROG\s*=\s*<([^>]*)>")

# 核種シノニム (assay Label 列のオントロジー表記も対応)
NUCLEUS_SYNONYMS = {
    "13C": re.compile(r"13c\b|carbon.?13|13carbon|carbon-13", re.IGNORECASE),
    "1H":  re.compile(r"1h\b|proton\b|hydrogen.?1", re.IGNORECASE),
    "31P": re.compile(r"31p\b|phosphorus.?31", re.IGNORECASE),
    "19F": re.compile(r"19f\b|fluorine.?19", re.IGNORECASE),
}


def get_url(url, timeout=20, retries=2):
    """URL を取得。JSON なら decode、それ以外は bytes を返す。"""
    for attempt in range(retries + 1):
        try:
            req = urllib.request.Request(url, headers=HEADERS)
            with urllib.request.urlopen(req, timeout=timeout) as r:
                raw = r.read()
                ctype = r.headers.get("Content-Type", "")
                if "json" in ctype:
                    return json.loads(raw)
                return raw
        except (urllib.error.URLError, TimeoutError, OSError) as e:
            if attempt < retries:
                time.sleep(2 * (attempt + 1))
            else:
                raise
    return None


def get_all_study_ids(max_id=None):
    """MetaboLights の全スタディ ID を取得。max_id 指定時は MTBLS{max_id} 以下のみ返す。"""
    data = get_url(f"{API_BASE}")
    all_ids = data.get("content", [])
    if max_id is not None:
        all_ids = [s for s in all_ids
                   if re.sub(r"\D", "", s).isdigit()
                   and int(re.sub(r"\D", "", s)) <= max_id]
    return all_ids


def get_assay_info(study_id):
    """スタディの assay ファイルから NMR 機器情報を取得。"""
    try:
        data = get_url(f"{API_BASE}/{study_id}/files?include_raw_data=true")
    except Exception:
        return None

    files = data.get("study", [])
    assay_files = [
        f["file"]
        for f in files
        if not f.get("directory", False) and "assay" in f.get("file", "").lower() and "nmr" in f.get("file", "").lower()
    ]
    if not assay_files:
        # NMR が名前にない場合は assay ファイル全体を試す
        assay_files = [
            f["file"]
            for f in files
            if not f.get("directory", False) and f.get("file", "").startswith("a_") and f.get("file", "").endswith(".txt")
        ]

    for af in assay_files:
        try:
            url = f"{FTP_BASE}/{study_id}/{af}"
            content = get_url(url, timeout=15)
            if isinstance(content, bytes):
                content = content.decode("utf-8", errors="replace")
            return {"assay_file": af, "content": content}
        except Exception:
            continue
    return None


def parse_assay_for_bruker(assay_content):
    """assay ファイルの内容から Bruker 機器情報を抽出。"""
    lines = assay_content.strip().split("\n")
    if len(lines) < 2:
        return None

    header = lines[0].split("\t")
    # Instrument 列を探す
    inst_cols = [i for i, h in enumerate(header) if "instrument" in h.lower()]
    # Pulse sequence 列を探す
    pulse_cols = [i for i, h in enumerate(header) if "pulse" in h.lower() and "sequence" in h.lower()]
    # Free Induction Decay Data File 列
    fid_cols = [i for i, h in enumerate(header) if "free induction" in h.lower() or "raw" in h.lower()]

    if not inst_cols:
        return None

    # Label 列 (核種オントロジー) を探す
    label_cols = [i for i, h in enumerate(header)
                  if h.strip().lower() == "label" or "nmr nucleus" in h.lower()]

    result = {
        "is_bruker": False,
        "instruments": set(),
        "pulse_sequences": set(),
        "raw_files": set(),
        "assay_nuclei": set(),
    }

    for line in lines[1:]:
        cols = line.split("\t")
        for ic in inst_cols:
            if ic >= len(cols):
                continue
            inst_val = cols[ic].strip()
            if not BRUKER_KEYWORDS.search(inst_val):
                continue
            # 質量分析計を除外: BRUKER_MS_RE にマッチ かつ NMR_INSTRUMENT_RE にミスマッチ
            is_ms  = bool(BRUKER_MS_RE.search(inst_val))
            is_nmr = bool(NMR_INSTRUMENT_RE.search(inst_val))
            if is_ms and not is_nmr:
                continue  # Bruker MS と判定してスキップ
            result["is_bruker"] = True
            result["instruments"].add(inst_val)
        for pc in pulse_cols:
            if pc < len(cols) and cols[pc].strip():
                result["pulse_sequences"].add(cols[pc].strip())
        for fc in fid_cols:
            if fc < len(cols) and cols[fc].strip():
                result["raw_files"].add(cols[fc].strip())
        for lc in label_cols:
            if lc < len(cols) and cols[lc].strip():
                label_val = cols[lc].strip()
                # 核種シノニムに一致すれば正規化して記録
                for nuc_key, nuc_re in NUCLEUS_SYNONYMS.items():
                    if nuc_re.search(label_val):
                        result["assay_nuclei"].add(nuc_key)
                        break
                else:
                    result["assay_nuclei"].add(label_val)

    # Convert sets to lists for JSON
    result["instruments"] = list(result["instruments"])
    result["pulse_sequences"] = list(result["pulse_sequences"])
    result["raw_files"] = list(result["raw_files"])
    result["assay_nuclei"] = list(result["assay_nuclei"])
    return result


def parse_acqus_info(content):
    """acqus テキストから TopSpin バージョン・NUC1・計測パラメータを抽出。"""
    ts_ver = "unknown"
    m = TOPSPIN_RE.search(content)
    if m:
        ts_ver = m.group(1)

    nuc1 = ""
    m2 = NUC1_RE.search(content)
    if m2:
        nuc1 = m2.group(1).strip().lstrip("<").rstrip(">")

    instrum = ""
    m3 = INSTRUM_RE.search(content)
    if m3:
        instrum = m3.group(1).strip()

    bf1 = None
    m4 = BF1_RE.search(content)
    if m4:
        try:
            bf1 = float(m4.group(1))
        except ValueError:
            pass

    sw_hz = None
    m5 = SWH_RE.search(content)
    if m5:
        try:
            sw_hz = float(m5.group(1))
        except ValueError:
            pass

    td = None
    m6 = TD_RE.search(content)
    if m6:
        try:
            td = int(m6.group(1))
        except ValueError:
            pass

    pulprog = ""
    m7 = PULPROG_RE.search(content)
    if m7:
        pulprog = m7.group(1).strip()

    return {
        "topspin_version": ts_ver,
        "nuc1": nuc1,
        "instrum": instrum,
        "bf1": bf1,
        "sw_hz": sw_hz,
        "td": td,
        "pulprog": pulprog,
    }


def check_acqus_info(study_id, raw_folder):
    """FTP 経由で acqus をダウンロードし TopSpin バージョン・NUC1・計測パラメータを返す。"""
    candidates = [
        f"{FTP_BASE}/{study_id}/{raw_folder}/acqus",
        f"{FTP_BASE}/{study_id}/FILES/{raw_folder}/acqus",
    ]
    for url in candidates:
        try:
            content = get_url(url, timeout=10)
            if isinstance(content, bytes):
                content = content.decode("utf-8", errors="replace")
            return parse_acqus_info(content)
        except Exception:
            continue
    return None


def check_acqus_topspin(study_id, raw_folder):
    """後方互換のラッパー。TopSpin バージョン文字列を返す。"""
    info = check_acqus_info(study_id, raw_folder)
    return info["topspin_version"] if info else None


def list_ftp_dir(study_id, subpath=""):
    """FTP ディレクトリの内容をリスト。"""
    path = f"{subpath}/" if subpath else ""
    url = f"{API_BASE}/{study_id}/files?include_raw_data=true"
    try:
        data = get_url(url)
        return data.get("study", [])
    except Exception:
        return []


def find_bruker_dirs_in_study(study_id, all_subdirs=False):
    """スタディ内の Bruker 測定ディレクトリ (acqus+fid が存在) を探す。

    Parameters
    ----------
    all_subdirs : bool
        True の場合、各サンプルディレクトリの番号付きサブディレクトリを全件返す。
        False (デフォルト) の場合は各サンプルにつき最初の1件のみ。
    """
    results = []

    # FTP でファイル一覧を HTML から解析
    url = f"{FTP_BASE}/{study_id}/FILES/"
    try:
        content = get_url(url, timeout=15)
        if isinstance(content, bytes):
            content = content.decode("utf-8", errors="replace")
    except Exception:
        return results

    # HTMLからリンクを抽出
    links = re.findall(r'href="([^"]+)"', content)
    # ディレクトリ (末尾/) を探す
    dirs = [l.rstrip("/") for l in links if l.endswith("/") and not l.startswith("..") and not l.startswith("/")]

    for d in dirs[:20]:  # 最大20サンプル
        # ディレクトリ内のファイル一覧
        sub_url = f"{FTP_BASE}/{study_id}/FILES/{d}/"
        try:
            sub_content = get_url(sub_url, timeout=10)
            if isinstance(sub_content, bytes):
                sub_content = sub_content.decode("utf-8", errors="replace")
        except Exception:
            continue

        sub_links = re.findall(r'href="([^"]+)"', sub_content)
        sub_names = [l.rstrip("/") for l in sub_links if not l.startswith("..") and not l.startswith("/")]

        # Bruker ディレクトリ: acqus と fid が同一ディレクトリに存在
        if "acqus" in sub_names and "fid" in sub_names:
            results.append({"dir": d, "path": f"FILES/{d}"})
        else:
            # 番号付きサブディレクトリを探す (e.g., 10/, 11/ -- Bruker exp番号)
            num_dirs = sorted([n for n in sub_names if n.rstrip("/").isdigit()],
                              key=lambda x: int(x))
            found_in_d = False
            for nd in num_dirs[:10]:  # 最大10件チェック (複数実験対応)
                nd_url = f"{FTP_BASE}/{study_id}/FILES/{d}/{nd}/"
                try:
                    nd_content = get_url(nd_url, timeout=10)
                    if isinstance(nd_content, bytes):
                        nd_content = nd_content.decode("utf-8", errors="replace")
                except Exception:
                    continue
                nd_links = re.findall(r'href="([^"]+)"', nd_content)
                nd_names = [l.rstrip("/") for l in nd_links if not l.startswith("..") and not l.startswith("/")]
                if "acqus" in nd_names and "fid" in nd_names:
                    results.append({"dir": f"{d}/{nd}", "path": f"FILES/{d}/{nd}"})
                    found_in_d = True
                    if not all_subdirs:
                        break  # 1サンプル見つかればOK (標準モード)

    return results


def download_bruker_dir(study_id, ftp_path, dest_base):
    """Bruker 測定ディレクトリの acqus + fid をダウンロード。"""
    essential = ["acqus", "fid"]
    optional = ["pulseprogram", "format.temp"]
    all_files = essential + optional

    dir_name = ftp_path.replace("/", "_").replace("FILES_", "")
    dest = os.path.join(dest_base, dir_name)
    os.makedirs(dest, exist_ok=True)

    downloaded = []
    for fname in all_files:
        url = f"{FTP_BASE}/{study_id}/{ftp_path}/{fname}"
        dest_file = os.path.join(dest, fname)
        if os.path.exists(dest_file):
            downloaded.append(fname)
            continue
        try:
            content = get_url(url, timeout=30, retries=1)
            if isinstance(content, bytes):
                with open(dest_file, "wb") as f:
                    f.write(content)
            else:
                with open(dest_file, "w", encoding="utf-8") as f:
                    f.write(str(content))
            size = os.path.getsize(dest_file)
            print(f"    {fname}: {size:,} bytes")
            downloaded.append(fname)
        except Exception:
            if fname in essential:
                print(f"    SKIP {fname}: not found")
                return None
    return dest


def scan_studies(study_ids, limit=100, nucleus_filter=None, dry_run=False):
    """Studies をスキャンして Bruker NMR データを持つものを特定。

    Parameters
    ----------
    nucleus_filter : str or None
        指定した場合 (例: '13C')、acqus の ##$NUC1 がマッチするエントリのみ保持。
    dry_run : bool
        True の場合、FTPダウンロードは省略してアッセイ情報のみ収集。
    """
    candidates = []
    scanned = 0
    nuc_re = NUCLEUS_SYNONYMS.get(nucleus_filter) if nucleus_filter else None

    for sid in study_ids:
        if scanned >= limit:
            break

        print(f"[{scanned+1}/{limit}] {sid}...", end=" ", flush=True)
        assay = get_assay_info(sid)
        if not assay:
            print("no assay")
            scanned += 1
            time.sleep(0.3)
            continue

        info = parse_assay_for_bruker(assay["content"])
        if not info or not info["is_bruker"]:
            print("not Bruker")
            scanned += 1
            time.sleep(0.3)
            continue

        has_presat = any(PRESAT_PULPROG.search(ps) for ps in info.get("pulse_sequences", []))
        assay_nuclei = info.get("assay_nuclei", [])

        # アッセイレベルの核種フィルタ (ヒントのみ — acqus で最終確認)
        if nucleus_filter and assay_nuclei:
            if not any((nuc_re.search(n) if nuc_re else False) or n == nucleus_filter
                       for n in assay_nuclei):
                print(f"skip (assay nucleus mismatch: {assay_nuclei})")
                scanned += 1
                time.sleep(0.3)
                continue

        print(f"BRUKER instruments={info['instruments'][:2]} pulseseq={info['pulse_sequences'][:3]} "
              f"nuclei={assay_nuclei} presat={has_presat}")

        # Bruker ディレクトリを探す
        if dry_run:
            bruker_dirs = []
            acqus_info = None
            print(f"  -> [dry-run] skipping FTP dir scan")
        else:
            # nucleus_filter 指定時は全サブディレクトリを検索して 13C dir を探す
            bruker_dirs = find_bruker_dirs_in_study(sid, all_subdirs=bool(nucleus_filter))
            if bruker_dirs:
                # NUC1 フィルタが有効な場合 → 各 dir の acqus NUC1 を確認してフィルタ
                if nucleus_filter:
                    matching_dirs = []
                    for bd in bruker_dirs[:10]:  # 最大10件チェック
                        ai = check_acqus_info(sid, bd["path"])
                        nuc1_val = (ai or {}).get("nuc1", "")
                        if nuc1_val and (nuc_re.search(nuc1_val) if nuc_re else nuc1_val == nucleus_filter):
                            bd["acqus_info"] = ai
                            matching_dirs.append(bd)
                    if not matching_dirs:
                        all_nuc1 = [(bd["path"].split("/")[-1],
                                     (check_acqus_info(sid, bd["path"]) or {}).get("nuc1", "?"))
                                    for bd in bruker_dirs[:3]]
                        print(f"  -> No {nucleus_filter} dirs found (sampled: {all_nuc1[:3]})")
                        scanned += 1
                        time.sleep(0.5)
                        continue
                    bruker_dirs = matching_dirs
                    acqus_info = bruker_dirs[0].get("acqus_info")
                else:
                    # nucleus_filter なし → 最初の dir だけ確認
                    acqus_info = check_acqus_info(sid, bruker_dirs[0]["path"])

                ts_ver = (acqus_info or {}).get("topspin_version", "unknown")
                nuc1   = (acqus_info or {}).get("nuc1", "")
                print(f"  -> {len(bruker_dirs)} Bruker dirs found, TopSpin={ts_ver}, NUC1={nuc1!r}")
            else:
                acqus_info = None
                print(f"  -> No Bruker dirs with acqus+fid found in FTP")

        ts_ver = (acqus_info or {}).get("topspin_version") or None
        nuc1   = (acqus_info or {}).get("nuc1") or ""

        candidates.append({
            "study_id": sid,
            "instruments": info["instruments"],
            "pulse_sequences": info["pulse_sequences"],
            "assay_nuclei": assay_nuclei,
            "has_presat": has_presat,
            "bruker_dirs": len(bruker_dirs),
            "bruker_dir_samples": bruker_dirs[:3],
            "topspin_version": ts_ver,
            "nuc1": nuc1,
        })

        scanned += 1
        time.sleep(0.5)

    return candidates


def _next_dataset_id(vendor_prefix, registry_path):
    """レジストリ CSV から次の dataset_id を生成する (例: B016)。"""
    if not os.path.exists(registry_path):
        return f"{vendor_prefix}001"
    ids = []
    with open(registry_path, newline="", encoding="utf-8") as f:
        for row in csv.DictReader(f):
            did = row.get("dataset_id", "")
            if did.startswith(vendor_prefix):
                try:
                    ids.append(int(did[len(vendor_prefix):]))
                except ValueError:
                    pass
    nxt = max(ids, default=0) + 1
    return f"{vendor_prefix}{nxt:03d}"


def register_bruker_entry(dataset_id, rel_path, acqus_info, study_id, registry_path):
    """dataset_registry.csv に Bruker エントリを追記する。"""
    ts = acqus_info or {}
    ts_ver_str = ts.get("topspin_version") or "unknown"
    nuc1 = ts.get("nuc1") or "1H"
    pulprog = ts.get("pulprog") or "unknown"
    instrum = ts.get("instrum") or "Bruker"
    bf1 = ts.get("bf1")
    sw_hz = ts.get("sw_hz")
    td = ts.get("td")

    notes_parts = [f"{study_id}"]
    if bf1:
        notes_parts.append(f"BF1={bf1:.2f}MHz")
    if sw_hz:
        notes_parts.append(f"SW_h={sw_hz:.1f}Hz")
    if td:
        notes_parts.append(f"TD={td}")

    row = {
        "dataset_id": dataset_id,
        "vendor": "Bruker",
        "instrument": instrum or f"Bruker_{nuc1}",
        "software_version": f"TopSpin_{ts_ver_str}",
        "nucleus": nuc1,
        "experiment": pulprog,
        "dim": "1",
        "source_dataset": study_id,
        "rel_path": rel_path,
        "status": "pending",
        "notes": " ".join(notes_parts),
    }

    fieldnames = [
        "dataset_id", "vendor", "instrument", "software_version",
        "nucleus", "experiment", "dim", "source_dataset",
        "rel_path", "status", "notes",
    ]
    file_exists = os.path.exists(registry_path)
    with open(registry_path, "a", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        if not file_exists:
            writer.writeheader()
        writer.writerow(row)
    return row


def download_from_candidates(candidates_file, max_per_study=2,
                             nucleus_filter=None, do_register=False):
    """候補ファイルからデータをダウンロード。

    Parameters
    ----------
    nucleus_filter : str or None
        指定時 (例: '13C')、nuc1 がマッチするエントリのみダウンロード。
    do_register : bool
        True の場合、ダウンロード後に dataset_registry.csv へ登録。
    """
    with open(candidates_file) as f:
        candidates = json.load(f)

    nuc_re = NUCLEUS_SYNONYMS.get(nucleus_filter) if nucleus_filter else None
    total_downloaded = 0
    registered = []

    for cand in candidates:
        sid = cand["study_id"]
        ts_ver = cand.get("topspin_version", "")
        n_dirs = cand.get("bruker_dirs", 0)
        cand_nuc1 = cand.get("nuc1", "")

        if n_dirs == 0:
            continue

        # 選択条件: TS4.x / presat / 13C (nucleus_filter 指定時)
        is_ts4     = ts_ver and str(ts_ver).startswith("4")
        is_presat  = cand.get("has_presat", False)
        is_nucleus = False
        if nucleus_filter and cand_nuc1:
            is_nucleus = bool(nuc_re.search(cand_nuc1) if nuc_re else cand_nuc1 == nucleus_filter)

        if not is_ts4 and not is_presat and not is_nucleus:
            continue

        tag = ""
        if is_ts4:
            tag += "_ts4"
        if is_presat:
            tag += "_presat"
        if is_nucleus and nucleus_filter:
            tag += f"_{nucleus_filter.replace(' ', '')}"

        dest_base = os.path.join(OUT_DIR, f"{sid}_bruker{tag}")
        print(f"\n=== {sid} (TopSpin {ts_ver}, NUC1={cand_nuc1!r}, presat={is_presat}) ===")

        # ディレクトリを探して取得
        # nucleus_filter 指定時は all_subdirs=True で全 dirs を取得し NUC1 でフィルタ
        bruker_dirs = find_bruker_dirs_in_study(sid, all_subdirs=bool(nucleus_filter))
        if nucleus_filter and bruker_dirs:
            nuc_re_dl = NUCLEUS_SYNONYMS.get(nucleus_filter)
            filtered = []
            for bd in bruker_dirs:
                ai = check_acqus_info(sid, bd["path"])
                n1 = (ai or {}).get("nuc1", "")
                if n1 and (nuc_re_dl.search(n1) if nuc_re_dl else n1 == nucleus_filter):
                    bd["acqus_info"] = ai
                    filtered.append(bd)
            bruker_dirs = filtered
        count = 0
        for bd in bruker_dirs:
            if count >= max_per_study:
                break
            print(f"  Downloading: {bd['path']}")
            local_dir = download_bruker_dir(sid, bd["path"], dest_base)
            if local_dir:
                count += 1
                total_downloaded += 1

                if do_register:
                    # acqus を再読み込みして詳細パラメータ取得
                    acqus_path = os.path.join(local_dir, "acqus")
                    ai = None
                    if os.path.exists(acqus_path):
                        with open(acqus_path, encoding="utf-8", errors="replace") as af:
                            ai = parse_acqus_info(af.read())
                    did = _next_dataset_id("B", REGISTRY_CSV)
                    rel = local_dir.replace("\\", "/")
                    row = register_bruker_entry(did, rel, ai, sid, REGISTRY_CSV)
                    registered.append(row)
                    print(f"    Registered: {did} ({row['nucleus']} {row['experiment']})")
            time.sleep(0.3)

    print(f"\n=== Total downloaded: {total_downloaded} directories ===")
    if do_register:
        print(f"=== Registered: {len(registered)} entries ===")
    return total_downloaded


def main():
    parser = argparse.ArgumentParser(description="MetaboLights Bruker NMR data fetcher")
    parser.add_argument("--scan", action="store_true", help="Scan studies for Bruker NMR data")
    parser.add_argument("--download", action="store_true", help="Download from scan results")
    parser.add_argument("--limit", type=int, default=100, help="Max studies to scan (default: 100)")
    parser.add_argument("--recent-first", action="store_true", default=True, help="Scan recent studies first (likely TS4.x)")
    parser.add_argument("--out", default=SCAN_RESULT, help="Scan result output file")
    parser.add_argument("--max-per-study", type=int, default=3, help="Max dirs to download per study")
    parser.add_argument("--nucleus", default=None,
                        help="核種フィルタ (例: 13C, 1H)。scan では acqus の ##$NUC1 で絞り込み")
    parser.add_argument("--register", action="store_true",
                        help="ダウンロード後に dataset_registry.csv へ自動登録")
    parser.add_argument("--dry-run", action="store_true",
                        help="スキャン時に FTP ディレクトリ探索を省略してヒット数のみ確認")
    parser.add_argument("--max-id", type=int, default=None,
                        help="スキャン対象を MTBLS{max-id} 以下に限定 (例: 2500 おすすめ)")
    parser.add_argument("--oldest-first", dest="recent_first", action="store_false",
                        help="MTBLS番号の小さい方からスキャン (--recent-first を無効化)")
    args = parser.parse_args()

    if not args.scan and not args.download:
        parser.print_help()
        return

    # nucleus フィルタを指定した場合は出力ファイル名を自動調整
    out_file = args.out
    if args.nucleus and out_file == SCAN_RESULT:
        base, ext = os.path.splitext(out_file)
        out_file = f"{base}_{args.nucleus.replace(' ', '')}{ext}"

    if args.scan:
        nuc_label = f" (nucleus={args.nucleus})" if args.nucleus else ""
        print(f"=== Scanning MetaboLights for Bruker NMR studies{nuc_label} ===\n")
        all_ids = get_all_study_ids(max_id=args.max_id)
        print(f"Total studies: {len(all_ids)}")

        # 番号でソート (大きい=新しい方が TopSpin 4.x の確率高)
        if args.recent_first:
            all_ids.sort(key=lambda s: int(re.sub(r"\D", "", s) or "0"), reverse=True)

        candidates = scan_studies(all_ids, limit=args.limit,
                                  nucleus_filter=args.nucleus,
                                  dry_run=args.dry_run)

        os.makedirs(os.path.dirname(out_file) or ".", exist_ok=True)
        with open(out_file, "w", encoding="utf-8") as f:
            json.dump(candidates, f, indent=2, ensure_ascii=False)
        print(f"\n=== Scan complete: {len(candidates)} Bruker candidates saved to {out_file} ===")

        # サマリ表示
        ts4    = [c for c in candidates if (c.get("topspin_version") or "").startswith("4")]
        ts3    = [c for c in candidates if (c.get("topspin_version") or "").startswith("3")]
        presat = [c for c in candidates if c.get("has_presat")]
        nuc_match = [c for c in candidates if args.nucleus and
                     (nuc_re := NUCLEUS_SYNONYMS.get(args.nucleus)) and
                     (nuc_re.search(c.get("nuc1", "")) or nuc_re.search(" ".join(c.get("assay_nuclei", []))))]
        with_dirs = [c for c in candidates if c.get("bruker_dirs", 0) > 0]
        print(f"  TopSpin 4.x: {len(ts4)}")
        print(f"  TopSpin 3.x: {len(ts3)}")
        print(f"  presat: {len(presat)}")
        if args.nucleus:
            print(f"  {args.nucleus} match: {len(nuc_match)}")
        print(f"  With raw dirs: {len(with_dirs)}")

    if args.download:
        if not os.path.exists(out_file):
            print(f"Error: Scan result not found: {out_file}")
            print("Run --scan first.")
            return
        download_from_candidates(out_file, max_per_study=args.max_per_study,
                                 nucleus_filter=args.nucleus,
                                 do_register=args.register)


if __name__ == "__main__":
    main()
