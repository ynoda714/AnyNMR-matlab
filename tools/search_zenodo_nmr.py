"""Zenodo / Figshare で NMR 生データを検索・ダウンロードするスクリプト。

目的:
  - Varian DD2/Agilent NMR 生データ (G2: Varian DD2/Agilent ギャップ解消)
  - Bruker TopSpin 4.x 13C NMR 生データ (G4: Bruker TS4.x 13C ギャップ解消)

使い方:
  python tools/search_zenodo_nmr.py --scan                        # Zenodo+Figshare スキャン
  python tools/search_zenodo_nmr.py --scan --source zenodo        # Zenodo のみ
  python tools/search_zenodo_nmr.py --scan --source figshare      # Figshare のみ
  python tools/search_zenodo_nmr.py --scan --vendor varian        # Varian 候補のみ
  python tools/search_zenodo_nmr.py --scan --vendor bruker        # Bruker 候補のみ
  python tools/search_zenodo_nmr.py --scan --nucleus 13C          # 13C のみ
  python tools/search_zenodo_nmr.py --scan --dry-run              # 候補表示のみ
  python tools/search_zenodo_nmr.py --download                    # candidates.json からDL
  python tools/search_zenodo_nmr.py --download --register         # DL + レジストリ登録
  python tools/search_zenodo_nmr.py --scan --download --register  # 一括実行

API:
  Zenodo:   https://zenodo.org/api/records
  Figshare: https://api.figshare.com/v2/articles

改修履歴:
  2026-03-22: 新規作成 — M3.5 Phase III タスク E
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
import urllib.parse
import zipfile
import io
import shutil
import tarfile

# Windows CP932 環境で Unicode 表示エラーを防ぐ
if sys.stdout.encoding and sys.stdout.encoding.lower() not in ('utf-8', 'utf8'):
    import codecs
    sys.stdout = codecs.getwriter('utf-8')(sys.stdout.buffer, errors='replace')
if sys.stderr.encoding and sys.stderr.encoding.lower() not in ('utf-8', 'utf8'):
    import codecs
    sys.stderr = codecs.getwriter('utf-8')(sys.stderr.buffer, errors='replace')
from datetime import datetime
from pathlib import Path

# ---------------------------------------------------------------------------
# 定数
# ---------------------------------------------------------------------------

HEADERS = {"User-Agent": "Mozilla/5.0 NMR-collector/1.0 (research; contact: nmr-project)"}

ZENODO_API   = "https://zenodo.org/api/records"
FIGSHARE_API = "https://api.figshare.com/v2"

CANDIDATES_JSON = "data/list/zenodo_figshare_candidates.json"
REGISTRY_CSV    = "data/list/dataset_registry.csv"
OUT_BASE        = "data/external"

# G2: Varian DD2/Agilent のターゲット検索クエリ
ZENODO_QUERIES_VARIAN = [
    'nmr varian fid procpar',
    'varian agilent NMR raw fid',
    '"varian" "procpar" NMR',
    '"DD2" NMR fid procpar',
    '"VNMRJ" fid',
    'agilent NMR fid procpar metabolomics',
]

# G4: Bruker TopSpin 4.x 13C のターゲット検索クエリ
ZENODO_QUERIES_BRUKER = [
    'bruker NMR fid acqus topspin',
    '"TopSpin 4" NMR fid acqus 13C',
    '"topspin4" NMR fid acqus',
    'bruker NMR raw data acqus fid metabolomics 13C',
    '"TopSpin" "4." NMR fid',
]

# Figshare 検索クエリ  
FIGSHARE_QUERIES = [
    'varian NMR fid procpar',
    'bruker NMR fid acqus 13C',
    'NMR raw fid varian agilent',
    'NMR raw data bruker topspin4',
    'DD2 NMR fid',
]

# ファイル名パターン: NMR rawデータの証拠
FID_PATTERNS = re.compile(
    r'\b(fid|ser|procpar|acqus|acqu2s|jdf|\.jdf|\.fid)\b',
    re.IGNORECASE
)

# ベンダー判定
VENDOR_PATTERNS = {
    'varian': re.compile(
        r'\b(varian|agilent|vnmrj|vnmr|procpar|dd2|inova|mercury|unity)\b',
        re.IGNORECASE
    ),
    'bruker': re.compile(
        r'\b(bruker|topspin|top.?spin|avance|avance\s*iii?|acqus|pdata)\b',
        re.IGNORECASE
    ),
    'jeol': re.compile(
        r'\b(jeol|jdf|ecz|ecs|eclipse|delta)\b',
        re.IGNORECASE
    ),
}

# TopSpin バージョン抽出
TOPSPIN_VER_RE = re.compile(
    r'(?:topspin|top\s*spin)\s*(?:version\s*)?([\d]+\.[\d]+(?:\.[\d]+)*)',
    re.IGNORECASE
)

# 核種パターン
NUCLEUS_RE = re.compile(r'\b(1H|13C|31P|19F|15N|proton|carbon|phosphorus)\b', re.IGNORECASE)

NUCLEUS_NORM = {
    '1h': '1H', 'proton': '1H',
    '13c': '13C', 'carbon': '13C',
    '31p': '31P', 'phosphorus': '31P',
    '19f': '19F', '15n': '15N',
}

# ダウンロード対象の拡張子
DOWNLOAD_EXTS = {'.zip', '.tar', '.tar.gz', '.tgz', '.gz'}

# ---------------------------------------------------------------------------
# HTTP ユーティリティ
# ---------------------------------------------------------------------------

def get_url(url: str, timeout: int = 20, retries: int = 2, as_json: bool = True):
    """URL を取得。JSON は dict に変換、それ以外は bytes を返す。スペース等を自動 percent-encode。"""
    # スペースや特殊文字を持つ URL を安全にエンコード
    parsed = urllib.parse.urlparse(url)
    # path 部分のみ percent-encode (既エンコード文字は二重エンコードしない)
    safe_path = urllib.parse.quote(urllib.parse.unquote(parsed.path), safe='/:@!$&\'()*+,;=')
    url = urllib.parse.urlunparse(parsed._replace(path=safe_path))
    for attempt in range(retries + 1):
        try:
            req = urllib.request.Request(url, headers=HEADERS)
            with urllib.request.urlopen(req, timeout=timeout) as r:
                raw = r.read()
            if as_json:
                return json.loads(raw.decode("utf-8", errors="replace"))
            return raw
        except urllib.error.HTTPError as e:
            if e.code == 429:
                wait = 30 * (attempt + 1)
                print(f"  [WARN] 429 Too Many Requests — {wait}s 待機", flush=True)
                time.sleep(wait)
            elif e.code == 404:
                return None
            elif attempt < retries:
                time.sleep(3)
            else:
                print(f"  [WARN] HTTP {e.code}: {url}", flush=True)
                return None
        except Exception as e:
            if attempt < retries:
                time.sleep(3)
            else:
                print(f"  [WARN] fetch error ({type(e).__name__}): {url}", flush=True)
                return None
    return None


def post_url(url: str, data: dict, timeout: int = 20):
    """JSON POST リクエストを送信。"""
    try:
        body = json.dumps(data).encode("utf-8")
        req = urllib.request.Request(
            url, data=body,
            headers={**HEADERS, "Content-Type": "application/json"}
        )
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return json.loads(r.read().decode("utf-8", errors="replace"))
    except Exception as e:
        print(f"  [WARN] POST error ({type(e).__name__}): {url}", flush=True)
        return None

# ---------------------------------------------------------------------------
# Zenodo スキャン
# ---------------------------------------------------------------------------

def zenodo_search(query: str, page: int = 1, size: int = 20) -> dict | None:
    """Zenodo API でデータセットを検索する。"""
    params = urllib.parse.urlencode({
        'q': query,
        'type': 'dataset',
        'size': size,
        'page': page,
        'sort': 'bestmatch',
        'access_right': 'open',
    })
    url = f"{ZENODO_API}?{params}"
    return get_url(url)


def score_zenodo_record(record: dict, target_vendor: str = None, target_nucleus: str = None) -> dict | None:
    """Zenodo レコードを評価し、NMR rawデータの可能性を返す。"""
    rec_id  = record.get('id', '')
    meta    = record.get('metadata', {})
    title   = meta.get('title', '')
    desc    = meta.get('description', '') or ''
    keywords = [kw.get('tag', '') if isinstance(kw, dict) else str(kw)
                for kw in (meta.get('keywords') or [])]
    kw_str  = ' '.join(keywords)
    text    = f"{title} {desc} {kw_str}".lower()

    # NMR 関連かチェック
    if not re.search(r'\bnmr\b', text):
        return None

    # FID/raw ファイルの証拠を探す
    files = record.get('files', []) or []
    file_names = ' '.join(f.get('key', '') for f in files).lower()
    all_text   = f"{text} {file_names}"

    has_fid_evidence = bool(FID_PATTERNS.search(all_text))
    if not has_fid_evidence:
        return None

    # ベンダー判定
    vendors_found = [v for v, pat in VENDOR_PATTERNS.items() if pat.search(all_text)]
    if not vendors_found:
        return None
    if target_vendor and target_vendor.lower() not in vendors_found:
        return None

    # 核種判定
    nuclei_raw = NUCLEUS_RE.findall(all_text)
    nuclei = list({NUCLEUS_NORM.get(n.lower(), n.upper()) for n in nuclei_raw})
    if target_nucleus:
        if target_nucleus.upper() not in nuclei and target_nucleus not in nuclei:
            return None

    # TopSpin バージョン (Brukerの場合)
    ts_ver = None
    if 'bruker' in vendors_found:
        m = TOPSPIN_VER_RE.search(all_text)
        if m:
            ts_ver = m.group(1)

    # ダウンロード可能なファイルを探す
    # Zenodo API v2: links.self = metadata URL; links.content = 実ダウンロード URL
    def _zenodo_dl_url(f_entry: dict) -> str:
        links = f_entry.get('links', {})
        url = links.get('content') or links.get('self') or ''
        # content/self が未設定の場合は record_id + key で組み立て
        if not url and rec_id:
            fname_enc = urllib.parse.quote(f_entry.get('key', ''), safe='')
            url = f"https://zenodo.org/api/records/{rec_id}/files/{fname_enc}/content"
        return url

    dl_files = [
        {'name': f.get('key', ''), 'url': _zenodo_dl_url(f),
         'size': f.get('size', 0)}
        for f in files
        if any(f.get('key', '').lower().endswith(ext) for ext in DOWNLOAD_EXTS)
    ]

    # スコアリング (簡易: 各要素に得点)
    score = 0
    if 'varian' in vendors_found or 'procpar' in all_text:
        score += 10
    if 'bruker' in vendors_found or 'acqus' in all_text:
        score += 8
    if 'fid' in all_text:
        score += 5
    if '13c' in all_text or 'carbon' in all_text:
        score += 3
    if ts_ver and ts_ver.startswith('4.'):
        score += 5
    if 'dd2' in all_text:
        score += 5
    if dl_files:
        score += 3

    doi = meta.get('doi', '')
    link = f"https://zenodo.org/record/{rec_id}"

    return {
        'source':       'zenodo',
        'record_id':    str(rec_id),
        'title':        title,
        'doi':          doi,
        'url':          link,
        'vendors':      vendors_found,
        'nuclei':       nuclei,
        'topspin_ver':  ts_ver,
        'has_procpar':  'procpar' in all_text,
        'has_acqus':    'acqus' in all_text or 'acqu' in all_text,
        'score':        score,
        'dl_files':     dl_files,
        'all_files':    [f.get('key', '') for f in files],
    }


def scan_zenodo(vendor_filter: str = None, nucleus_filter: str = None,
                dry_run: bool = False) -> list[dict]:
    """Zenodo を複数クエリで検索し、候補リストを返す。"""
    if vendor_filter == 'varian':
        queries = ZENODO_QUERIES_VARIAN
    elif vendor_filter == 'bruker':
        queries = ZENODO_QUERIES_BRUKER
    else:
        queries = ZENODO_QUERIES_VARIAN + ZENODO_QUERIES_BRUKER

    seen_ids = set()
    candidates = []

    print(f"\n=== Zenodo スキャン ({len(queries)} クエリ) ===", flush=True)
    for q in queries:
        print(f"  クエリ: {q!r}", flush=True)
        for page in range(1, 4):  # 最大 3ページ = 60件
            data = zenodo_search(q, page=page, size=20)
            if not data:
                break
            hits = data.get('hits', {}).get('hits', [])
            if not hits:
                break
            for rec in hits:
                rec_id = str(rec.get('id', ''))
                if rec_id in seen_ids:
                    continue
                seen_ids.add(rec_id)
                scored = score_zenodo_record(rec, target_vendor=vendor_filter,
                                             target_nucleus=nucleus_filter)
                if scored and scored['score'] >= 8:
                    candidates.append(scored)
                    print(f"    [OK] [{scored['score']:2d}pt] {scored['title'][:70]}"
                          f" | vendor={scored['vendors']} | nuclei={scored['nuclei']}", flush=True)
            if len(hits) < 20:
                break
            time.sleep(1)  # レートリミット対策
        time.sleep(1)

    print(f"  -> Zenodo 候補: {len(candidates)} 件 (ユニーク {len(seen_ids)} 件検査)", flush=True)
    return candidates

# ---------------------------------------------------------------------------
# Figshare スキャン
# ---------------------------------------------------------------------------

def figshare_search(query: str, page: int = 1, page_size: int = 20) -> list | None:
    """Figshare API でアーティクルを検索する。"""
    params = urllib.parse.urlencode({
        'search_for': query,
        'page': page,
        'page_size': page_size,
        'item_type': 3,   # 3=dataset
    })
    url = f"{FIGSHARE_API}/articles?{params}"
    result = get_url(url)
    if isinstance(result, list):
        return result
    return None


def figshare_get_article(article_id: int) -> dict | None:
    """Figshare アーティクルの詳細を取得する。"""
    url = f"{FIGSHARE_API}/articles/{article_id}"
    return get_url(url)


def score_figshare_article(article: dict, target_vendor: str = None,
                            target_nucleus: str = None) -> dict | None:
    """Figshare アーティクルを評価する。"""
    art_id  = article.get('id', '')
    title   = article.get('title', '')
    desc    = article.get('description', '') or ''
    tags    = ' '.join(article.get('tags', []) or [])
    text    = f"{title} {desc} {tags}".lower()

    if not re.search(r'\bnmr\b', text):
        return None

    # ファイルリスト取得 (詳細 API から)
    files   = article.get('files', []) or []
    file_names = ' '.join(f.get('name', '') for f in files).lower()
    all_text = f"{text} {file_names}"

    has_fid_evidence = bool(FID_PATTERNS.search(all_text))
    if not has_fid_evidence:
        return None

    vendors_found = [v for v, pat in VENDOR_PATTERNS.items() if pat.search(all_text)]
    if not vendors_found:
        return None
    if target_vendor and target_vendor.lower() not in vendors_found:
        return None

    nuclei_raw = NUCLEUS_RE.findall(all_text)
    nuclei = list({NUCLEUS_NORM.get(n.lower(), n.upper()) for n in nuclei_raw})
    if target_nucleus:
        if target_nucleus.upper() not in nuclei and target_nucleus not in nuclei:
            return None

    ts_ver = None
    if 'bruker' in vendors_found:
        m = TOPSPIN_VER_RE.search(all_text)
        if m:
            ts_ver = m.group(1)

    dl_files = [
        {'name': f.get('name', ''), 'url': f.get('download_url', ''),
         'size': f.get('size', 0)}
        for f in files
        if any(f.get('name', '').lower().endswith(ext) for ext in DOWNLOAD_EXTS)
    ]

    score = 0
    if 'varian' in vendors_found or 'procpar' in all_text:
        score += 10
    if 'bruker' in vendors_found or 'acqus' in all_text:
        score += 8
    if 'fid' in all_text:
        score += 5
    if '13c' in all_text:
        score += 3
    if ts_ver and ts_ver.startswith('4.'):
        score += 5
    if 'dd2' in all_text:
        score += 5
    if dl_files:
        score += 3

    doi = article.get('doi', '')
    url = article.get('url_public_html', f"https://figshare.com/articles/{art_id}")

    return {
        'source':      'figshare',
        'record_id':   str(art_id),
        'title':       title,
        'doi':         doi,
        'url':         url,
        'vendors':     vendors_found,
        'nuclei':      nuclei,
        'topspin_ver': ts_ver,
        'has_procpar': 'procpar' in all_text,
        'has_acqus':   'acqus' in all_text or 'acqu' in all_text,
        'score':       score,
        'dl_files':    dl_files,
        'all_files':   [f.get('name', '') for f in files],
    }


def scan_figshare(vendor_filter: str = None, nucleus_filter: str = None,
                  dry_run: bool = False) -> list[dict]:
    """Figshare を複数クエリで検索し、候補リストを返す。"""
    seen_ids = set()
    candidates = []

    print(f"\n=== Figshare スキャン ({len(FIGSHARE_QUERIES)} クエリ) ===", flush=True)
    for q in FIGSHARE_QUERIES:
        if vendor_filter:
            if vendor_filter.lower() == 'varian' and 'varian' not in q.lower() and 'dd2' not in q.lower():
                continue
            if vendor_filter.lower() == 'bruker' and 'bruker' not in q.lower():
                continue

        print(f"  クエリ: {q!r}", flush=True)
        for page in range(1, 4):
            articles = figshare_search(q, page=page, page_size=20)
            if not articles:
                break
            for art_summary in articles:
                art_id = art_summary.get('id', '')
                if str(art_id) in seen_ids:
                    continue
                seen_ids.add(str(art_id))

                # 詳細取得でファイルリストを確認
                time.sleep(0.3)
                art_detail = figshare_get_article(art_id)
                if not art_detail:
                    # 詳細取得失敗時はサマリで評価
                    art_detail = art_summary

                scored = score_figshare_article(
                    art_detail, target_vendor=vendor_filter,
                    target_nucleus=nucleus_filter
                )
                if scored and scored['score'] >= 8:
                    candidates.append(scored)
                    print(f"    [OK] [{scored['score']:2d}pt] {scored['title'][:70]}"
                          f" | vendor={scored['vendors']} | nuclei={scored['nuclei']}", flush=True)
            if len(articles) < 20:
                break
            time.sleep(1)
        time.sleep(1)

    print(f"  -> Figshare 候補: {len(candidates)} 件 (ユニーク {len(seen_ids)} 件検査)", flush=True)
    return candidates

# ---------------------------------------------------------------------------
# ダウンロード + 展開
# ---------------------------------------------------------------------------

def _detect_nmr_structure(extract_dir: Path) -> dict:
    """展開ディレクトリを走査し、FIDファイルの在否と推定ベンダーを返す。"""
    result = {'vendor': None, 'fid_dirs': [], 'fid_count': 0}

    bruker_fid  = list(extract_dir.rglob('fid'))
    bruker_ser  = list(extract_dir.rglob('ser'))
    bruker_acqu = list(extract_dir.rglob('acqus'))
    varian_fid  = list(extract_dir.rglob('fid'))  # 同名だが procpar の有無で区別
    procpar     = list(extract_dir.rglob('procpar'))
    jdf         = list(extract_dir.rglob('*.jdf'))

    has_procpar = len(procpar) > 0
    has_acqus   = len(bruker_acqu) > 0

    if has_procpar:
        result['vendor'] = 'varian'
        result['fid_dirs'] = [str(p.parent) for p in procpar]
        result['fid_count'] = len(procpar)
    elif has_acqus:
        result['vendor'] = 'bruker'
        result['fid_dirs'] = [str(p.parent) for p in (bruker_fid + bruker_ser)]
        result['fid_count'] = len(bruker_acqu)
    elif jdf:
        result['vendor'] = 'jeol'
        result['fid_dirs'] = [str(p) for p in jdf]
        result['fid_count'] = len(jdf)

    return result


def download_and_extract(candidate: dict, out_dir: str, dry_run: bool = False) -> dict | None:
    """候補ファイルをダウンロードし、NMR データを抽出する。"""
    src    = candidate['source']
    rec_id = candidate['record_id']
    title  = candidate['title'][:50].replace(' ', '_').replace('/', '-')
    safe_title = re.sub(r'[^\w\-]', '', title)
    dest_dir = Path(out_dir) / f"zenodo_{src}_{rec_id}_{safe_title}"

    dl_files = candidate.get('dl_files', [])
    if not dl_files:
        print(f"  [SKIP] {rec_id}: ダウンロード可能ファイルなし", flush=True)
        return None

    if dry_run:
        print(f"  [DRY] {rec_id}: DL予定 -> {dest_dir}", flush=True)
        for f in dl_files:
            print(f"        {f['name']} ({f.get('size', 0)//1024}KB)", flush=True)
        return None

    dest_dir.mkdir(parents=True, exist_ok=True)
    extracted_any = False

    for file_info in dl_files:
        fname = file_info['name']
        url   = file_info['url']
        if not url:
            continue

        # ファイルサイズチェック: 2GB以上はスキップ
        size_bytes = file_info.get('size', 0)
        if size_bytes > 2 * 1024 ** 3:
            print(f"  [SKIP] {fname}: {size_bytes//1024//1024}MB — 過大、スキップ", flush=True)
            continue

        print(f"  DL {fname} ({size_bytes//1024}KB) ...", end=' ', flush=True)
        raw = get_url(url, timeout=120, as_json=False)
        if raw is None:
            print("FAIL", flush=True)
            continue

        fpath = dest_dir / fname
        fpath.write_bytes(raw)
        print("OK", flush=True)

        # 展開
        try:
            ext_dir = dest_dir / fpath.stem
            if fname.endswith('.zip'):
                ext_dir.mkdir(exist_ok=True)
                with zipfile.ZipFile(io.BytesIO(raw)) as zf:
                    zf.extractall(ext_dir)
                extracted_any = True
            elif fname.endswith(('.tar.gz', '.tgz')):
                ext_dir.mkdir(exist_ok=True)
                with tarfile.open(fileobj=io.BytesIO(raw), mode='r:gz') as tf:
                    tf.extractall(ext_dir)
                extracted_any = True
            elif fname.endswith('.tar'):
                ext_dir.mkdir(exist_ok=True)
                with tarfile.open(fileobj=io.BytesIO(raw), mode='r:') as tf:
                    tf.extractall(ext_dir)
                extracted_any = True
        except Exception as e:
            print(f"  [WARN] 展開エラー {fname}: {e}", flush=True)

    if not extracted_any:
        return None

    # NMR 構造検出
    nmr_info = _detect_nmr_structure(dest_dir)
    print(f"  -> NMR 構造: vendor={nmr_info['vendor']} fid_count={nmr_info['fid_count']}", flush=True)

    return {
        'dest_dir':  str(dest_dir),
        'vendor':    nmr_info['vendor'],
        'fid_dirs':  nmr_info['fid_dirs'],
        'fid_count': nmr_info['fid_count'],
    }

# ---------------------------------------------------------------------------
# acqus / procpar 解析 (TopSpin バージョン・核種確認用)
# ---------------------------------------------------------------------------

TOPSPIN_TITLE_RE = re.compile(r'##TITLE=.*?TopSpin\s+([\d.]+)', re.IGNORECASE)
NUC1_ACQ_RE = re.compile(r'##\$NUC1\s*=\s*<?\s*([^>\s\r\n]+)>?')
PULPROG_ACQ_RE = re.compile(r'##\$PULPROG\s*=\s*<([^>]*)>')
SWH_ACQ_RE = re.compile(r'##\$SW_h\s*=\s*([\d.]+)')
TD_ACQ_RE = re.compile(r'##\$TD\s*=\s*(\d+)')
BF1_ACQ_RE = re.compile(r'##\$BF1\s*=\s*([\d.]+)')

VARIAN_TN_RE = re.compile(r'^tn\b.*?\n.*?"(\w+)"', re.MULTILINE)
VARIAN_SFRQ_RE = re.compile(r'^sfrq\b.*?\n.*?([\d.]+)', re.MULTILINE)
VARIAN_SEQFIL_RE = re.compile(r'^seqfil\b.*?\n.*?"([^"]+)"', re.MULTILINE)


def parse_acqus(acqus_path: Path) -> dict:
    """Bruker acqus ファイルを解析してパラメータを返す。"""
    try:
        text = acqus_path.read_text(encoding='latin-1', errors='replace')
    except Exception:
        return {}

    params = {}

    m = TOPSPIN_TITLE_RE.search(text)
    if m:
        params['software_version'] = f"TopSpin_{m.group(1)}"
        params['topspin_ver'] = m.group(1)

    m = NUC1_ACQ_RE.search(text)
    if m:
        nuc = m.group(1).strip('<>').strip()
        params['nucleus'] = NUCLEUS_NORM.get(nuc.lower(), nuc.upper())

    m = PULPROG_ACQ_RE.search(text)
    if m:
        params['experiment'] = m.group(1)

    m = BF1_ACQ_RE.search(text)
    if m:
        params['bf_mhz'] = float(m.group(1))

    m = SWH_ACQ_RE.search(text)
    if m:
        params['sw_hz'] = float(m.group(1))

    m = TD_ACQ_RE.search(text)
    if m:
        params['npts'] = int(m.group(1))

    return params


def parse_procpar(procpar_path: Path) -> dict:
    """Varian procpar ファイルを解析してパラメータを返す。"""
    try:
        text = procpar_path.read_text(encoding='latin-1', errors='replace')
    except Exception:
        return {}

    params = {}

    m = VARIAN_TN_RE.search(text)
    if m:
        nuc = m.group(1).strip()
        params['nucleus'] = NUCLEUS_NORM.get(nuc.lower(), nuc)

    m = VARIAN_SFRQ_RE.search(text)
    if m:
        params['bf_mhz'] = float(m.group(1))

    m = VARIAN_SEQFIL_RE.search(text)
    if m:
        params['experiment'] = m.group(1)

    return params

# ---------------------------------------------------------------------------
# レジストリ登録
# ---------------------------------------------------------------------------

REGISTRY_COLS = [
    'dataset_id', 'vendor', 'instrument', 'software_version', 'nucleus',
    'experiment', 'dim', 'source_dataset', 'rel_path', 'status', 'notes'
]


def _last_id_for_prefix(prefix: str, rows: list[dict]) -> int:
    """指定プレフィックスの最大連番を返す。"""
    max_n = 0
    pat = re.compile(rf'^{re.escape(prefix)}(\d+)$', re.IGNORECASE)
    for row in rows:
        m = pat.match(row.get('dataset_id', ''))
        if m:
            max_n = max(max_n, int(m.group(1)))
    return max_n


def read_registry(path: str) -> list[dict]:
    if not os.path.exists(path):
        return []
    with open(path, newline='', encoding='utf-8') as f:
        return list(csv.DictReader(f))


def write_registry(path: str, rows: list[dict]):
    with open(path, 'w', newline='', encoding='utf-8') as f:
        writer = csv.DictWriter(f, fieldnames=REGISTRY_COLS, extrasaction='ignore')
        writer.writeheader()
        writer.writerows(rows)


def register_entries(fid_dirs: list[str], vendor: str, source_label: str,
                     candidate: dict, registry_path: str) -> int:
    """ダウンロード済み FID ディレクトリをレジストリに登録する。"""
    rows = read_registry(registry_path)
    reg_paths = {row.get('rel_path', '') for row in rows}

    # IDプレフィックス決定
    if vendor == 'varian':
        prefix = 'ZN_V'
    elif vendor == 'bruker':
        prefix = 'ZN_B'
    elif vendor == 'jeol':
        prefix = 'ZN_J'
    else:
        prefix = 'ZN_X'

    next_num = _last_id_for_prefix(prefix, rows) + 1
    new_rows = []

    for fid_path_abs in fid_dirs:
        fid_path = Path(fid_path_abs)
        rel = os.path.relpath(fid_path_abs, '.').replace('\\', '/')

        if rel in reg_paths:
            print(f"  [SKIP] 既登録: {rel}", flush=True)
            continue

        # パラメータ解析
        params = {}
        if vendor == 'bruker':
            acqus_p = fid_path / 'acqus'
            if not acqus_p.exists():
                acqus_p = fid_path.parent / 'acqus'
            if acqus_p.exists():
                params = parse_acqus(acqus_p)
        elif vendor == 'varian':
            procpar_p = fid_path / 'procpar'
            if not procpar_p.exists():
                procpar_p = fid_path.parent / 'procpar'
            if procpar_p.exists():
                params = parse_procpar(procpar_p)

        nucleus    = params.get('nucleus', '?')
        sw_ver     = params.get('software_version', '?')
        experiment = params.get('experiment', '?')
        bf_mhz     = params.get('bf_mhz', '')
        bf_str     = f" {bf_mhz:.1f}MHz" if bf_mhz else ''

        dataset_id = f"{prefix}{next_num:03d}"
        next_num  += 1

        ts_ver = candidate.get('topspin_ver', '')
        note   = (f"Zenodo/Figshare: {candidate['url']};"
                  f" {candidate['title'][:60]}"
                  + (f"; TopSpin{ts_ver}" if ts_ver else '')
                  + bf_str)

        row = {
            'dataset_id':      dataset_id,
            'vendor':          vendor.capitalize(),
            'instrument':      '?',
            'software_version': sw_ver,
            'nucleus':         nucleus,
            'experiment':      experiment,
            'dim':             1,
            'source_dataset':  source_label,
            'rel_path':        rel,
            'status':          'pending',
            'notes':           note,
        }
        new_rows.append(row)
        print(f"  + {dataset_id}: {rel}", flush=True)

    if new_rows:
        write_registry(registry_path, rows + new_rows)
        print(f"  -> {len(new_rows)} 件をレジストリに追加", flush=True)
    return len(new_rows)

# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------

def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        description='Zenodo / Figshare で NMR 生データを検索・ダウンロードする',
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    p.add_argument('--scan',     action='store_true', help='Zenodo/Figshare をスキャン')
    p.add_argument('--download', action='store_true', help='candidates.json からダウンロード')
    p.add_argument('--register', action='store_true', help='ダウンロード後にレジストリ登録')
    p.add_argument('--source',   choices=['zenodo', 'figshare', 'both'], default='both',
                   help='検索ソース (default: both)')
    p.add_argument('--vendor',   choices=['varian', 'bruker', 'jeol'], default=None,
                   help='ベンダーフィルタ (default: 全て)')
    p.add_argument('--nucleus',  choices=['1H', '13C', '31P', '19F'], default=None,
                   help='核種フィルタ (default: 全て)')
    p.add_argument('--dry-run',  action='store_true', help='DL なしで候補を表示')
    p.add_argument('--limit',    type=int, default=5,
                   help='ダウンロード上限 (default: 5)')
    p.add_argument('--out',      default=OUT_BASE, help=f'出力先 (default: {OUT_BASE})')
    p.add_argument('--candidates', default=CANDIDATES_JSON,
                   help=f'candidates JSON (default: {CANDIDATES_JSON})')
    p.add_argument('--registry', default=REGISTRY_CSV,
                   help=f'レジストリ CSV (default: {REGISTRY_CSV})')
    return p


def cmd_scan(args) -> list[dict]:
    """スキャンモード: 候補を収集して JSON に保存。"""
    candidates: list[dict] = []

    if args.source in ('zenodo', 'both'):
        zen_cands = scan_zenodo(
            vendor_filter=args.vendor,
            nucleus_filter=args.nucleus,
            dry_run=args.dry_run,
        )
        candidates.extend(zen_cands)

    if args.source in ('figshare', 'both'):
        fig_cands = scan_figshare(
            vendor_filter=args.vendor,
            nucleus_filter=args.nucleus,
            dry_run=args.dry_run,
        )
        candidates.extend(fig_cands)

    # スコア降順でソート・重複除去
    seen = set()
    deduped = []
    for c in sorted(candidates, key=lambda x: x['score'], reverse=True):
        key = (c['source'], c['record_id'])
        if key not in seen:
            seen.add(key)
            deduped.append(c)

    print(f"\n=== スキャン結果サマリ ===")
    print(f"  総候補数: {len(deduped)} 件")
    for v in ['varian', 'bruker', 'jeol']:
        n = sum(1 for c in deduped if v in c.get('vendors', []))
        if n:
            print(f"  {v.capitalize()}: {n} 件")

    Path(args.candidates).parent.mkdir(parents=True, exist_ok=True)
    with open(args.candidates, 'w', encoding='utf-8') as f:
        json.dump(deduped, f, ensure_ascii=False, indent=2)
    print(f"\n  -> 候補リスト保存: {args.candidates}", flush=True)
    return deduped


def cmd_download(args, candidates: list[dict] = None):
    """ダウンロードモード: candidates.json から上位 N 件をDL。"""
    if candidates is None:
        if not os.path.exists(args.candidates):
            print(f"[ERROR] candidates ファイルが見つかりません: {args.candidates}", flush=True)
            print("  先に --scan を実行してください。", flush=True)
            sys.exit(1)
        with open(args.candidates, encoding='utf-8') as f:
            candidates = json.load(f)

    if not candidates:
        print("[INFO] 候補なし。終了。", flush=True)
        return

    # ベンダー/スコアでフィルタ
    if args.vendor:
        candidates = [c for c in candidates if args.vendor in c.get('vendors', [])]

    # スコア降順・上位 N 件
    candidates = sorted(candidates, key=lambda x: x['score'], reverse=True)[:args.limit]

    print(f"\n=== ダウンロード ({len(candidates)} 件) ===", flush=True)
    total_registered = 0

    for i, cand in enumerate(candidates, 1):
        print(f"\n[{i}/{len(candidates)}] {cand['title'][:70]}", flush=True)
        print(f"  URL: {cand['url']}", flush=True)
        print(f"  スコア: {cand['score']}pt | vendors: {cand['vendors']}", flush=True)

        result = download_and_extract(cand, args.out, dry_run=args.dry_run)

        if result and args.register and not args.dry_run:
            if result['fid_dirs']:
                source_label = f"zenodo_{cand['record_id']}"
                n = register_entries(
                    fid_dirs=result['fid_dirs'],
                    vendor=result['vendor'] or (cand['vendors'][0] if cand['vendors'] else 'unknown'),
                    source_label=source_label,
                    candidate=cand,
                    registry_path=args.registry,
                )
                total_registered += n
            else:
                print(f"  [WARN] NMR FID ディレクトリが見つかりませんでした", flush=True)

    if args.register and not args.dry_run:
        print(f"\n=== レジストリ登録完了: {total_registered} 件 ===", flush=True)


def main():
    parser = build_parser()
    args   = parser.parse_args()

    if not args.scan and not args.download:
        parser.print_help()
        sys.exit(0)

    print(f"[{datetime.now().strftime('%H:%M:%S')}] search_zenodo_nmr.py 開始", flush=True)
    print(f"  source={args.source}, vendor={args.vendor}, nucleus={args.nucleus}", flush=True)
    print(f"  dry_run={args.dry_run}, limit={args.limit}", flush=True)

    candidates = None
    if args.scan:
        candidates = cmd_scan(args)

    if args.download:
        cmd_download(args, candidates=candidates)

    print(f"\n[{datetime.now().strftime('%H:%M:%S')}] 完了", flush=True)


if __name__ == '__main__':
    main()
