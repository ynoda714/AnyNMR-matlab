#!/usr/bin/env python3
"""tools/update_registry_chemserv.py

Centre College Chemserv JDF データを dataset_registry.csv に CCS_ エントリとして登録する。

各 (source_folder × experiment_type) から代表ファイルをサンプリングし、
パーサー堅牢化の検証ターゲットとして登録する。全量登録は避け、
多様性を確保した最小セットを管理する方針。

Usage:
    python tools/update_registry_chemserv.py [--dry-run] [--samples N]

Options:
    --dry-run     : CSV を更新せず、追加予定エントリを表示する
    --samples N   : 各 (folder × experiment_type) から取得する代表数 (デフォルト: 2)
    --append-all  : 代表サンプリングせず全ファイルを登録 (巨大 CSV になるため非推奨)
"""

import argparse
import csv
import re
from pathlib import Path

REGISTRY_PATH = Path("data/list/dataset_registry.csv")
REPO_ROOT = Path(".")

# ---- 取得済みコレクション定義 ----------------------------------------
COLLECTIONS = [
    {
        "source_dataset": "chemserv_organic",
        "base_dir": Path("data/external/chemserv_jeol/organic"),
        "instrument": "JEOL_ECZ_400MHz",
    },
    {
        "source_dataset": "chemserv_research_kyoung",
        "base_dir": Path("data/external/chemserv_jeol_research/KYoung"),
        "instrument": "JEOL_ECZ_400MHz",
    },
    {
        "source_dataset": "chemserv_research_ewachter",
        "base_dir": Path("data/external/chemserv_jeol_research/EWachter"),
        "instrument": "JEOL_ECZ_400MHz",
    },
    {
        "source_dataset": "chemserv_research_kfulfer",
        "base_dir": Path("data/external/chemserv_jeol_research/KFulfer"),
        "instrument": "JEOL_ECZ_400MHz",
    },
    {
        "source_dataset": "chemserv_research_jmuzyka",
        "base_dir": Path("data/external/chemserv_jeol_research/JMuzyka"),
        "instrument": "JEOL_ECZ_400MHz",
    },
    {
        "source_dataset": "chemserv_research_jworkman",
        "base_dir": Path("data/external/chemserv_jeol_research/JWorkman"),
        "instrument": "JEOL_ECZ_400MHz",
    },
    {
        "source_dataset": "chemserv_research_dscott",
        "base_dir": Path("data/external/chemserv_jeol_research/DScott"),
        "instrument": "JEOL_ECZ_400MHz",
    },
    {
        "source_dataset": "chemserv_research_fulfer",
        "base_dir": Path("data/external/chemserv_jeol_research/fulfer"),
        "instrument": "JEOL_ECZ_400MHz",
    },
    {
        "source_dataset": "chemserv_research_vsong",
        "base_dir": Path("data/external/chemserv_jeol_research/vsong"),
        "instrument": "JEOL_ECZ_400MHz",
    },
    {
        "source_dataset": "chemserv_old_jworkman",
        "base_dir": Path("data/external/chemserv_jeol_old/JWorkman"),
        "instrument": "JEOL_ECZ_400MHz",
        "notes_extra": "旧フォーマット(2019年); ファイルサイズ537-544K",
    },
    {
        "source_dataset": "chemserv_old_kpaumi",
        "base_dir": Path("data/external/chemserv_jeol_old/KPaumi"),
        "instrument": "JEOL_ECZ_400MHz",
        "notes_extra": "旧フォーマット(2019年); PROTON=281K (短FID)",
    },
]

# ---- ファイル名 → (nucleus, experiment, dim) マッピング ----------------
# 優先度順に評価（より具体的なパターンを先に）
EXPERIMENT_PATTERNS = [
    # --- 2D processed ---
    (r"_HSQC_NUS_FT[_-]",      "1H/13C",  "hsqc_nus_ft",  2),
    (r"_HMBC_NUS_FT[_-]",      "1H/13C",  "hmbc_nus_ft",  2),
    # --- 2D FID ---
    (r"_HSQC_NUS[_-]",         "1H/13C",  "hsqc_nus",     2),
    (r"_HMBC_NUS[_-]",         "1H/13C",  "hmbc_nus",     2),
    (r"_COSY[_-]",             "1H",      "cosy",         2),
    (r"_hmbc_pfg[_-]",         "1H/13C",  "hmbc_pfg",     2),
    (r"_hmbc_1H-195Pt[_-]",    "1H/195Pt","hmbc_195pt",   2),
    (r"_HMQC[_-]",             "1H/13C",  "hmqc",         2),
    (r"_NOESY[_-]",            "1H",      "noesy",        2),
    (r"_TOCSY[_-]",            "1H",      "tocsy",        2),
    # --- 1D processed ---
    (r"_Proton_FT[_-]",        "1H",      "zg_ft",        1),
    (r"_Carbon_FT[_-]",        "13C",     "zg_ft",        1),
    (r"_Phosphorus_FT[_-]",    "31P",     "zg_ft",        1),
    (r"_Fluorine_FT[_-]",      "19F",     "zg_ft",        1),
    (r"_Platinum[_-].*_FT[_-]","195Pt",   "zg_ft",        1),
    # --- 1D DEPT ---
    (r"_DEPT135[_-]",          "13C",     "dept135",      1),
    (r"_DEPT90[_-]",           "13C",     "dept90",       1),
    (r"_DEPT45[_-]",           "13C",     "dept45",       1),
    # --- 1D FID ---
    (r"_PROTON[_-]",           "1H",      "zg",           1),
    (r"_CARBON[_-]",           "13C",     "zg",           1),
    (r"_PHOSPHORUS[_-]",       "31P",     "zg",           1),
    (r"_FLUORINE[_-]",         "19F",     "zg",           1),
    (r"_Platinum[_-]",         "195Pt",   "zg",           1),
]


def parse_experiment(filename: str):
    """JDFファイル名から (nucleus, experiment, dim) を解析する。"""
    for pattern, nucleus, experiment, dim in EXPERIMENT_PATTERNS:
        if re.search(pattern, filename, re.IGNORECASE):
            return nucleus, experiment, dim
    return "unknown", "unknown", 1


def load_existing_ids(registry_path: Path) -> set:
    """既存のdataset_idセットを返す。"""
    if not registry_path.exists():
        return set()
    # utf-8-sig: BOM付きUTF-8 (Excel出力CSVに対応)
    with open(registry_path, encoding="utf-8-sig", newline="") as f:
        reader = csv.DictReader(f)
        return {row["dataset_id"] for row in reader}


def next_ccs_number(existing_ids: set) -> int:
    """次のCCS_連番を返す。"""
    nums = []
    for id_ in existing_ids:
        m = re.match(r"CCS_(\d+)", id_)
        if m:
            nums.append(int(m.group(1)))
    return max(nums, default=0) + 1


def sample_files(base_dir: Path, n_samples: int, append_all: bool):
    """フォルダ内JDFを (experiment_type → [Path]) の辞書として返す。"""
    if not base_dir.exists():
        return {}

    by_type: dict[str, list[Path]] = {}
    for jdf in sorted(base_dir.glob("*.jdf")):
        _, exp, _ = parse_experiment(jdf.name)
        by_type.setdefault(exp, []).append(jdf)

    if append_all:
        return by_type

    # 各タイプから n_samples 件だけ
    return {k: v[:n_samples] for k, v in by_type.items()}


def build_rows(collections: list, existing_ids: set, n_samples: int, append_all: bool):
    """追加するCSV行のリストを生成する。"""
    next_num = next_ccs_number(existing_ids)
    rows = []

    for col in collections:
        base_dir = col["base_dir"]
        source = col["source_dataset"]
        instrument = col["instrument"]
        notes_extra = col.get("notes_extra", "")

        sampled = sample_files(base_dir, n_samples, append_all)
        if not sampled:
            print(f"  [SKIP] {base_dir} — ファイルなし")
            continue

        for exp_type, files in sorted(sampled.items()):
            for jdf_path in files:
                nucleus, experiment, dim = parse_experiment(jdf_path.name)
                rel_path = jdf_path.as_posix()
                # Windows絶対パスをリポジトリ相対に変換
                try:
                    rel_path = str(jdf_path.relative_to(REPO_ROOT)).replace("\\", "/")
                except ValueError:
                    rel_path = str(jdf_path).replace("\\", "/")

                notes = f"Centre College chemserv; {source}"
                if notes_extra:
                    notes += f"; {notes_extra}"

                ccs_id = f"CCS_{next_num:04d}"
                next_num += 1

                rows.append({
                    "dataset_id": ccs_id,
                    "vendor": "JEOL",
                    "instrument": instrument,
                    "software_version": "Delta",
                    "nucleus": nucleus,
                    "experiment": experiment,
                    "dim": dim,
                    "source_dataset": source,
                    "rel_path": rel_path,
                    "status": "pending",
                    "notes": notes,
                })

    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--dry-run", action="store_true", help="CSVを更新せず追加予定を表示")
    parser.add_argument("--samples", type=int, default=2, metavar="N",
                        help="各 (folder × experiment_type) から取得する代表数 (デフォルト: 2)")
    parser.add_argument("--append-all", action="store_true", help="全ファイルを登録 (非推奨)")
    args = parser.parse_args()

    existing_ids = load_existing_ids(REGISTRY_PATH)
    print(f"[INFO] 既存エントリ数: {len(existing_ids)}")

    rows = build_rows(COLLECTIONS, existing_ids, args.samples, args.append_all)
    print(f"[INFO] 追加予定エントリ数: {len(rows)}")

    if not rows:
        print("[INFO] 追加エントリなし。終了します。")
        return

    # 追加予定の概要表示
    by_source: dict[str, int] = {}
    by_exp: dict[str, int] = {}
    by_nucleus: dict[str, int] = {}
    for r in rows:
        by_source[r["source_dataset"]] = by_source.get(r["source_dataset"], 0) + 1
        by_exp[r["experiment"]] = by_exp.get(r["experiment"], 0) + 1
        by_nucleus[r["nucleus"]] = by_nucleus.get(r["nucleus"], 0) + 1

    print("\n--- ソース別 ---")
    for k, v in sorted(by_source.items()):
        print(f"  {k}: {v}")
    print("\n--- 実験タイプ別 ---")
    for k, v in sorted(by_exp.items(), key=lambda x: -x[1]):
        print(f"  {k}: {v}")
    print("\n--- 核種別 ---")
    for k, v in sorted(by_nucleus.items(), key=lambda x: -x[1]):
        print(f"  {k}: {v}")

    if args.dry_run:
        print("\n[DRY-RUN] CSVは更新しません。")
        return

    # CSV に追記
    fieldnames = ["dataset_id","vendor","instrument","software_version","nucleus",
                  "experiment","dim","source_dataset","rel_path","status","notes"]
    with open(REGISTRY_PATH, "a", encoding="utf-8", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writerows(rows)

    print(f"\n[INFO] {REGISTRY_PATH} に {len(rows)} 件を追記しました。")
    print(f"[INFO] 新 ID 範囲: {rows[0]['dataset_id']} 〜 {rows[-1]['dataset_id']}")


if __name__ == "__main__":
    main()
