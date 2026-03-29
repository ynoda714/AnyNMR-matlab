# バッチ検証レポート — M3.5 Bulk Validation

> データ在庫・レジストリ管理 → [`data_inventory.md`](data_inventory.md)
> 実装ログ・バグ修正 → [`dev_history.md`](dev_history.md)
> タスク管理 → [`PLAN.md`](../PLAN.md)

## 現状サマリ

| 指標 | 値 |
|---|---|
| レジストリ | 551 エントリ (pass 354 / skip 175 / fail 20 / warn 2) |
| pending | **0** |
| failure rate | 0% (既知制限・corrupt テスト除く) |
| silent failure | 0 件 |
| 回帰テスト | 16 件 (`tests/regression/`) |

---

## カバレッジ行列 (1D)

#### 表1: ベンダー対応サマリ

> GitHub 訪問者向け。「自分のデータは読めるか？」を一目で判断するための表。

| ベンダー | フォーマット | 1H 標準 | 1H 水抑制 | 13C | 多核種 | 検証件数 |
|---|---|---|---|---|---|---|
| **Bruker** | `fid` + `acqus` | ✅ | ✅ presat · noesypr1d | ✅ | 27Al · 29Si · 31P · 91Zr | 300+ |
| **JEOL** | `.jdf` | ✅ | ⬜ ³ (G8 確認済み非存在) | ✅ | 19F · DEPT | 50+ |
| **Varian/Agilent** | `.fid` フォルダ | ✅ | ✅ presat | ✅ | ✅ 19F | 40+ |

#### 表2: ソフトウェアバージョン互換性

> 開発者・検証者向け。実際にどのバージョン × 実験タイプでテスト PASS しているかの詳細。
> ✅ = PASS, ⬜ = データなし (未検証), ❌ = 非対応

| ソフトウェア | 1H zg | 水抑制 ¹ | 13C | 他核種 | 代表 ID | 備考 |
|---|---|---|---|---|---|---|
| **Bruker XWIN-NMR** | ⬜ ³ | ⬜ ³ | ✅ zgpg30 | ✅ cpmastest | XWIN, XWIN13 | 大 ph0/ph1 WARN (正常) |
| **Bruker TopSpin 1.x** | ⬜ ³ | ⬜ ³ | ⬜ ³ | ✅ 29Si | TS13 | 固体 NMR |
| **Bruker TopSpin 2.x** | 🟡 B021 ⁴ | ⬜ ³ | ✅ zgpg | ⬜ ³ | B002, B016/B017, B021 | MTBLS1 + MTBLS247 + MRRC |
| **Bruker TopSpin 3.x** | ✅ | ✅ presat · noesypr1d | ✅ zgpg · zgig | ✅ 27Al · 31P | TS35, B007-B009, XU*, ZN_B026+ | 232+件含 (Xu+WB+Zenodo) |
| **Bruker TopSpin 4.x** | ✅ | ✅ zggppeso | 🟡 ² | ✅ 91Zr · 27Al | B010-B020, TS40/41 | float64, 80–1100 MHz; 水抑制 B018-B020 (BMRB) |
| **JEOL Delta 5.x (ECZ)** | ✅ (15件) | ⬜ ³ (G8) | ✅ (9件) | ✅ 19F · DEPT | CCS* | chemserv 7,146件取得。水抑制 JDF は全フォルダ網羅スキャンで非存在確認 |
| **JEOL Delta 旧 ver** | ✅ (2件) | ⬜ ³ | ✅ (2件) | ✅ DEPT | CCS old* | 2019年フォーマット |
| **Varian VnmrJ** | ✅ | ✅ presat | ✅ s2pul | ✅ 19F | V001, V005/V006, WB1D001/002, ZN_V001+ | MTBLS387/832 + Workbench + Zenodo |
| **Varian DD2/Agilent** | ✅ | ⬜ ³ | ✅ s2pul | ✅ 19F | ZN_V001+ | Zenodo 5818507 |
| **Bruker ParaVision** | ❌ | ❌ | ❌ | ❌ | — | MRI 専用 (`acqus` なし) |

> ¹ 水抑制: presat = zgpr 系, noesypr1d = noesygppr1d 系, zggppeso = 勾配水抑制
> ² 間接検証: TS4.x 1H PASS + TS3.x 13C PASS で同一コードパス確認済み。公開リポジトリに TS4.x 13C 1D raw FID なし
> ³ 入手困難または非存在確認済み。公開 raw FID が存在しない、または全スキャンで非存在確認済み。⬜ のまま許容
> ⁴ B021: MRRC TS2.1 MAS 固体プローブ (400MHz)。loadBruker 正常動作。SNR=9.8 は固体NMR として想定内。液体状態 TS2.x 1H zg は公開リポジトリに非存在

<details>
<summary>MRRC Bruker テストスイート全 13 件 (TopSpin 1.2–4.1 / XWIN-NMR / ParaVision)</summary>

| ID | TopSpin | 核種 | 実験 | dim | 結果 |
|---|---|---|---|---|---|
| MRRC-B-TS12 | 1.2 | 27Al | mp3qzqf.av | 2D | skip |
| MRRC-B-TS13 | 1.3 | 29Si | zg | 1D | ✅ PASS |
| MRRC-B-TS21 | 2.1 | 17O | mpcpqq.jt | 2D | skip |
| B021 | 2.1 | 1H | zg | 1D | 🟡 WARN (SNR=9.8; MAS probe; BYTORDA=1) |
| MRRC-B-TS30 | 3.0 | 27Al | zg | 1D | ✅ PASS |
| MRRC-B-TS32 | 3.2 | 31P | zg.jt | 1D | ✅ PASS |
| MRRC-B-TS35 | 3.5 | 1H | zg | 1D | ✅ PASS |
| MRRC-B-TS40 | 4.0 | 91Zr | qcpmg.jt | 1D | ✅ PASS |
| MRRC-B-TS41 | 4.1 | 27Al | zg.jt | 1D | ✅ PASS |
| MRRC-B-TS_new | unknown | ? | unknown | 1D | skip (空 dir) |
| MRRC-B-XWIN | unknown | 13C | zgpg30 | 1D | ✅ PASS |
| MRRC-B-XWIN11 | 1.1 | off | MQredorAlPs | 2D | skip |
| MRRC-B-XWIN13 | 1.3 | off | cpmastest | 1D | ✅ PASS |
| MRRC-B-PV | ParaVision | ? | unknown | 1D | skip (acqus なし) |

</details>

<details>
<summary>ギャップ解消記録 (G1–G8)</summary>

| # | ギャップ | 状態 | 解消方法 |
|---|---|---|---|
| G1 | Varian 13C 1D | ✅ | WB1D001/002 (Workbench) + ZN_V001 (Zenodo) |
| G2 | Varian DD2/Agilent | ✅ | ZN_V001-016 (Zenodo 5818507) |
| G3 | Bruker TS3.x以前 13C | ✅ | B016/B017 (MTBLS247) + ZN_B026-110 (85件) |
| G4 | Bruker TS4.x 13C | 🟡 間接 | TS4.x 1H + TS3.x 13C で同一コードパス確認。公開 raw FID なし |
| G5 | Varian 1H 実データ | ✅ | V005/V006 (MTBLS387) |
| G6 | Bruker TS2.x × 1H zg | 🟡 WARN | B021 (MRRC TS2.1, 固体MAS)。液体状態データ非存在 |
| G7 | Bruker TS4.x × 水抑制 | ✅ | B018-B020 (BMRB, zggppeso) |
| G8 | JEOL × 水抑制 | ⬜ 非存在 | chemserv 7,157 JDF 全スキャンで水抑制ゼロ確認 |

</details>

---

## 検証基盤

**台帳**: `data/list/dataset_registry.csv` (551 エントリ) — 詳細 → [`data_inventory.md`](data_inventory.md)

**バッチスクリプト**: `tests/batch/run_batch_validation.m`
- パイプライン: 台帳 → vendor別ロード → validateNmrData → ppm軸チェック → FID品質 → FFT → autoPhase → estimateSNR → plotSpectrum1D
- 出力: `result/batch/<timestamp>/batch_report.json` + `failures/` (診断ログ)
- オプション: `ids` / `filter_vendor` / `filter_nucleus` / `dry_run` / `save_png` / `update_registry`

**SNR 推定**: `nmr.processing.estimateSNR`
- ノイズ = スペクトル両端 5% の σ、SNR = max/σ
- 核種別自動閾値: 1H=10 / 13C=5 / その他=3 (明示指定で上書き可)
- `proc.snr` / `proc.snr_sigma` / `proc.snr_threshold` に格納

**合格基準**: validateNmrData 通過 · ppm 軸整合性 (±1%) · FID 品質 (NaN/Inf/all-zero 検出) · silent failure 禁止

---

## 検証履歴

| 日付 | Run | 件数 | P | W | F | 備考 |
|---|---|---|---|---|---|---|
| 03-20 | dry_run | 3 | 3 | 0 | 0 | V001/B001/J001 |
| 03-21 | `073829` | 126 | 125 | 0 | 1 | フル実行。B004(fid なし)→skip 化 |
| 03-21 | `203658` | 184 | 162 | 0 | 22 | Step 1 全 pending。22 fail → 20 skip + 2 再検証 |
| 03-21 | `224208` | 3 | 3 | 0 | 0 | MTBLS2188 presat B007-B009 |
| 03-21 | `225254` | 18 | 18 | 0 | 0 | param_variation (TD/SW 全組合せ) |
| 03-21 | `225412` | 21 | 2 | 1 | 18 | 破壊データ (期待通り: silent failure=0) |
| 03-21 | `233600` | 6 | 6 | 0 | 0 | TS4.x 1H B010-B015 |
| 03-22 | manual | 4 | 4 | 0 | 0 | V005/V006 (MTBLS387) + B016/B017 (13C) |
| 03-23 | `092319` | 3 | 3 | 0 | 0 | TS4.x 水抑制 B018-B020 (BMRB) |
| 03-23 | `104102` | 1 | 0 | 1 | 0 | TS2.x 1H B021 (固体NMR→WARN) |
| 03-23 | regression | 16 | — | — | — | Step 4 回帰テスト確立 |

<details>
<summary>初回フルバッチ結果 (2026-03-21, 126件)</summary>

**126件 → PASS 125 / FAIL 1 (0.79%)**

| グループ | 件数 | Pass | Fail | SNR 範囲 |
|---|---|---|---|---|
| Varian V001 | 1 | 1 | 0 | 179 |
| Bruker Sh22 B001–B006 | 5 | 4 | 1 | 5.9–4084 |
| JEOL J001–J002 | 2 | 2 | 0 | 1262–2314 |
| Bruker Xu XU001–XU120 | 118 | 118 | 0 | 6002–157000 |

唯一の失敗 B004: `nmr:io:loadBruker:noFid` (calibration ref, acqus のみ) → skip 化

**SNR 分布**: <10: 1件 (13C) / 10–100: 2件 / 100–1k: 1件 / 1k–10k: 5件 / 10k–100k: 112件 / ≥100k: 4件

</details>

<details>
<summary>異常データ耐性テスト (2026-03-21, 39件)</summary>

**パラメータバリエーション (18件)**: TD 8k/16k/32k/64k × SW 1k/5k/10k — **全 PASS**

**破壊データ (21件)**: FAIL 18 / WARN 1 / PASS 2

| カテゴリ | 結果 | 備考 |
|---|---|---|
| missing_fid (3件) | ✅ 全 FAIL | 3ベンダー各1件 |
| missing_params (2件) | ✅ 全 FAIL | Bruker acqus / Varian procpar |
| missing_key (7件) | ✅ 全 FAIL | BF1/SW_h/TD/sfrq/sw 等 |
| td_mismatch (3件) | Bruker: PASS (設計通り), 他: FAIL | Bruker は min(TD,fileSize)+ゼロパディング |
| truncated (3件) | Bruker: PASS (設計通り), 他: FAIL | 同上 |
| endian (3件) | Bruker: WARN, Varian: FAIL, JEOL: FAIL | エンディアン不一致を検出 |

**silent failure = 0 件**

</details>

---

## 回帰テストスイート

> `tests/regression/regression_suite.json` + `run_regression.m`
> 実行: `addpath(genpath('src')); addpath('tests/regression'); run_regression();`

カバレッジ行列の全セル (ベンダー × 核種 × SW バージョン × 実験タイプ) を 1 件以上カバーする最小セット。
bf / sw_hz / npts / nucleus / SNR 下限をゴールデン値として凍結。

| ID | ベンダー | 核種 | 実験 | SW ver | カバー |
|---|---|---|---|---|---|
| V001 | Varian | 1H | presat | VnmrJ | 水抑制 |
| WB1D001 | Varian | 13C | s2pul | — | G1 解消 |
| ZN_V001 | Varian | 13C | s2pul | ? | DD2/Agilent |
| B001 | Bruker | 1H | noesypr1d | TS 2.1 | TS2.x 代表 |
| B007 | Bruker | 1H | zgpr30.pm | TS 3.2 | TS3.x 水抑制 |
| B010 | Bruker | 1H | zg | TS 4.3 | 超高磁場 1100MHz |
| B013 | Bruker | 1H | zgig | TS 4.2 | 低磁場 80MHz |
| B016 | Bruker | 13C | zgpg | — | 13C zgpg |
| B018 | Bruker | 1H | zggppeso | TS 4.1.3 | 勾配水抑制 |
| MRRC-B-TS13 | Bruker | 29Si | zg | TS 1.3 | レガシー多核種 |
| MRRC-B-XWIN | Bruker | 13C | zgpg30 | XWIN-NMR | 1990年代 |
| J001 | JEOL | 1H | zg | Delta 5.x | JEOL 1H |
| J002 | JEOL | 13C | 13C-zg | Delta 5.x | JEOL 13C |
| CCS_0038 | JEOL | 19F | zg | Delta | 多核種 |
| CCS_0047 | JEOL | 13C | dept135 | Delta | DEPT |
| B021 | Bruker | 1H | zg | TS 2.1 | 既知 WARN (固体MAS) |

**チェック項目**: bf ±0.5MHz · sw_hz 範囲内 · npts 完全一致 · nucleus 前方一致 · SNR ≥ snr_min · ppm 軸整合性 ±1% · FID NaN/Inf/zero 禁止
5. **Varian arrayed data (NMREX_001)** — `nblocks=26` の arrayed 1D。validateNmrData の 1D 単一ブロック制約に抵触 → skip

---

## データ収集スキャン結果 (2026-03-22)

> タスク実施の詳細ログ → [`dev_history.md`](dev_history.md) Step 3b

### タスク A: MetaboLights Varian スキャン (MTBLS1-2500, 1068 studies)

| スタディ | instrument | 結果 | 備考 |
|---|---|---|---|
| MTBLS387 | Varian VNMRS 600MHz | **✅** V005/V006 PASS (int32) | G5 解消 |
| MTBLS123 | Varian Unity Inova 600MHz | skip | float32 NaN (データ品質) |
| MTBLS431 | "Agilent DD2" (実体=Bruker) | skip | assay 誤記 |

→ Varian 13C (G1) / DD2 (G2) は 0 ヒット → Phase II (BMRB) へ

### タスク C: MetaboLights Bruker 13C スキャン (MTBLS1-370, 300 studies)

| スタディ | instrument | 結果 | 備考 |
|---|---|---|---|
| MTBLS247 | Bruker AVANCE III 600MHz | **✅** B016/B017 PASS (13C zgpg) | G3 解消 |

→ TopSpin 4.x 13C (G4) は 0 ヒット → Phase II (BMRB) へ

---

## データ収集スキャン結果: Phase II BMRB (2026-03-22)

> ツール: `tools/fetch_bmrb.py` — BMRB metabolomics REST API + FTP
> 詳細ログ → [`dev_history.md`](dev_history.md) Step 3 Phase II B

### タスク B: BMRB metabolomics スキャン

**重要知見: BMRB metabolomics は 13C raw FID を保有しない**

| 調査範囲 | エントリ数 | raw FID 有無 | 備考 |
|---|---|---|---|
| 13C 化学シフト保有エントリ (chemical_shift_search API) | 1,563 件 | ❌ なし | bmse000001–bmse010521。FTP 上に `/nmr/` ディレクトリなし。`.mol/.sdf/.str` のみ |
| raw FID 保有エントリ (bmse012673+) | 9+ 件 | ✅ あり | 全件 Bruker AVANCE III 600 MHz, 1H, TopSpin 4.1.3, zggppeso |
| 理論的エントリ (bmst プレフィックス) | 220 件 | ❌ なし | 理論値のみ。除外 |

**スキャン結果: 5 件の Bruker 1H 候補を確認**

| entry_id | topspin | nucleus | pulprog | bf1 (MHz) | TD |
|---|---|---|---|---|---|
| bmse012681 | 4.1.3 | 1H | zggppeso | 599.9 | 32768 |
| bmse012680 | 4.1.3 | 1H | zggppeso | 599.9 | 32768 |
| bmse012679 | 4.1.3 | 1H | zggppeso | 599.9 | 32768 |
| bmse012678 | 4.1.3 | 1H | zggppeso | 599.9 | 32768 |
| bmse012677 | 4.1.3 | 1H | zggppeso | 599.9 | 32768 |

→ 3 件 (bmse012681/80/79) を B018/B019/B020 として登録。
**2026-03-23 バッチ検証完了**: B018 SNR=7288 / B019 SNR=9143 / B020 SNR=2179 — 全 PASS。Status: pass。G7 解消。

**ギャップへの影響**:
- G1 (Varian 13C), G2 (Varian DD2/Agilent), G4 (Bruker TS4.x 13C): **BMRB では解消不可**。Phase III (Zenodo/Figshare) へ
- B018/B019/B020 は Bruker TopSpin 4.1.3 1H zggppeso として追加カバレッジ (G5 補強)

**生成ファイル**:
- `data/list/bmrb_candidates.json` — 5 件候補
- `data/list/bmrb_13c_entries.json` — 13C 化学シフト保有 1563 件リスト (FID なし確認済み)
- `data/list/dataset_registry.csv.bak` — 修正前バックアップ

### 実行ログサマリ

| 日付 | 操作 | 件数 | 結果 |
|---|---|---|---|
| 2026-03-22 | `--scan --limit 5` | 5 | bmrb_candidates.json 生成 |
| 2026-03-22 | `--download --limit 3` | 3 | B018/B019/B020 追加 (pending) |
| 2026-03-23 | MATLAB バッチ検証 (run_batch_validation) | 3 | B018/B019/B020 全 PASS — SNR 7288/9143/2179 |


