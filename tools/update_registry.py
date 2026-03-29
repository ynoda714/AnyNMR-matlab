"""dataset_registry.csv に新しいエントリを追加する。"""
import os
import csv

REGISTRY_PATH = 'data/list/dataset_registry.csv'

# 追加するエントリを生成
new_rows = []

# ── MTBLS100: Varian 1D 1H saliva (500MHz Inova) ──────────────────────────
mtbls100_base = 'data/external/MTBLS100_varian_saliva_1H'
mtbls100_samples = sorted([
    d for d in os.listdir(mtbls100_base)
    if os.path.isdir(os.path.join(mtbls100_base, d))
])
for i, sample in enumerate(mtbls100_samples, 1):
    new_rows.append({
        'dataset_id': f'ML100_{i:03d}',
        'vendor': 'Varian',
        'instrument': 'Varian_Inova_500MHz',
        'software_version': 'VnmrJ_unknown',
        'nucleus': '1H',
        'experiment': 'presat',
        'dim': '1',
        'source_dataset': 'MTBLS100_saliva',
        'rel_path': f'{mtbls100_base}/{sample}',
        'status': 'pending',
        'notes': f'Human saliva; 500MHz Inova; presaturation; Wishart lab; MTBLS100',
    })

# ── MTBLS116: Varian 1D 1H coral (500MHz Unity Inova) ─────────────────────
mtbls116_base = 'data/external/MTBLS116_varian_coral_1H'
mtbls116_samples = sorted([
    d for d in os.listdir(mtbls116_base)
    if os.path.isdir(os.path.join(mtbls116_base, d))
])
for i, sample in enumerate(mtbls116_samples, 1):
    new_rows.append({
        'dataset_id': f'ML116_{i:03d}',
        'vendor': 'Varian',
        'instrument': 'Varian_Unity_Inova_500MHz',
        'software_version': 'VnmrJ_unknown',
        'nucleus': '1H',
        'experiment': '1D',
        'dim': '1',
        'source_dataset': 'MTBLS116_coral',
        'rel_path': f'{mtbls116_base}/{sample}',
        'status': 'pending',
        'notes': f'Coral metabolomics Hawaii; 500MHz Unity Inova; MTBLS116',
    })

# ── ST001446: Varian 2D gHSQCAD colon (600MHz) ────────────────────────────
wb446_base = 'data/external/ST001446_wb_hsqc/raw/raw_data'
wb446_samples = sorted([
    d for d in os.listdir(wb446_base)
    if os.path.isdir(os.path.join(wb446_base, d))
])
for i, sample in enumerate(wb446_samples, 1):
    new_rows.append({
        'dataset_id': f'WB446_{i:03d}',
        'vendor': 'Varian',
        'instrument': 'Varian_Inova_600MHz',
        'software_version': 'VnmrJ_unknown',
        'nucleus': '1H13C',
        'experiment': 'gHSQCAD',
        'dim': '2',
        'source_dataset': 'ST001446_wb_hsqc_colon',
        'rel_path': f'{wb446_base}/{sample}',
        'status': 'pending',
        'notes': 'Lung injury GVH colon; 2D 1H-13C gHSQCAD; 13C6-Glucose isotope; ST001446',
    })

# ── ST001462: Varian 2D gHSQCAD plasma (600MHz) ───────────────────────────
wb462_base = 'data/external/ST001462_wb_hsqc/raw/raw_data'
wb462_samples = sorted([
    d for d in os.listdir(wb462_base)
    if os.path.isdir(os.path.join(wb462_base, d))
])
for i, sample in enumerate(wb462_samples, 1):
    new_rows.append({
        'dataset_id': f'WB462_{i:03d}',
        'vendor': 'Varian',
        'instrument': 'Varian_Inova_600MHz',
        'software_version': 'VnmrJ_unknown',
        'nucleus': '1H13C',
        'experiment': 'gHSQCAD',
        'dim': '2',
        'source_dataset': 'ST001462_wb_hsqc_plasma',
        'rel_path': f'{wb462_base}/{sample}',
        'status': 'pending',
        'notes': 'Lung injury GVH plasma; 2D 1H-13C gHSQCAD; 13C6-Glucose isotope; ST001462',
    })

# ── ST001284: Bruker 1D noesypr1d (600MHz, labeled 2D-1H-1H in Workbench) ─
wb284_base = 'data/external/ST001284_wb_2d_1h1h/raw'
wb284_samples = sorted([
    d for d in os.listdir(wb284_base)
    if os.path.isdir(os.path.join(wb284_base, d))
])
for i, sample in enumerate(wb284_samples, 1):
    new_rows.append({
        'dataset_id': f'WB284_{i:03d}',
        'vendor': 'Bruker',
        'instrument': 'Bruker_AVANCE_600MHz',
        'software_version': 'TopSpin_unknown',
        'nucleus': '1H',
        'experiment': 'noesypr1d',
        'dim': '1',
        'source_dataset': 'ST001284_wb_pex_nmr',
        'rel_path': f'{wb284_base}/{sample}/2',
        'status': 'pending',
        'notes': 'PEX aqueous humor; Bruker 600MHz noesypr1d; ST001284 (labeled 2D-1H-1H in Workbench)',
    })

# 書き込み
print(f'Adding {len(new_rows)} new entries...')
with open(REGISTRY_PATH, 'a', newline='', encoding='utf-8') as f:
    writer = csv.DictWriter(f, fieldnames=[
        'dataset_id', 'vendor', 'instrument', 'software_version',
        'nucleus', 'experiment', 'dim', 'source_dataset', 'rel_path', 'status', 'notes'
    ])
    writer.writerows(new_rows)

print(f'Done. Summary:')
print(f'  MTBLS100 (Varian 1D saliva):   {len(mtbls100_samples)}')
print(f'  MTBLS116 (Varian 1D coral):    {len(mtbls116_samples)}')
print(f'  ST001446 (Varian 2D HSQC colon):  {len(wb446_samples)}')
print(f'  ST001462 (Varian 2D HSQC plasma): {len(wb462_samples)}')
print(f'  ST001284 (Bruker 1D noesypr1d):   {len(wb284_samples)}')
print(f'  Total new: {len(new_rows)}')
