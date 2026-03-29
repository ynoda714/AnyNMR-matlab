"""
dataset_registry.csv に未登録の外部データセットを追記する。

追加対象:
  - Xu et al. 2D NMR raw data  → XU2D_001–005 (J-res/COSY/TOCSY/HSQC/HMBC)
  - Rutin JEOL 2D              → J003–J005 (COSY/HMBC/HSQC)
  - MRRC_Bruker                → MRRC-B-* (TopSpin版ごとに代表1実験)
  - MRRC_JEOL                  → MRRC-J-* (JDF + NMRPipe)
  - MPDB_NIBN                  → MPDB_* (JCAMP-DX, status=skip)
  - test_data_v0.4-dev         → NMRGL_* (agilent/bruker/simpson)
  - all_none_test_example_data → NMREX_* (separate/coadd)
"""
import csv
import os

REGISTRY = 'data/list/dataset_registry.csv'
FIELDNAMES = [
    'dataset_id', 'vendor', 'instrument', 'software_version',
    'nucleus', 'experiment', 'dim', 'source_dataset',
    'rel_path', 'status', 'notes',
]

rows = []

# ─────────────────────────────────────────────────
# 1. Xu et al. 2D NMR raw data (experiments 2–6)
# ─────────────────────────────────────────────────
xu2d_exps = {
    '2': ('Jresqfpr', '2D', '1H',    'J-res'),
    '3': ('cosygppr', '2D', '1H',    'COSY'),
    '4': ('dipsi2',   '2D', '1H',    'TOCSY'),
    '5': ('hsqcetgp', '2D', '1H13C', 'HSQC'),
    '6': ('HMBCgp',   '2D', '1H13C', 'HMBC'),
}
for i, (d, (pp, dim, nuc, exp)) in enumerate(sorted(xu2d_exps.items()), 1):
    rows.append({
        'dataset_id':      f'XU2D_{i:03d}',
        'vendor':          'Bruker',
        'instrument':      'Bruker_AVANCE600_CPQCI',
        'software_version': 'TopSpin_3.2',
        'nucleus':         nuc,
        'experiment':      exp,
        'dim':             '2',
        'source_dataset':  'Xu_et_al_2D',
        'rel_path':        f'data/external/Xu et al. 2D NMR raw data/{d}',
        'status':          'pending',
        'notes':           f'Urine {exp} {nuc}; PULPROG~{pp}; BF1=600.13MHz; Xu et al. 補足生データ',
    })

# ─────────────────────────────────────────────────
# 2. Rutin JEOL 2D  (J003–J005)
# ─────────────────────────────────────────────────
rutin_base = 'data/external/Rutin_NMRdata_400MHz_DMSOd6_Jeol/Rutin_NMRdata_400MHz_DMSOd6_Jeol'
rutin_2d = [
    ('J003', 'Rutin_3080ug200uL_DMSOd6_COSY_400MHz_Jeol.jdf',  'COSY',  '1H',    '20.0'),
    ('J004', 'Rutin_3080ug200uL_DMSOd6_HMBC_400MHz_Jeol.jdf',  'HMBC',  '1H13C', '32.0'),
    ('J005', 'Rutin_3080ug200uL_DMSOd6_HSQC_400MHz_Jeol.jdf',  'HSQC',  '1H13C', '32.0'),
]
for did, fname, exp, nuc, size in rutin_2d:
    rows.append({
        'dataset_id':      did,
        'vendor':          'JEOL',
        'instrument':      'JEOL_ECZ400S',
        'software_version': 'Delta_5.x',
        'nucleus':         nuc,
        'experiment':      exp,
        'dim':             '2',
        'source_dataset':  'in-house_Rutin',
        'rel_path':        f'{rutin_base}/{fname}',
        'status':          'pending',
        'notes':           f'Rutin in DMSO-d6; {exp}; BF=399.78MHz; ~{size}MB',
    })

# ─────────────────────────────────────────────────
# 3. MRRC_Bruker — TopSpin版ごとに experiment/1 を代表エントリとして登録
# ─────────────────────────────────────────────────
import re

def read_acqus_param(fpath, key):
    """acqus / acqu から ##$KEY= <value> または ##$KEY= number を読む。"""
    if not os.path.isfile(fpath):
        return ''
    with open(fpath, encoding='latin-1') as f:
        content = f.read()
    m = re.search(rf'\${key}=\s*<([^>]*)>', content, re.M)
    if m:
        return m.group(1).strip()
    m = re.search(rf'\${key}=\s*([0-9.]+)', content, re.M)
    if m:
        return m.group(1).strip()
    return ''

mrrc_bruker_versions = [
    ('TOPSPIN-1.2', 'TopSpin_1.2'),
    ('TOPSPIN-1.3', 'TopSpin_1.3'),
    ('TOPSPIN-2.1', 'TopSpin_2.1'),
    ('TOPSPIN-3.0', 'TopSpin_3.0'),
    ('TOPSPIN-3.2', 'TopSpin_3.2'),
    ('TOPSPIN-3.5', 'TopSpin_3.5'),
    ('TOPSPIN-4.0', 'TopSpin_4.0'),
    ('TOPSPIN-4.1', 'TopSpin_4.1'),
    ('Topspin',     'TopSpin_unknown'),
    ('XwinNMR',     'XwinNMR_unknown'),
    ('XWINNMR-1.1', 'XwinNMR_1.1'),
    ('XWINNMR-1.3', 'XwinNMR_1.3'),
    ('winNMR',      'winNMR'),
    ('ParaVision',  'ParaVision'),
]
mrrc_base = 'data/external/MRRC_Bruker'

suffix_map = {
    'TOPSPIN-1.2': 'TS12', 'TOPSPIN-1.3': 'TS13', 'TOPSPIN-2.1': 'TS21',
    'TOPSPIN-3.0': 'TS30', 'TOPSPIN-3.2': 'TS32', 'TOPSPIN-3.5': 'TS35',
    'TOPSPIN-4.0': 'TS40', 'TOPSPIN-4.1': 'TS41',
    'Topspin': 'TS_new', 'XwinNMR': 'XWIN',
    'XWINNMR-1.1': 'XWIN11', 'XWINNMR-1.3': 'XWIN13',
    'winNMR': 'WINNMR', 'ParaVision': 'PV',
}

for ver_folder, sw_ver in mrrc_bruker_versions:
    ver_path = os.path.join(mrrc_base, ver_folder)
    if not os.path.isdir(ver_path):
        continue
    # 最初の実験番号フォルダを代表として使う
    exp_dirs = sorted([d for d in os.listdir(ver_path)
                       if os.path.isdir(os.path.join(ver_path, d))])
    if not exp_dirs:
        # サブフォルダ(1D,2D,Topspin4)がある場合は1レベル下へ
        subdirs = [d for d in os.listdir(ver_path) if os.path.isdir(os.path.join(ver_path, d))]
        for sub in subdirs:
            sub_path = os.path.join(ver_path, sub)
            sub_exp_dirs = sorted([d for d in os.listdir(sub_path)
                                   if os.path.isdir(os.path.join(sub_path, d))])
            if sub_exp_dirs:
                exp_dirs = sub_exp_dirs
                ver_path = sub_path
                break
        if not exp_dirs:
            continue

    rep_exp = exp_dirs[0]
    rep_path = os.path.join(ver_path, rep_exp)
    acqus_f = os.path.join(rep_path, 'acqus')
    acqu_f  = os.path.join(rep_path, 'acqu')

    pp   = read_acqus_param(acqus_f, 'PULPROG') or read_acqus_param(acqu_f, 'PULPROG')
    nuc1 = read_acqus_param(acqus_f, 'NUC1')    or read_acqus_param(acqu_f, 'NUC1') or '?'
    bf1  = read_acqus_param(acqus_f, 'BF1')     or read_acqus_param(acqu_f, 'BF1') or '?'
    parmode = read_acqus_param(acqus_f, 'PARMODE') or '0'
    dim_val  = str(int(parmode) + 1) if parmode.isdigit() else '1'

    did = f'MRRC-B-{suffix_map.get(ver_folder, ver_folder)}'
    rel = os.path.join(mrrc_base, ver_folder, rep_exp).replace('\\', '/').replace(
        mrrc_base + '/', 'data/external/MRRC_Bruker/')
    rows.append({
        'dataset_id':      did,
        'vendor':          'Bruker',
        'instrument':      f'Bruker_{sw_ver}',
        'software_version': sw_ver,
        'nucleus':         nuc1,
        'experiment':      pp or 'unknown',
        'dim':             dim_val,
        'source_dataset':  'MRRC_Bruker_test',
        'rel_path':        f'data/external/MRRC_Bruker/{ver_folder}/{rep_exp}',
        'status':          'pending',
        'notes':           f'MRRC 互換性テストスイート; {ver_folder}; exp#{rep_exp}; NUC1={nuc1}; PULPROG={pp}; BF1={bf1}MHz',
    })

# ─────────────────────────────────────────────────
# 4. MRRC_JEOL
# ─────────────────────────────────────────────────
mrrc_jeol_files = [
    ('MRRC-J-001', 'proton-NMR-spectrum-1.jdf',           'JEOL', '1D', '1H',    '1D'),
    ('MRRC-J-002', 'proton-NMR-spectrumHz-1.jdf',         'JEOL', '1D', '1H',    '1D (Hz-ref)'),
    ('MRRC-J-003', 'Bruker_Tir-1.jdf',                    'JEOL', '1D', '1H',    '1D T1ir JDF'),
    ('MRRC-J-004', '2D/indanone_hsqc_std-1.jdf',          'JEOL', '2D', '1H13C', '2D HSQC std (indanone)'),
    ('MRRC-J-005', '2D/BrukerFleurFile-1.jdf',            'JEOL', '2D', '1H',    '32MB 2D COSY/NOESY JDF'),
]
for did, fname, vend, dim_val, nuc, exp in mrrc_jeol_files:
    rows.append({
        'dataset_id':      did,
        'vendor':          vend,
        'instrument':      'JEOL_unknown',
        'software_version': 'Delta_unknown',
        'nucleus':         nuc,
        'experiment':      exp,
        'dim':             '2' if dim_val == '2D' else '1',
        'source_dataset':  'MRRC_JEOL',
        'rel_path':        f'data/external/MRRC_JEOL/{fname}',
        'status':          'pending',
        'notes':           f'MRRC JEOL サンプル; {fname}',
    })
# NMRPipe test.fid
rows.append({
    'dataset_id':      'MRRC-J-006',
    'vendor':          'NMRPipe',
    'instrument':      'unknown',
    'software_version': 'NMRPipe_unknown',
    'nucleus':         '1H',
    'experiment':      'unknown',
    'dim':             '1',
    'source_dataset':  'MRRC_JEOL',
    'rel_path':        'data/external/MRRC_JEOL/2D/test.fid',
    'status':          'skip',
    'notes':           'NMRPipe フォーマット; curren パーサー未対応',
})

# ─────────────────────────────────────────────────
# 5. MPDB_NIBN (JCAMP-DX, パーサー未対応)
# ─────────────────────────────────────────────────
mpdb_files = [
    ('MPDB_001', 'Barbaloin.jdx'),
    ('MPDB_002', 'Glabridin.jdx'),
    ('MPDB_003', 'wogonin_PROTON-1.jdx'),
]
for did, fname in mpdb_files:
    rows.append({
        'dataset_id':      did,
        'vendor':          'JCAMP-DX',
        'instrument':      'unknown',
        'software_version': 'unknown',
        'nucleus':         '1H',
        'experiment':      '1D',
        'dim':             '1',
        'source_dataset':  'MPDB_NIBN',
        'rel_path':        f'data/external/MPDB_NIBN/{fname}',
        'status':          'skip',
        'notes':           'JCAMP-DX 処理済みスペクトル; 生 FID ではない; パーサー未対応',
    })

# ─────────────────────────────────────────────────
# 6. test_data_v0.4-dev (nmrglue)
# ─────────────────────────────────────────────────
nmrgl_dirs = [
    ('NMRGL_001', 'agilent_1d',       'Varian', '1',  '1H',    '1D',     'Agilent/Varian 1D テストデータ'),
    ('NMRGL_002', 'agilent_2d',       'Varian', '2',  '1H',    '2D',     'Agilent/Varian 2D テストデータ'),
    ('NMRGL_003', 'agilent_2d_tppi',  'Varian', '2',  '1H',    '2D-TPPI','Agilent/Varian 2D TPPI テストデータ'),
    ('NMRGL_004', 'agilent_3d',       'Varian', '3',  '1H',    '3D',     'Agilent/Varian 3D テストデータ (107MB)'),
    ('NMRGL_005', 'agilent_4d',       'Varian', '4',  '1H',    '4D',     'Agilent/Varian 4D テストデータ (16MB)'),
    ('NMRGL_006', 'bruker_1d',        'Bruker', '1',  '1H',    '1D',     'Bruker 1D テストデータ'),
    ('NMRGL_007', 'bruker_2d',        'Bruker', '2',  '1H',    '2D',     'Bruker 2D テストデータ'),
    ('NMRGL_008', 'bruker_3d',        'Bruker', '3',  '1H',    '3D',     'Bruker 3D テストデータ (87MB)'),
    ('NMRGL_009', 'simpson_1d',       'Simpson','1',  '1H',    '1D-sim', 'SIMPSON 1D シミュレーション'),
    ('NMRGL_010', 'simpson_2d',       'Simpson','2',  '1H',    '2D-sim', 'SIMPSON 2D シミュレーション'),
]
for did, dname, vend, dim_val, nuc, exp, note in nmrgl_dirs:
    rows.append({
        'dataset_id':      did,
        'vendor':          vend,
        'instrument':      f'{vend}_test',
        'software_version': 'nmrglue_v0.4',
        'nucleus':         nuc,
        'experiment':      exp,
        'dim':             dim_val,
        'source_dataset':  'nmrglue_test_v0.4',
        'rel_path':        f'data/external/test_data_v0.4-dev/{dname}',
        'status':          'pending',
        'notes':           note + '; nmrglue Google Code Archive',
    })

# ─────────────────────────────────────────────────
# 7. all_none_test_example_data (nmrglue example)
# ─────────────────────────────────────────────────
nmrex_entries = [
    ('NMREX_001', 'separate/separate_1d_varian', 'Varian', '1', '1H',  '1D',  'nmrglue example: Varian 1D separate files'),
    ('NMREX_002', 'separate/separate_2d_varian', 'Varian', '2', '1H',  '2D',  'nmrglue example: Varian 2D arrayed (52MB)'),
    ('NMREX_003', 'separate/separate_2d_bruker', 'Bruker', '2', '1H',  '2D',  'nmrglue example: Bruker 2D arrayed (36MB)'),
    ('NMREX_004', 'coadd',                       'Varian', '1', '1H',  '1D',  'nmrglue example: co-added NMR data'),
    ('NMREX_005', 'fitting_data',                'Varian', '1', '1H',  'T1',  'nmrglue example: T1 measurement fitting data'),
]
for did, dname, vend, dim_val, nuc, exp, note in nmrex_entries:
    rows.append({
        'dataset_id':      did,
        'vendor':          vend,
        'instrument':      f'{vend}_test',
        'software_version': 'nmrglue_example',
        'nucleus':         nuc,
        'experiment':      exp,
        'dim':             dim_val,
        'source_dataset':  'nmrglue_example',
        'rel_path':        f'data/external/all_none_test_example_data/{dname}',
        'status':          'pending',
        'notes':           note + '; nmrglue Google Code Archive',
    })

# ─────────────────────────────────────────────────
# 書き込み
# ─────────────────────────────────────────────────
print(f'Adding {len(rows)} new registry entries...')
with open(REGISTRY, 'a', newline='', encoding='utf-8') as f:
    writer = csv.DictWriter(f, fieldnames=FIELDNAMES)
    writer.writerows(rows)

# 集計
counts = {}
for r in rows:
    src = r['source_dataset']
    counts[src] = counts.get(src, 0) + 1

print('\nSummary:')
for src, n in counts.items():
    print(f'  {src}: {n}')
print(f'\nTotal new: {len(rows)}')
