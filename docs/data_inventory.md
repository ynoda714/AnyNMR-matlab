# データ在庫管理 — data/external/

> ディスク上のNMRデータ在庫と `dataset_registry.csv` の管理状況を集約する。
> バッチ検証結果 → [`docs/batch_validation.md`](batch_validation.md)
> マイルストーン管理 → [`PLAN.md`](../PLAN.md)

---

## ディスク在庫サマリ (2026-03-23 更新)

> 全データは `data/external/` 配下に格納。`.gitignore` で Git 非追跡。

### JEOL ECZ 400MHz — Centre College Chemserv

| コレクション | フォルダ | JDF 件数 | 主な実験タイプ | 備考 |
|---|---|---|---|---|
| chemserv_organic | `chemserv_jeol/organic/` | **1,647** | 1H zg (FID のみ) | 学部有機化学コース |
| chemserv_research | `chemserv_jeol_research/KYoung/` | **1,608** | 1H/13C/31P/195Pt/COSY/HSQC/HMBC | 多核種・2D NUS |
| chemserv_research | `chemserv_jeol_research/EWachter/` | **614** | 1H/13C/DEPT/COSY/HSQC/HMBC/19F | |
| chemserv_research | `chemserv_jeol_research/vsong/` | **1,512** | 1H/13C/COSY/特殊 | |
| chemserv_research | `chemserv_jeol_research/JWorkman/` | **675** | 1H/13C/shimming校正含む | |
| chemserv_research | `chemserv_jeol_research/JMuzyka/` | **320** | 1H/13C/2D | |
| chemserv_research | `chemserv_jeol_research/KFulfer/` | **138** | 1H/13C | |
| chemserv_research | `chemserv_jeol_research/DScott/` | **102** | 1H/13C/DEPT/HMQC | |
| chemserv_research | `chemserv_jeol_research/fulfer/` | **16** | 1H/13C | |
| chemserv_old | `chemserv_jeol_old/JWorkman/` | **257** | 1H/13C | 旧フォーマット(2019年) 537-544K |
| chemserv_old | `chemserv_jeol_old/KPaumi/` | **257** | 1H/13C | 旧フォーマット(2019年) PROTON=281K |
| **JEOL 合計** | | **7,146** | | |

### その他ベンダー

| ベンダー | データセット | フォルダ | ファイル数 | 主な実験タイプ |
|---|---|---|---|---|
| Bruker AVANCE 600 | MTBLS1 Sh22 | `Sh22_AQ_12C_01/` | 5 scan dirs | noesypr1d/COSY/13C-zg |
| Bruker AVANCE 800 | MTBLS2188 presat | `MTBLS2188_bruker_presat/` | **3** fid | zgpr30.pm (presat) 1H TopSpin 3.2 |
| Bruker TopSpin 3.2 | Xu et al. 1D | `Xu et al. 1D NMR raw data/` | **118** fid | 1H noesypr1d |
| Bruker 混在 | Xu et al. 2D | `Xu et al. 2D NMR raw data/` | — | COSY/HSQC |
| Bruker 多世代 | MRRC テストスイート | `MRRC_Bruker/` | **37** fid | TopSpin 2.x–4.x/XWIN-NMR/ParaVision |
| Bruker AVANCE 1100 | HV PTELHW qNMR | `HV_PTELHW_topspin4/` | **18** fid | TopSpin 4.3.0, 1100.66MHz, zg/seldigpzs, DTYPA=2 |
| Bruker Fourier 80 | HV HXRZIY qNMR | `HV_HXRZIY_topspin4/` | **15** fid | TopSpin 4.2.0, 80.14MHz, zgig, DTYPA=2 |
| Varian 600MHz | MTBLS100 唾液 | `MTBLS100_varian_saliva_1H/` | **12** fid | presat 1H |
| Varian 600MHz | MTBLS116 珊瑚 | `MTBLS116_varian_coral_1H/` | **3** fid | presat 1H |
| Varian Inova 600 | MTBLS832 in-house | `1H_S0_1_10_MMAq_23ago18.fid/` | 1 fid | presat 1H |
| JEOL ECZ 400 | Rutin in-house | `Rutin_NMRdata_400MHz_DMSOd6_Jeol/` | 5 jdf | 1H/13C/COSY/HSQC/HMBC |
| JEOL 混在 | MRRC テストスイート | `MRRC_JEOL/` | **6** jdf | 旧世代含む |
| JCAMP-DX | MPDB_NIBN | `MPDB_NIBN/` | 3 jdx | 参照スペクトル (非 raw FID) |
| Bruker 2D | ST001284 WorkBench | `ST001284_wb_2d_1h1h/` | — | 1H-1H TOCSY/COSY |
| Bruker 2D | ST001446 WorkBench | `ST001446_wb_hsqc/` | — | HSQC |
| Bruker 2D | ST001462 WorkBench | `ST001462_wb_hsqc/` | — | HSQC |
| テスト用 | nmrglue examples | `test_data_v0.4-dev/` + `all_none_test_example_data/` | ~15 | 合成データ・サンプル |
| Varian ~600MHz | WB ST000101 合成混合 13C | `ST000101_wb_1d_vari/` | **30** fid | s2pul 13C 150.8MHz (**G1解消**) |
| Varian ~600MHz | WB ST000099 DMDマウス血清 | `ST000099_wb_1d_vari/` | **30** fid | s2pul 13C(15)+PRESAT 1H(15) (**G1解消**) |
| Varian 600MHz | WB ST001455-ST001465 肺傷害 Hildebrandt | `ST001455-1465_wb_1d_vari/` | ~90 fid | PRESAT 1H 肺/肝/脾/血漿/腸/結腸 |
| Varian 600MHz | WB ST000256/261/133/478/479/480/501/605 代謝メタボ | 8 dirs | ~200 fid | PRESAT 1H 各種組織/尿 || Varian ~400MHz | Zenodo 5818507 [3+2]-现化反応 | `zenodo_zenodo_5818507_*/Fids_for_article/` | **16** fid | 13C s2pul + 1H + 19F (**G2解消**) |
| Bruker AVANCE III 500MHz | Zenodo 17489624 Pd触媒化安息香素化学 | `zenodo_zenodo_17489624_*/` | **33** fid | 1H/13C zg TopSpin 3.6.5 |
| Bruker AVANCE III | Zenodo 14048431 Ring-expansion | `zenodo_zenodo_14048431_*/` | **20** fid | 1H/13C zg TopSpin 3.5pl5/3.6.5 |
| Bruker AVANCE III | Zenodo 14586497 Chiral materials | `zenodo_zenodo_14586497_*/` | **32** fid | 1H/13C zg TopSpin 3.5pl5/3.6.5 |
| Bruker TS4.1.4 | Zenodo 14044128 in-cell 13C (pseudo-2D) | `zenodo_zenodo_14044128_*/` | 25 ser | PARMODE=1 時系列 zgig1h2hvp2d_trig3 (**skip**) |
| Varian Inova 500MHz | HMDB00225 2D HSQC | `HMDB00225_2D20121204-98079-13e8ahx/` | 1 fid | **1H-13C HSQC 2D** seqfil=HSQC ni=64 nblocks=128 int32 D2O 499.8MHz (**HMDB_2D001 pass** — M4.5 Varian 1H-13C 2D benchmark) |
| Varian VNMRS 600MHz | nmrML Example 1 (hop) | `nmrml_ex1_varian_hop/` | 1 fid | 1H s2pul 599.8MHz sw=12kHz np=65536 CD3OD 160scans (**NMRML_001, pending**) |
| Bruker AVANCE III 500MHz | nmrML Example 2 (tomato) | `nmrml_ex2_bruker_tomato/` | 1 fid | 1H zg 500.2MHz sw=6002Hz TD=32768 D2O (**NMRML_002, pending**) 1R処理済み付属 |
| Varian 500MHz | nmrML Example 3 (HMDB00005) | `nmrml_ex3_varian_hmdb00005/` | 1 fid | 1H metnoesy 499.8MHz sw=6000Hz np=48002 D2O 128scans 2-Ketobutyric acid ピーク帰属付き (**NMRML_003, pending**) |
### ディスク合計

| ベンダー | ファイル数 (概算) |
|---|---|
| JEOL (JDF) | ~7,158 (7,146 chemserv + 6 MRRC + 5 Rutin + 1 他) |
| Bruker (fid/ser) | **~314** (118 Xu + 37 MRRC + 5 Sh22 + 18 PTELHW + 15 HXRZIY + 85 Zenodo TS3.x + 25 Zenodo TS4.x + 10 他 + **1 nmrML Ex2**) |
| Varian (fid) | **~369** (16 MTBLS + 30 WB 13C + ~300 WB PRESAT 1H + 16 Zenodo + 1 HMDB 2D HSQC + **2 nmrML Ex1/Ex3**) |
| その他 (JDX/テスト) | ~18 |
| **合計** | **~7,730** |

---

## dataset_registry.csv — レジストリ管理

> ファイル: `data/list/dataset_registry.csv`
> カラム: `dataset_id`, `vendor`, `instrument`, `software_version`, `nucleus`, `experiment`, `dim`, `source_dataset`, `rel_path`, `status`, `notes`

### ID プレフィックス一覧 (2026-03-23 更新)

| プレフィックス | 対象データセット | 件数 | 備考 |
|---|---|---|---|
| `XU` | Xu et al. 1D Bruker | 118 | noesypr1d TopSpin 3.2 |
| `CCS` | Centre College chemserv | 102 | サンプリング (source × exp_type × 2件) |
| `WB284` | ST001284 WorkBench 2D | 31 | 1H-1H 2D |
| `WB446` | ST001446 WorkBench HSQC | 15 | 2D |
| `WB462` | ST001462 WorkBench HSQC | 15 | 2D |
| `WB1D` | Metabolomics Workbench 1D | **16** | Varian 13C×2 + Varian 1H×14 (ST000099/101/133/256/261/445/455/459/461/463/465/478/479/480/501/605) |
| `MRRC-B` | MRRC Bruker テスト | 13 | TopSpin/XWIN-NMR/ParaVision 混在 |
| `ML100` | MTBLS100 Varian 唾液 | 12 | presat 1H |
| `NMRGL` | nmrglue テストデータ | 10 | 合成 + 実データ || `NMRML` | nmrml.org Example 1/2/3 | **3** | Varian s2pul×2 + Bruker zg×1 (3/3 **pass** 2026-03-25) || `MRRC-J` | MRRC JEOL テスト | 6 | 旧世代含む |
| `B` | Bruker MTBLS1 Sh22 + MTBLS2188 + HV TS4.x + BMRB + MRRC | 21 | noesypr1d/13C/presat/zg/zgig/zggppeso (TS2.1–4.3.0) |
| `NMREX` | nmrglue example | 5 | |
| `J` | JEOL Rutin in-house | 5 | 1H/13C/COSY/HSQC/HMBC |
| `XU2D` | Xu et al. 2D Bruker | 5 | COSY/HSQC |
| `MPDB` | MPDB_NIBN JCAMP-DX | 3 | 参照スペクトル |
| `ML116` | MTBLS116 Varian 珊瑚 | 3 | presat 1H |
| `V` | Varian in-house | 1 | MTBLS832 presat |
| `SYN_PV` | Synthetic param_variation | 18 | TD/SW バリエーション (Bruker/Varian/JEOL) |
| `SYN_C*` | Synthetic corrupt | 21 | 破壊データ (6カテゴリ×3ベンダー) |
| `ZN_V` | Zenodo Varian 13C/1H/19F | **16** | Zenodo 5818507 [3+2]-现化 (**G2解消**) |
| `ZN_B` | Zenodo Bruker TS3.x/4.x 13C/1H | **110** | Zenodo 17489624/14048431/14586497/14044128 |
| `B021` | MRRC TS2.1 1H zg (Step 3c) | **1** | 固体 NMR MAS 400MHz |
| `WB1D` 追加分 | WB ST001455–ST001605 Varian PRESAT | **~20** | Phase 3 Step 3a で追加 |
| **合計** | | **≈555** | ※ 正確な値は `dataset_registry.csv` を参照 |

### ステータス分布 (2026-03-25 HMDB_2D001 追加後)

| status | 件数 | 割合 |
|---|---|---|
| `pass` | 358 | 65% |
| `warn` | 2 | <1% |
| `skip` | 175 | 32% |
| `fail` | 20 | 4% |
| `pending` | 0 | 0% |
| **合計** | **555** | |

> `fail` 内訳: 破壊データ 18件 (期待通り) + MRRC-J-001/002 (既知)
> `skip` 内訳: FT処理済スペクトル、pseudo-2D ser (ZN_B001-025)、2D JDF (M4 scope)、部分取得、非標準形式等
> `ZN_B001-025`: Bruker TS4.1.4 13C in-cell 未消化 (pseudo-2D PARMODE=1、serファイル)
> **nmrML_001/002/003**: test_load_nmrml_smoke 3/3 PASS (NaN=0 全件通過)

### ディスク vs レジストリ カバレッジ

| データソース | ディスク | レジストリ | カバー率 | 方針 |
|---|---|---|---|---|
| chemserv_jeol organic | 1,647 | 2 | 0.1% | 同質データ多数、代表サンプルで十分 |
| chemserv_jeol_research | 4,985 | 85 | 1.7% | source × exp_type からサンプリング |
| chemserv_jeol_old | 514 | 15 | 2.9% | 旧フォーマット検証用 |
| Xu et al. 1D | 118 | 118 | 100% | 全数登録済み |
| MRRC_Bruker | 37 | 13 | 35% | 多フォーマット検証用に厳選 |
| MTBLS100/116 | 15 | 15 | 100% | 全数登録済み |
| その他 | — | ~102 | — | 個別登録 |

> 全量登録が必要な場合は `tools/update_registry_chemserv.py --append-all` で追加可能。
> 現在のサンプリング方針: 各 (source × experiment_type) から代表 2件。

---

## 取得ツール

| スクリプト | 用途 | 出力先 |
|---|---|---|
| `tools/download_chemserv_jeol.py` | Centre College chemserv JDF ダウンロード | `data/external/chemserv_jeol*/` |
| `tools/fetch_metabolights_varian.py` | MetaboLights Varian FID 取得 | `data/external/MTBLS*_varian_*/` |
| `tools/scan_metabolights_varian.py` | MetaboLights Varian スタディスキャン | (メタデータのみ) |
| `tools/fetch_metabolights_bruker.py` | MetaboLights Bruker (TS4.x/presat) 取得 | `data/external/MTBLS*_bruker_*/` |
| `tools/download_hv_topspin4.py` | Harvard Dataverse TopSpin 4.x データ zip 抽出 | `data/external/HV_*_topspin4/` |
| `tools/fetch_workbench_2d.py` | Metabolomics WorkBench 2D 取得 | `data/external/ST*_wb_*/` |
| `tools/fetch_workbench_1d.py` | Metabolomics WorkBench 1D 取得・プローブ | `data/external/ST*_wb_1d_*/` |
| `tools/search_zenodo_nmr.py` | Zenodo / Figshare NMR 生データ検索・DL | `data/external/zenodo_*/` |
| `tools/generate_corrupt_nmr.py` | 異常系テストデータ生成 | `data/synthetic/corrupt_*/` |
| `tools/update_registry.py` | レジストリ手動更新 | `data/list/dataset_registry.csv` |
| `tools/update_registry_chemserv.py` | chemserv レジストリ自動更新 | `data/list/dataset_registry.csv` |

### 収集計画 — Phase I→III (実施済み) + Phase IV (将来候補)

> ギャップ詳細 → [`docs/batch_validation.md`](batch_validation.md) 優先ギャップ / ギャップ解消戦略
> 実行ログ → [`docs/dev_history.md`](dev_history.md) M3.5 セクション

**Phase I–III ターゲットソース (実施済み)**:

| Phase | ソース | API ベース | 狙いギャップ | ツール | 結果 |
|---|---|---|---|---|---|
| **I** | MetaboLights (MTBLS1-2500) | `https://www.ebi.ac.uk/metabolights/ws/studies` | G1, G2, G3-G4 | `scan_metabolights_varian.py` + `fetch_metabolights_bruker.py` | ✅ G3/G5 解消 |
| **II** | BMRB metabolomics (~1,100 entries) | `https://api.bmrb.io/v2/` | G1-G4 全般 | `fetch_bmrb.py` | 13C FID なし。1H のみ (B018-B020) |
| **III** | Metabolomics Workbench | `https://www.metabolomicsworkbench.org/rest` | G1, G5 | `fetch_workbench_1d.py` | ✅ G1 解消 (WB1D001/002) |
| **III** | Zenodo | `https://zenodo.org/api/records` | G1, G2 | `search_zenodo_nmr.py` | ✅ G2 解消 (ZN_V001-016) + G3 補強 |

**Phase IV: 追加候補ソース — 調査完了 (2026-03-23)**

> G4 (Bruker TS4.x 13C 1D) の直接検証データを求めて 4 ソースを調査。**G4 直接解消は不可**の結論。

| ソース | 調査結果 | 理由 |
|---|---|---|
| **NP-MRD** (np-mrd.org) | ❌ 除外 | 全データが nmrML 形式。"all spectral data is in the nmrML exchange format" (About/FAIR ページ明言)。Downloads の「FID Files」もネイティブ Bruker 形式でなく nmrML。REST API 非公開 |
| **Figshare** | ⚠️ 保留 | `search_zenodo_nmr.py` に実装済み。GET 検索の精度問題あり。Phase III で Zenodo 充足済みなので追加不要 |
| **Mendeley Data** | ❌ 除外 | API 検索は OAuth2 必須 (401)。OAI-PMH は重い。実用性なし |
| **NMReDATA Initiative** | ❌ 除外 | サイト・GitHub 共に 404。SDF ベースのフォーマット仕様であり、データリポジトリではない |

**Phase V (Step 3c): カバレッジ補完 — 埋められる ⬜ を全解消 (2026-03-23 追加)**

> 完了詳細 → [`docs/dev_history.md`](dev_history.md) M3.5 Step 3c

| タスク | 対象 ⬜ セル | 手法 | ターゲット ID |
|---|---|---|---|
| **F** | Bruker TS4.x × 水抑制 | B018-B020 (BMRB, pending) を MATLAB バッチ検証 | B018/B019/B020 |
| **G** | Bruker TS2.x × 1H zg | MTBLS1 の 1H スキャン取得 (B002 と同スタディ) | B021 (仮) |
| **H** | JEOL Delta 5.x × 水抑制 | `chemserv_jeol_research/` をスキャンして水抑制 jdf を特定 | CCS_WSxxx (仮) |

---

## ディレクトリ構成

```
data/
  external/     ← 公開リポジトリから自動収集した実データ
  synthetic/     ← 異常系テストデータ (新規)
    corrupt_missing_fid/      fid ファイル欠損
    corrupt_missing_params/   acqus/procpar/jdf 欠損
    corrupt_td_mismatch/      TD(npts) 不整合
    corrupt_truncated/        fid 途中切り詰め
    corrupt_endian/           endian 反転
    corrupt_missing_key/      必須パラメータキー削除
    param_variation/          TD/SW バリエーション
  list/
    dataset_registry.csv
```

> `data/curated/` は共同研究先等からの人力収集データが発生した時点で新設する。
