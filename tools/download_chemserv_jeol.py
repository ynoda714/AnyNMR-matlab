"""
download_chemserv_jeol.py
-------------------------
Centre College chemserv NMR サイト (https://chemserv.centre.edu/nmr/)
の JEOL_ECZ_DATA/ 配下から JDF ファイルを HTTP で一括ダウンロードする。

使い方:
    # organic/ フォルダから生FIDのみ (デフォルト)
    python tools/download_chemserv_jeol.py

    # CHE_241/ と organic/ の両方から全JDFファイル
    python tools/download_chemserv_jeol.py --folders CHE_241 organic --type all

    # 最大100件だけ試しにDL
    python tools/download_chemserv_jeol.py --max 100

    # ドライラン (URLを表示するだけでDLしない)
    python tools/download_chemserv_jeol.py --dry-run

    # 旧フォーマット (JEOL_ECZ_DATA-OLD) から取得
    python tools/download_chemserv_jeol.py \
        --base-url "https://chemserv.centre.edu/nmr/JEOL_ECZ_DATA-OLD/" \
        --folders JWorkman KPaumi \
        --type all \
        --out data/external/chemserv_jeol_old

対応フォルダ (--folders で複数指定可):
    organic, CHE_241, CHE_242, CHE_332, CHE_362,
    DScott, EWachter, JMuzyka, JWorkman,
    KFulfer, KPaumi, KYoung, fulfer, vsong,
    console, delta, maintenance

ファイル種別 (--type):
    fid   : 生FIDのみ (*_PROTON-1-1.jdf, *_CARBON-1-1.jdf 等)
            ファイル名に "_FT" を含まないもの
    ft    : FT処理済みのみ (*_Proton_FT-*.jdf など "_FT" を含む)
    all   : 全JDFファイル (デフォルト: fid)
"""

import argparse
import re
import sys
import time
from pathlib import Path
from urllib.parse import urljoin, unquote

try:
    import requests
    from bs4 import BeautifulSoup
except ImportError:
    print("[ERROR] 必要なライブラリがありません。以下を実行してください:")
    print("  pip install requests beautifulsoup4")
    sys.exit(1)

# -----------------------------------------------------------------------
DEFAULT_BASE_URL = "https://chemserv.centre.edu/nmr/JEOL_ECZ_DATA/"
BASE_URL = DEFAULT_BASE_URL  # 後方互換用 (スクリプト直接参照用)
SAVE_ROOT = Path("data/external/chemserv_jeol")
REQUEST_INTERVAL = 0.3   # サーバー負荷軽減 (秒)
TIMEOUT = 30             # HTTP タイムアウト (秒)

ALL_FOLDERS = [
    "organic", "CHE_241", "CHE_242", "CHE_332", "CHE_362",
    "DScott", "EWachter", "JMuzyka", "JWorkman",
    "KFulfer", "KPaumi", "KYoung", "fulfer", "vsong",
    "console", "delta", "maintenance",
]
# -----------------------------------------------------------------------


def fetch(url: str, session: requests.Session) -> requests.Response:
    """タイムアウト付きGET。失敗時は None を返す。"""
    try:
        r = session.get(url, timeout=TIMEOUT)
        r.raise_for_status()
        return r
    except requests.RequestException as e:
        print(f"  [WARN] フェッチ失敗: {url}  ({e})")
        return None


def list_jdf_files(base_url: str, session: requests.Session) -> list[str]:
    """Apache directory listing から .jdf ファイルの URL を収集する。"""
    urls = []
    r = fetch(base_url, session)
    if r is None:
        return urls

    soup = BeautifulSoup(r.text, "html.parser")
    for a in soup.find_all("a", href=True):
        href = a["href"]
        # 親ディレクトリ / ソートリンク等をスキップ
        if href.startswith("?") or href.startswith("/"):
            continue
        if href in ("../", "./"):
            continue

        full_url = urljoin(base_url, href)

        if href.lower().endswith(".jdf"):
            urls.append(full_url)
        elif href.endswith("/"):
            # サブディレクトリは再帰しない（フォルダ単位で呼ぶため）
            pass

    return urls


def filter_by_type(urls: list[str], file_type: str) -> list[str]:
    """fid / ft / all でフィルタリングする。"""
    if file_type == "all":
        return urls
    elif file_type == "fid":
        # "_FT" を含まないもの = 生FID
        return [u for u in urls if "_FT" not in Path(unquote(u)).name]
    elif file_type == "ft":
        return [u for u in urls if "_FT" in Path(unquote(u)).name]
    return urls


def download_file(url: str, save_path: Path, session: requests.Session) -> bool:
    """1ファイルをダウンロード。成功で True。"""
    r = fetch(url, session)
    if r is None:
        return False
    save_path.write_bytes(r.content)
    return True


def main():
    parser = argparse.ArgumentParser(
        description="Centre College chemserv から JEOL JDF ファイルを一括 DL",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=__doc__,
    )
    parser.add_argument(
        "--base-url", default=DEFAULT_BASE_URL, metavar="URL",
        help=f"ベースURL (デフォルト: {DEFAULT_BASE_URL}). "
             "旧フォーマット取得時は "
             "https://chemserv.centre.edu/nmr/JEOL_ECZ_DATA-OLD/ を指定",
    )
    parser.add_argument(
        "--folders", nargs="+", default=["organic"],
        metavar="FOLDER",
        help=f"ダウンロード対象フォルダ (デフォルト: organic). "
             f"利用可能: {', '.join(ALL_FOLDERS)}",
    )
    parser.add_argument(
        "--type", choices=["fid", "ft", "all"], default="fid",
        help="ファイル種別: fid=生FIDのみ, ft=FT済みのみ, all=全JDF (デフォルト: fid)",
    )
    parser.add_argument(
        "--max", type=int, default=0, metavar="N",
        help="ダウンロード上限件数 (0=無制限, デフォルト: 0)",
    )
    parser.add_argument(
        "--out", default=str(SAVE_ROOT), metavar="DIR",
        help=f"保存先ディレクトリ (デフォルト: {SAVE_ROOT})",
    )
    parser.add_argument(
        "--dry-run", action="store_true",
        help="URLを表示するだけでダウンロードしない",
    )
    parser.add_argument(
        "--no-subfolder", action="store_true",
        help="フォルダ別のサブディレクトリを作らず全て out/ に保存",
    )
    args = parser.parse_args()

    # 不正なフォルダ名チェック
    for f in args.folders:
        # パストラバーサル対策: フォルダ名に "/" や ".." を含まない
        if re.search(r"[/\\.]", f):
            print(f"[ERROR] 不正なフォルダ名: {f!r}")
            sys.exit(1)

    base_url = args.base_url
    if not base_url.endswith("/"):
        base_url += "/"

    save_root = Path(args.out)

    session = requests.Session()
    session.headers.update({"User-Agent": "NMR-data-collector/1.0 (research use)"})

    all_urls: list[tuple[str, str]] = []  # (folder, url)

    print(f"[INFO] ベースURL: {base_url}")
    print(f"[INFO] 対象フォルダ: {args.folders}")
    print(f"[INFO] ファイル種別: {args.type}")

    for folder in args.folders:
        folder_url = base_url + folder + "/"
        print(f"[INFO] フォルダをスキャン中: {folder_url}")
        urls = list_jdf_files(folder_url, session)
        urls = filter_by_type(urls, args.type)
        print(f"       → {len(urls)} 件の JDF ファイルを発見")
        for u in urls:
            all_urls.append((folder, u))
        time.sleep(REQUEST_INTERVAL)

    if args.max > 0:
        all_urls = all_urls[: args.max]

    total = len(all_urls)
    print(f"\n[INFO] 合計 {total} 件を{'表示' if args.dry_run else 'ダウンロード'}します")

    if args.dry_run:
        for folder, url in all_urls:
            fname = unquote(Path(url).name)
            print(f"  [{folder}] {fname}")
        return

    # ダウンロード実行
    ok = 0
    skip = 0
    fail = 0

    for i, (folder, url) in enumerate(all_urls, 1):
        fname = unquote(Path(url).name)

        if args.no_subfolder:
            save_dir = save_root
        else:
            save_dir = save_root / folder

        save_dir.mkdir(parents=True, exist_ok=True)
        save_path = save_dir / fname

        if save_path.exists():
            print(f"  [{i:4d}/{total}] スキップ (既存): {fname}")
            skip += 1
            continue

        print(f"  [{i:4d}/{total}] DL中: {fname} ...", end="", flush=True)
        if download_file(url, save_path, session):
            size_kb = save_path.stat().st_size // 1024
            print(f" {size_kb}K OK")
            ok += 1
        else:
            print(" FAILED")
            fail += 1

        time.sleep(REQUEST_INTERVAL)

    print(f"\n[INFO] 完了: 成功={ok}, スキップ={skip}, 失敗={fail}")
    print(f"[INFO] 保存先: {save_root.resolve()}")


if __name__ == "__main__":
    main()
