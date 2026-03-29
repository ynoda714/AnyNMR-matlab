"""Metabolomics Workbench 2D NMR raw データをダウンロードして展開する。"""
import urllib.request
import json
import os
import zipfile
import io

HEADERS = {'User-Agent': 'Mozilla/5.0 NMR-collector'}
DL_BASE = 'https://www.metabolomicsworkbench.org/studydownload'
DEST_BASE = 'data/external'

# ダウンロード対象: HC-HSQC x2 + 2D-1H-1H x1
TARGETS = [
    {'study_id': 'ST001446', 'exp_type': 'HC-HSQC', 'folder': 'ST001446_wb_hsqc'},
    {'study_id': 'ST001462', 'exp_type': 'HC-HSQC', 'folder': 'ST001462_wb_hsqc'},
    {'study_id': 'ST001284', 'exp_type': '2D-1H-1H', 'folder': 'ST001284_wb_2d_1h1h'},
]


def download_and_extract(study_id, dest_dir):
    url = f'{DL_BASE}/{study_id}.zip'
    print(f'Downloading {url} ...')
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=120) as r:
        data = r.read()
    print(f'  Downloaded: {len(data)/1024/1024:.1f} MB')

    os.makedirs(dest_dir, exist_ok=True)
    with zipfile.ZipFile(io.BytesIO(data)) as zf:
        names = zf.namelist()
        print(f'  ZIP contents ({len(names)} files):')
        for n in names[:30]:
            print(f'    {n}')
        if len(names) > 30:
            print(f'    ... ({len(names) - 30} more)')
        zf.extractall(dest_dir)
    print(f'  Extracted to: {dest_dir}')
    return names


if __name__ == '__main__':
    for t in TARGETS:
        sid = t['study_id']
        dest = os.path.join(DEST_BASE, t['folder'])
        print(f'\n=== {sid} [{t["exp_type"]}] ===')
        try:
            names = download_and_extract(sid, dest)
            print(f'  Done. {len(names)} files extracted.')
        except Exception as e:
            print(f'  ERROR: {e}')
