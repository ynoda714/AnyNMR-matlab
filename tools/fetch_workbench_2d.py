"""Metabolomics Workbench で COSY/HSQC 2D NMR スタディを検索し、raw data を取得するスクリプト。"""

import urllib.request
import json
import os
import zipfile
import io
import time

HEADERS = {'User-Agent': 'Mozilla/5.0 NMR-collector'}
BASE = 'https://www.metabolomicsworkbench.org/rest'


def get_json(url, timeout=15):
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read())


def get_raw(url, timeout=15):
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


def search_nmr_studies_by_title(keyword='NMR'):
    """スタディタイトルでNMR関連スタディを検索。"""
    url = f'{BASE}/study/study_title/{keyword}/summary'
    try:
        data = get_json(url)
        if isinstance(data, dict):
            return [data]
        return data
    except Exception as e:
        print(f'  search error: {e}')
        return []


def get_analysis_info(study_id):
    """スタディのanalysisリストを取得。"""
    url = f'{BASE}/study/study_id/{study_id}/analysis'
    try:
        data = get_json(url)
        return data
    except Exception as e:
        return {}


def get_study_rawfiles(study_id):
    """スタディのraw dataファイル一覧を取得。"""
    url = f'{BASE}/study/study_id/{study_id}/rawdatafile'
    try:
        data = get_json(url, timeout=20)
        return data
    except Exception as e:
        return {}


def scan_all_nmr_for_2d():
    """NMR analysis_type 全スタディの experiment type をスキャンして 2D を返す。"""
    print('Fetching all NMR studies...')
    url = f'{BASE}/study/study_title/NMR/summary'
    all_data = get_json(url, timeout=30)
    if not isinstance(all_data, dict):
        print('Unexpected response')
        return []

    nmr_studies = [s for s in all_data.values()
                   if isinstance(s, dict) and s.get('analysis_type', '').upper() == 'NMR']
    print(f'NMR analysis_type studies: {len(nmr_studies)}')

    keywords_2d = ['cosy', 'hsqc', 'hmbc', 'tocsy', 'noesy', '2d', 'heteronuclear']
    found_2d = []

    for i, s in enumerate(nmr_studies):
        sid = s['study_id']
        url2 = f'{BASE}/study/study_id/{sid}/analysis'
        try:
            adata = get_json(url2, timeout=10)
            if not isinstance(adata, dict):
                continue
            exp = adata.get('nmr_experiment_type', '').lower()
            title = s.get('study_title', '')
            if any(w in exp for w in keywords_2d):
                entry = {
                    'study_id': sid,
                    'analysis_id': adata.get('analysis_id', ''),
                    'exp_type': adata.get('nmr_experiment_type', ''),
                    'instrument': adata.get('nmr_instrument_type', ''),
                    'freq': adata.get('spectrometer_frequency', ''),
                    'title': title,
                }
                print(f'  2D FOUND: {sid} [{adata.get("nmr_experiment_type","")}] {title[:55]}')
                found_2d.append(entry)
        except Exception:
            pass
        if i % 20 == 0:
            import sys
            sys.stdout.write(f'\r  scanned {i}/{len(nmr_studies)}...  ')
            sys.stdout.flush()
        time.sleep(0.1)

    print()
    return found_2d


def check_raw_data_access(study_id, analysis_id):
    """スタディのraw dataアクセスを確認。"""
    print(f'  Checking raw data for {study_id} ({analysis_id}):')
    # rawdatafile
    for endpoint in ['rawdatafile', 'mzdata']:
        try:
            url = f'{BASE}/study/study_id/{study_id}/{endpoint}'
            data = get_json(url, timeout=15)
            print(f'    [{endpoint}]: {str(data)[:200]}')
        except Exception as e:
            print(f'    [{endpoint}] error: {e}')

    # Download page
    try:
        url = (f'https://www.metabolomicsworkbench.org/data/'
               f'DRCCStudySummary.php?Mode=SetupRawDataDownload&StudyID={study_id}')
        data = get_raw(url, timeout=30)
        print(f'    [download_page]: {len(data)} bytes | {data[:150]}')
    except Exception as e:
        print(f'    [download_page] error: {e}')


if __name__ == '__main__':
    print('=== Metabolomics Workbench 2D NMR Search ===\n')

    results = scan_all_nmr_for_2d()

    print(f'\n=== Results: {len(results)} 2D NMR studies ===')
    for r in results:
        print(f'  {r["study_id"]}: [{r["exp_type"]}] {r["freq"]} | {r["title"][:55]}')

    if results:
        print('\n=== Raw Data Access Check ===')
        for candidate in results[:3]:
            check_raw_data_access(candidate['study_id'], candidate['analysis_id'])
