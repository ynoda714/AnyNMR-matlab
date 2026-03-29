"""MetaboLights をスキャンして Varian/Agilent NMR スタディ (13C / DD2 含む) を特定する。

使い方:
  # ドライラン: MTBLS1-2500 から全 Varian スタディをスキャン
  python tools/scan_metabolights_varian.py --dry-run

  # 13C に絞ってスキャン
  python tools/scan_metabolights_varian.py --nucleus 13C --dry-run

  # DD2/VNMRS 機種のみ
  python tools/scan_metabolights_varian.py --instrument DD2 VNMRS --dry-run

  # ダウンロードまで実行 (procpar + fid を data/external/ へ保存)
  python tools/scan_metabolights_varian.py --nucleus 13C --download --limit 4

改修履歴:
  2026-03-22: 完全リライト — MTBLS2500+ / DD2・13C フィルタ / assay ファイルベース検出 / CLI 追加
"""

import argparse
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request

HEADERS = {"Accept": "application/json", "User-Agent": "Mozilla/5.0 NMR-collector"}
API_BASE = "https://www.ebi.ac.uk/metabolights/ws/studies"
FTP_BASE = "https://ftp.ebi.ac.uk/pub/databases/metabolights/studies/public"
CANDIDATES_JSON = "data/list/metabolights_varian_candidates.json"

# Varian/Agilent 機器キーワード (大文字小文字不問)
VARIAN_INSTRUMENT_RE = re.compile(
    r"\bvarian\b|\bvnmrs\b|\bvnmrj\b|\binova\b|\bdd2\b|\b(agilent\s*(nmr|400|500|600|700|800|mr))\b",
    re.IGNORECASE,
)

# 核種キーワード (MetaboLights assay Label 列の ontology 表記も網羅)
NUCLEUS_SYNONYMS = {
    "13C": re.compile(r"13c\b|carbon.?13|13carbon|carbon-13\s*atom", re.IGNORECASE),
    "1H":  re.compile(r"1h\b|proton\b|hydrogen.?1|hydrogen\s+molecular\s+entity", re.IGNORECASE),
    "31P": re.compile(r"31p\b|phosphorus.?31", re.IGNORECASE),
    "19F": re.compile(r"19f\b|fluorine.?19", re.IGNORECASE),
}


# ---------------------------------------------------------------------------
# HTTP helpers
# ---------------------------------------------------------------------------

def get_url(url, timeout=20, retries=2):
    """URL を取得。JSON なら dict を、それ以外は bytes を返す。失敗時は None。"""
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


def get_all_study_ids(min_id=1, max_id=2500):
    """MetaboLights の全スタディ ID を取得し、範囲でフィルタ。"""
    data = get_url(f"{API_BASE}")
    if not data:
        raise RuntimeError("MetaboLights API からスタディ一覧を取得できませんでした")
    all_ids = data.get("content", [])
    filtered = []
    for sid in all_ids:
        try:
            n = int(sid.replace("MTBLS", ""))
            if min_id <= n <= max_id:
                filtered.append(sid)
        except ValueError:
            pass
    filtered.sort(key=lambda s: int(s.replace("MTBLS", "")))
    return filtered


# ---------------------------------------------------------------------------
# Study detection
# ---------------------------------------------------------------------------

def get_assay_files(study_id):
    """スタディの assay TSV ファイルパスリストを返す。"""
    data = get_url(f"{API_BASE}/{study_id}/files?include_raw_data=true", timeout=15)
    if not data:
        return []
    files = data.get("study", [])
    assay = [
        f["file"] for f in files
        if not f.get("directory", False)
        and re.match(r"a_.*\.txt$", f.get("file", ""), re.IGNORECASE)
    ]
    return assay


def parse_assay_tsv(content_bytes):
    """assay TSV から機器・核種・rawファイルパスを抽出。

    MetaboLights ISA-Tab 列マッピング:
      機器: Parameter Value[Instrument]
      核種: Label  (例: "hydrogen molecular entity", "carbon-13 atom")
      FID:  Free Induction Decay Data File (ZIP または直接ファイルパス)
    """
    try:
        lines = content_bytes.decode("utf-8", errors="replace").strip().split("\n")
    except Exception:
        return None
    if len(lines) < 2:
        return None

    header = [h.strip() for h in lines[0].split("\t")]

    # 列インデックスを探す
    inst_cols   = [i for i, h in enumerate(header) if "instrument" in h.lower()]
    pulse_cols  = [i for i, h in enumerate(header)
                   if "pulse" in h.lower() and "sequence" in h.lower()]
    # 核種: "Label" 列 (ISA-Tab) または "NMR Nucleus" / "Parameter Value[Nucleus]"
    nucleus_cols = [i for i, h in enumerate(header)
                    if h.strip().lower() == "label"
                    or "nmr nucleus" in h.lower()
                    or ("nucleus" in h.lower() and "parameter" in h.lower())]
    # FID データファイル列
    raw_cols    = [i for i, h in enumerate(header)
                   if "free induction" in h.lower()
                   or ("raw" in h.lower() and "file" in h.lower())]

    instruments = set()
    nuclei = set()
    pulse_seqs = set()
    raw_files = set()

    for line in lines[1:]:
        cols = [c.strip() for c in line.split("\t")]
        for ic in inst_cols:
            if ic < len(cols) and cols[ic]:
                instruments.add(cols[ic])
        for nc in nucleus_cols:
            if nc < len(cols) and cols[nc]:
                nuclei.add(cols[nc])
        for pc in pulse_cols:
            if pc < len(cols) and cols[pc]:
                pulse_seqs.add(cols[pc])
        for rc in raw_cols:
            if rc < len(cols) and cols[rc]:
                raw_files.add(cols[rc])

    return {
        "instruments": list(instruments),
        "nuclei": list(nuclei),
        "pulse_seqs": list(pulse_seqs),
        "raw_files": list(raw_files),
    }


def check_protocols(study_id):
    """プロトコルテキストを取得して Varian キーワードを探す (assay fallback)。"""
    data = get_url(f"{API_BASE}/{study_id}/protocols", timeout=10)
    if not data:
        return ""
    return json.dumps(data.get("protocols", []))


def detect_varian_in_study(study_id, nucleus_filter=None, instrument_filter=None):
    """
    スタディが Varian/Agilent かどうかを判定し、マッチしたらメタ情報を返す。
    nucleus_filter: '13C' | '1H' | None (全核種)
    instrument_filter: ['DD2', 'VNMRS', ...] | None (全機種)
    戻り値: dict (match info) または None
    """
    # --- assay ファイルベース検出 ---
    assay_paths = get_assay_files(study_id)
    assay_info = None
    for ap in assay_paths:
        url = f"{FTP_BASE}/{study_id}/{ap}"
        content = get_url(url, timeout=15)
        if isinstance(content, bytes):
            parsed = parse_assay_tsv(content)
            if parsed:
                assay_info = parsed
                break

    is_varian = False
    matched_instruments = []
    matched_nuclei = []
    detection_method = "unknown"

    if assay_info:
        inst_text = " ".join(assay_info["instruments"]).lower()
        # Varian/Agilent 機器チェック
        if VARIAN_INSTRUMENT_RE.search(inst_text):
            is_varian = True
            matched_instruments = [i for i in assay_info["instruments"]
                                    if VARIAN_INSTRUMENT_RE.search(i)]
            matched_nuclei = assay_info["nuclei"]
            detection_method = "assay"

    # フォールバック: プロトコルテキスト検索
    if not is_varian:
        proto_text = check_protocols(study_id)
        if VARIAN_INSTRUMENT_RE.search(proto_text):
            is_varian = True
            detection_method = "protocol"

    if not is_varian:
        return None

    # --- 核種フィルタ ---
    if nucleus_filter and nucleus_filter.upper() in NUCLEUS_SYNONYMS:
        pattern = NUCLEUS_SYNONYMS[nucleus_filter.upper()]
        nuc_text = " ".join(matched_nuclei) if matched_nuclei else ""
        # assay で核種情報がない場合はプロトコルも確認
        if not nuc_text:
            proto_text = check_protocols(study_id)
            nuc_text = proto_text
        if not pattern.search(nuc_text):
            return None

    # --- 機種フィルタ ---
    if instrument_filter:
        inst_text = " ".join(matched_instruments).lower()
        if not any(kw.lower() in inst_text for kw in instrument_filter):
            return None

    return {
        "study_id": study_id,
        "instruments": matched_instruments,
        "nuclei": matched_nuclei,
        "raw_files": assay_info["raw_files"] if assay_info else [],
        "detection": detection_method,
    }


# ---------------------------------------------------------------------------
# Download helpers
# ---------------------------------------------------------------------------

def list_study_raw_files(study_id):
    """スタディのファイル一覧から Varian raw ファイル候補を返す。"""
    data = get_url(f"{API_BASE}/{study_id}/files?include_raw_data=true", timeout=20)
    if not data:
        return []
    files = data.get("study", [])
    candidates = []
    for f in files:
        name = f.get("file", "")
        if "procpar" in name.lower() or name.lower().endswith("/fid"):
            candidates.append(name)
    return candidates


def group_fid_dirs(file_paths):
    """procpar/fid パスを (.fid/ ディレクトリ単位に) グループ化して返す。"""
    dirs = {}
    for p in file_paths:
        # FILES/sample.fid/procpar → FILES/sample.fid
        parent = p.rsplit("/", 1)[0] if "/" in p else ""
        dirs.setdefault(parent, set()).add(os.path.basename(p))
    # procpar と fid が両方あるディレクトリのみ返す
    return [d for d, names in dirs.items() if "procpar" in names and "fid" in names]


def download_bytes(url, dest_path, timeout=60):
    """URL から dest_path へバイナリ保存。成功なら True。"""
    os.makedirs(os.path.dirname(dest_path), exist_ok=True)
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


def download_varian_fid(study_id, fid_dir, out_base):
    """
    fid と procpar を FTP からダウンロード。
    fid_dir 例: FILES/sample.fid
    out_base 例: data/external/MTBLS123_varian_13C
    """
    sample_name = os.path.basename(fid_dir)
    local_dir = os.path.join(out_base, sample_name)
    ok = 0
    for fname in ("fid", "procpar"):
        url = f"{FTP_BASE}/{study_id}/{fid_dir}/{fname}"
        dest = os.path.join(local_dir, fname)
        if os.path.exists(dest):
            ok += 1
            continue
        if download_bytes(url, dest):
            print(f"    ✓ {fname}  ({study_id}/{fid_dir})")
            ok += 1
        else:
            print(f"    ✗ {fname}  ({study_id}/{fid_dir})")
    return ok == 2


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

def build_parser():
    p = argparse.ArgumentParser(
        description="MetaboLights で Varian/Agilent NMR スタディをスキャン・ダウンロード"
    )
    p.add_argument("--min-id",    type=int, default=1,    help="スキャン開始 MTBLS番号 (default: 1)")
    p.add_argument("--max-id",    type=int, default=2500, help="スキャン終了 MTBLS番号 (default: 2500)")
    p.add_argument("--nucleus",   type=str, default=None, help="核種フィルタ: 13C / 1H / 31P など")
    p.add_argument("--instrument", nargs="+", default=None,
                   help="機種フィルタ: DD2 VNMRS INOVA など (複数指定可)")
    p.add_argument("--dry-run",   action="store_true", default=False,
                   help="スキャンのみ実行し候補 JSON を保存 (ダウンロードしない)")
    p.add_argument("--download",  action="store_true", default=False,
                   help="候補をスキャン後にダウンロードまで実行")
    p.add_argument("--out",       type=str, default="data/external",
                   help="ダウンロード先ディレクトリ (default: data/external)")
    p.add_argument("--limit",     type=int, default=4,
                   help="1スタディあたり最大ダウンロード FID 数 (default: 4)")
    p.add_argument("--candidates-json", type=str, default=CANDIDATES_JSON,
                   help=f"候補リスト保存先 JSON (default: {CANDIDATES_JSON})")
    return p


def main():
    args = build_parser().parse_args()

    if not args.dry_run and not args.download:
        # デフォルト: ドライランとして動作
        args.dry_run = True

    nuc_label = args.nucleus.upper() if args.nucleus else "ALL"
    inst_label = "+".join(args.instrument) if args.instrument else "ALL"
    print("=== MetaboLights Varian Scanner ===")
    print(f"  範囲   : MTBLS{args.min_id} - MTBLS{args.max_id}")
    print(f"  核種   : {nuc_label}")
    print(f"  機種   : {inst_label}")
    print(f"  モード : {'dry-run' if args.dry_run else 'download'}")
    print()

    # --- スタディ ID 取得 ---
    print("全スタディ ID を取得中...")
    try:
        target_ids = get_all_study_ids(args.min_id, args.max_id)
    except RuntimeError as e:
        print(f"ERROR: {e}")
        sys.exit(1)
    print(f"  対象: {len(target_ids)} スタディ (MTBLS{args.min_id}–{args.max_id})")
    print()

    # --- スキャン ---
    candidates = []
    for i, sid in enumerate(target_ids):
        sys.stdout.write(f"  [{i+1:4d}/{len(target_ids)}] {sid}...    \r")
        sys.stdout.flush()
        try:
            result = detect_varian_in_study(
                sid,
                nucleus_filter=args.nucleus,
                instrument_filter=args.instrument,
            )
            if result:
                candidates.append(result)
                print(f"\n  [HIT] {sid}  instrument={result['instruments']}  "
                      f"nuclei={result['nuclei']}  ({result['detection']})")
        except Exception as e:
            pass  # 個別スタディのエラーはスキップ
        time.sleep(0.2)

    print(f"\n\nスキャン完了: {len(candidates)} / {len(target_ids)} スタディが一致")

    # --- 候補 JSON 保存 ---
    os.makedirs(os.path.dirname(args.candidates_json), exist_ok=True)
    with open(args.candidates_json, "w", encoding="utf-8") as fh:
        json.dump({"scan_params": vars(args), "candidates": candidates}, fh,
                  ensure_ascii=False, indent=2)
    print(f"候補リストを保存: {args.candidates_json}")

    if not candidates:
        print("ヒット 0 件。Phase II (BMRB) へ移行を検討してください。")
        return

    # --- ダウンロード ---
    if not args.download:
        print("\n(--download を指定するとダウンロードを実行します)")
        return

    nuc_suffix = f"_{args.nucleus.lower()}" if args.nucleus else ""
    total_ok = 0
    total_fail = 0

    for entry in candidates:
        sid = entry["study_id"]
        out_dir = os.path.join(args.out, f"{sid}_varian{nuc_suffix}")
        print(f"\n--- {sid} → {out_dir} ---")

        # ファイルリストから .fid/ ディレクトリを特定
        raw_files = list_study_raw_files(sid)
        fid_dirs = group_fid_dirs(raw_files)

        if not fid_dirs:
            # assay から得たパスを試す
            if entry.get("raw_files"):
                fid_dirs = group_fid_dirs(entry["raw_files"])

        if not fid_dirs:
            print(f"  FID ディレクトリ未検出 → スキップ")
            continue

        downloaded = 0
        for fid_dir in fid_dirs:
            if downloaded >= args.limit:
                print(f"  (limit={args.limit} に達したため残りスキップ)")
                break
            ok = download_varian_fid(sid, fid_dir, out_dir)
            if ok:
                downloaded += 1
                total_ok += 1
            else:
                total_fail += 1
        time.sleep(0.5)

    print(f"\n=== ダウンロード結果: OK={total_ok} / FAIL={total_fail} ===")
    if total_ok > 0:
        print(f"次のステップ: fetch_metabolights_varian.py でレジストリ登録 → バッチ検証")


if __name__ == "__main__":
    main()
