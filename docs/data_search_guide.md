# data_search_guide.md — NMR 公開データ探索ガイド

> **役割**: 各 DB へのクエリ方法・既知成果・落とし穴・再利用スクリプト一覧を集約する知識ベース。
> 「いつやったか」の時系列ログ → `dev_history_archive.md`。
> 「データが何件あるか」の台帳 → `data_inventory.md`。
> **このファイル** = 「このDBはこう使う・この核種はここで見つかる/ない」の永続知識。

---

## 1. DB 早見表

| DB | 主なデータ | raw FID 入手可否 | 認証 | 備考 |
|---|---|---|---|---|
| **MetaboLights** | Bruker / Varian 代謝物メタボロミクス | ✅ (EBI FTP) | 不要 | 最大の公開 NMR raw FID リポジトリ。EBI ISA-Tab 形式 |
| **Metabolomics Workbench** | Varian / Bruker 主体メタボロミクス | ✅ (REST API + ZIP) | 不要 | Workbench REST API でスタディ一覧取得 |
| **BMRB** | Bruker 代謝物 (bmse エントリ) | ✅ (FTP HTTP) | 不要 | `bmrb.io/ftp/pub/bmrb/metabolomics/` に raw FID あり |
| **Zenodo** | 論文補足・ベンチマークデータセット | ✅ (DOI直リンク) | 不要 (API トークンで上限緩和可) | `type=dataset` で NMR raw zip を直接検索可 |
| **SDBS (SDBSWeb)** | JEOL + 各社 `.jdf` / JCAMP | △ (手動DL) | 不要 | API なし。HTML スクレイピングのみ。`sdbs.db.aist.go.jp` |
| **NP-MRD** | nmrML 変換済みデータ | ❌ (変換後のみ) | API 非公開 | raw FID 非公開。nmrML (XML) のみ。凍結対象 |
| **Harvard Dataverse** | TopSpin 4.x ZIP | ✅ (DOI) | 不要 | `DVN/PTELHW` (1100MHz) / `DVN/HXRZIY` (80MHz) 取得済 |
| **Figshare / Dryad** | 論文補足 raw FID | △ (ケースバイケース) | 不要 | DOI検索 + キーワードで人手確認が現実的 |
| **NMRShiftDB2** | ¹¹B 等無機系ピーク集 | △ (raw FID 非公開多) | 不要 | ピーク一覧→DOI追跡 が主用途 |

---

## 2. DB 別 API / エンドポイント詳細

### 2-1. MetaboLights (EBI)

```python
API_BASE = "https://www.ebi.ac.uk/metabolights/ws/studies"
FTP_BASE = "https://ftp.ebi.ac.uk/pub/databases/metabolights/studies/public"
HEADERS  = {"Accept": "application/json", "User-Agent": "Mozilla/5.0 NMR-collector"}
```

**主要エンドポイント**:
- スタディ一覧: `GET /Studies` → JSON `{"studies": ["MTBLS1", ...]}`
- スタディ詳細: `GET /Studies/{id}` → assay/protocol 情報
- assay ファイル一覧: `GET /Studies/{id}/files/tree` → assay TSV 名

**FTP ダウンロード**:
```
https://ftp.ebi.ac.uk/pub/databases/metabolights/studies/public/{MTBLS_ID}/{relative_path}
```

**acqus 直取得パターン**:
```python
# NMR サブディレクトリを総当たり
url = f"{FTP_BASE}/{study_id}/{NMR_dir}/{expno}/acqus"
```

**正規表現パーサー (acqus キー)**:
```python
NUC1_RE    = re.compile(r"##\$NUC1\s*=\s*<?([^>\n]+)>?")    # <13C> → 13C
TOPSPIN_RE = re.compile(r"##\$TOPSPIN\s*=\s*<?\s*([\d.]+)")
BF1_RE     = re.compile(r"##\$BF1\s*=\s*([\d.]+)")
SWH_RE     = re.compile(r"##\$SW_h\s*=\s*([\d.]+)")
TD_RE      = re.compile(r"##\$TD\s*=\s*(\d+)")
PULPROG_RE = re.compile(r"##\$PULPROG\s*=\s*<([^>]*)>")
```

**MS 機器誤判定除外 (Bruker NMR を探す場合)**:
```python
BRUKER_MS_RE = re.compile(
    r"microtof|microtof-q|esquire|daltonics|solarix|qtof|autoflex|ultraflextreme|impact|compact.*hd",
    re.IGNORECASE)
NMR_RE = re.compile(
    r"avance|neo\b|drx\b|dpx\b|amx\b|dmx\b|\bnmr\b|ascend|ultrashield",
    re.IGNORECASE)
```

---

### 2-2. Metabolomics Workbench

```python
BASE = "https://www.metabolomicsworkbench.org"
```

**スタディ一覧 (NMR 絞り込み)**:
```
GET /rest/study/study_title/NMR/summary
GET /rest/study/study_title/NMR/analysis
```

**ZIP ダウンロード**:
```
GET /rest/study/{study_id}/download/fid
```

ZIP 内のファイル構造を `probe_zip_content()` で確認し、`procpar` (Varian) / `acqus` (Bruker) / `.jdf` (JEOL) の存在で自動判定。

**落とし穴**: `instrument` 欄が `"Varian"` でも ZIP の中が Bruker TopSpin 形式の場合あり (MTBLS431 前例)。必ず ZIP 内容で確認。

---

### 2-3. BMRB

```python
FTP_HTTP = "https://bmrb.io/ftp/pub/bmrb/metabolomics/entry_directories/{entry}"
# entry 例: bmse012681, bmse012680
```

**ディレクトリ一覧**: HTML スクレイピング (`href="..."` 抽出)。

**データ在庫確認** (手動):
```
https://bmrb.io/ftp/pub/bmrb/metabolomics/entry_directories/
```

**注意**: `bmrb.io/pulse_seq.shtml` はパルスシーケンスコードのみ。raw FID は上記 FTP パスにある。

取得済みエントリー: `bmse012681`, `bmse012680`, `bmse012679` (B018/B019/B020、Bruker 1H 600MHz)。

---

### 2-4. Zenodo

```python
ZENODO_API = "https://zenodo.org/api/records"
```

**検索**:
```python
import urllib.parse
url = f"{ZENODO_API}?q={urllib.parse.quote(query)}&type=dataset&size=20&sort=bestmatch"
```

**ファイルダウンロード**:
```
https://zenodo.org/records/{record_id}/files/{filename}?download=1
```

**レコード詳細**:
```
https://zenodo.org/api/records/{record_id}
```

**有効クエリ例 (¹⁹F 探索で実績あり)**:
```
'19F NMR bruker fid acqus'
'"19F NMR" TopSpin fid'
'fluorine-19 NMR bruker acqus'
```

---

### 2-5. SDBS (SDBSWeb)

API なし。HTML スクレイピングのみ。

```
https://sdbs.db.aist.go.jp/sdbs/cgi-bin/direct_frame_top.cgi
```

検索 UI で「NMR Spectrum Type: C13-NMR」「Instrument: JEOL」等を指定 → 該当 SDBSNo を手動列挙。

JDF ファイルは各 NMR エントリーページからダウンロード。

**実績**: `SDBS-NMR-CDS-00-001` 等、JEOL ¹³C `.jdf` を複数取得 (NUC-A1 で確認)。

**2D 取得について**: SDBS は 2D NMR (COSY/HSQC 等) を公開しているが、非公開 API ・命令案 HTML スクレイピングが必要でプログラム的アクセス不可能。NUC-A7 検証済み。代替みとして Rutin 既存データ (J003 COSY / J005 HSQC) を採用。

---

## 3. DB × 核種 × ベンダー 既知探索結果

> ✅ 取得成功 / ❌ 探索したが見つからず (凍結候補) / 🔶 false positive あり注意 / ⬜ 未探索

| DB | Bruker ¹H | Bruker ¹³C | Bruker ¹⁹F | Bruker ³¹P | Varian ¹H | Varian ¹³C | Varian ³¹P | JEOL ¹H | JEOL ¹³C | JEOL 2D | JEOL ¹⁵N | JEOL ³¹P |
|---|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| MetaboLights | ✅ | ✅ | ❌ (500件調査) | ⬜ | ✅ | 🔶 | ⬜ | ❌ | ❌ | ❌ | ❌ (JEOL 0件) | — |
| Metabolomics Workbench | ✅ | ⬜ | ⬜ | ⬜ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | — |
| BMRB | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ❌ (NUC-A9: timedomain 全エントリ=Bruker/Varian) | — |
| Zenodo | ✅ | ⬜ | ✅ | ⬜ | ✅ (¹¹B) | ⬜ | ⬜ | ⬜ | ⬜ | ❌ (NUC-A9: JDFなし) | — |
| Harvard Dataverse | ✅ (TS4.x) | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | ⬜ | — |
| SDBS | - | - | - | - | - | - | - | ⬜ | ✅ | ✅ (J003 COSY / J005 HSQC 取得済・API 不可) | ⬜ | — |
| chemserv_jeol_research | - | - | - | - | - | - | - | ✅ (3187) | ✅ (1151) | ✅ | ❌ (4985 JDF 走査 → 0件) | ✅ (373) |

### 詳細メモ

| # | DB | 探索対象 | 結果 | 取得 ID | 備考 |
|---|---|---|---|---|---|
| 1 | MetaboLights | Bruker ¹⁹F | ❌ | — | MTBLS1-8000 スキャン (NUC-A3)。assay に `19F` / `fluorine` 含むスタディ 0 件 |
| 2 | MetaboLights | Varian ¹³C | ❌ | — | MTBLS1-2500 スキャン 1,068 studies → 真の ¹³C Varian ヒット 0 件 |
| 3 | MetaboLights | Varian ¹H | ✅ | V005/V006 (MTBLS387) | VNMRS 600MHz int32 FID。float32 (MTBLS100/116/123) は全件 NaN で skip |
| 4 | MetaboLights | Bruker ¹³C | ✅ | B016/B017 (MTBLS247) | AVANCE III 600MHz, NUC1=13C, zgpg |
| 5 | Metabolomics Workbench | Varian ¹³C | ✅ | WB1D001-002 | ST000101/ST000099。`s2pul` 150.8/600MHz |
| 6 | BMRB | Bruker ¹H | ✅ | B018-B020 (bmse012681/80/79) | 600MHz, zggppeso |
| 7 | Zenodo | Bruker ¹⁹F | ✅ | F001-F003 (Zenodo 14965862) | DOI: 10.5281/zenodo.14965862。糖質 ¹⁹F。BF1≈376.56 MHz |
| 8 | Harvard Dataverse | Bruker TS4.x | ✅ | B010-B015 | DVN/PTELHW (1100MHz) / DVN/HXRZIY (80MHz) |
| 9 | SDBS | JEOL ¹³C | ✅ | J-13C (NUC-A1) | `.jdf` 複数取得。Delta 5.x |
| 10 | MetaboLights | Varian ³¹P | ✅ | V004/V008/V009 (MTBLS123) | Inova 600MHz 肝臓。s2pul ³¹P 242.87MHz sw=15122.9Hz int32 NaN=0 (NUC-A5) |
| 11 | Zenodo | Varian ³¹P | ❌ | — | 広域検索 (NUC-A5)。JEOL JDF・生物データのみ、raw FID 0 件 |
| 12 | Figshare | Varian ³¹P | ❌ | — | 広域検索 (NUC-A5)。0 件 |
| 13 | Metabolomics Workbench | Varian ³¹P | ❌ | — | `--nucleus 31P`/`P31` スキャン 0 件 (NUC-A5) |
| 14 | MetaboLights / BMRB / Zenodo | JEOL ¹⁵N | ❌ | — | NUC-A9 (2026-04-08)。MetaboLights: JEOL 0件 (既知)。BMRB timedomain 全 433 エントリは Bruker/Varian のみ (JEOL 言及なし)。Zenodo: 7 クエリ 16 件ヒットだが JDF ファイルなし。chemserv_jeol_research 4985 JDF: X_PRESCANS 走査 → Nitrogen 0 件。**凍結確定** || 15 | chemserv_jeol_research | JEOL 核種分布 | 参照 | — | 4985 JDF 全件 X_PRESCANS 走査 (2026-04-08): Proton=3187, Carbon13=1151, Phosphorus31=373 (stored:"Phosphor"), Platinum195=220 (stored:"Platinum"), Fluorine19=42, Deuterium=12。¹⁵N=0。注: JDF は 8 バイト制限のため "Phosphorus"→"Phosphor", "Fluorine"→挿入など truncation あり (normalizeJeolNucleus で要注意) |
| 16 | chemserv_jeol_research | JEOL ³¹P | ✅ | CCS_31P_001/002/003 | NUC-A10 (2026-04-09)。chemserv_jeol_research 4985 JDF 走査 → Phosphorus31=373 件 (stored:"Phosphor")。rawFID のみ 187 件。BF=161.835 MHz (³¹P@400MHz), SW=65573–65789 Hz, npts=32768 or 121384。Phase1 nmrglue ALL PASS (x_sweep_clipped 使用)、batch P2 3/3 PASS (SNR 74.9/206.9/272.7)、smoke test 追加 (CCS_31P_001/002)、ppm 軸 ±202 ppm 確認 |
| 17 | Zenodo | Varian ¹¹B | ✅ | B11_001/B11_002 (Zenodo 7053728) | NUC-A11 (2026-04-09)。DOI: 10.5281/zenodo.7053728。Li(BH3NH2BH2NH2BH3) post-reaction mixture 溶液 NMR。Varian format: tn=B11, sfrq=192.4455323 MHz, sw=10000 Hz, np=4000 (2000 complex pts)。seqfil=s2pul。NMRShiftDB2・Figshare・MDF では raw FID 0件。Phase1 nmrglue ALL PASS。 |
| 18 | Zenodo / Figshare / Workbench / OSF | Varian DQF-COSY | ❌ | — | 2D-9 (2026-04-09)。seqfil=dqcosy/DQCOSY/gDQCOSY/cosydqf 対象。Zenodo 10+クエリ → すべて Bruker (acqus ファイル)。Figshare → Varian COSY 0件。Metabolomics Workbench 123 NMR studies → Varian 0件。OSF → 0件。ローカル全 procpar 走査でも COSY = 0件。HMDB: 403 Forbidden (全 ID)。MetaboLights FTP: WinError 10054 接続リセット。nmrglue agilent_2d は solid-state (seqfil=cpjdcptan2d) で対象外。**全 DB 入手不可確定 → 凍結** |

---

## 4. 既知の落とし穴 (DB 別)

### MetaboLights

| 問題 | 原因 | 対処 |
|---|---|---|
| Varian FID が全件 NaN | MTBLS100/116/123 **1H** FID は float32 データ品質不良 (parser バグではない) | `status=skip` で除外。MTBLS387 (int32) は正常 |
| MTBLS123 ³¹P FID は int32 で正常 | 同一スタディで核種によってデータ型が異なる場合がある (1H=float32 NaN, **³¹P=int32 valid**) | NUC-A5 で判明。V004/V008/V009 pass |
| nmrglue が procpar をパースできない | MTBLS123 procpar に複数行文字列フィールドあり (`ng.varian.read()` IndexError) | `read_procpar_robust()` (カスタムパーサー) を使用。`tools/_nuc_a5_nmrglue_31p.py` 参照 |
| MetaboLights REST API が壊れている | `GET /metabolights/ws/studies` が `{"content":["M","M",...]}` を返す (2026-04 時点) | FTP ディレクトリ一覧を直接使用 |
| assay に `"Varian"` でも ZIP が Bruker | assay 記載ミス (MTBLS431 前例) | ZIP 内の `procpar` / `acqus` 存在でベンダー確定 |
| `--nucleus 13C` で MS 研究が false positive | protocol テキストに "13C labeling" (質量分析のアイソトープ標識) が含まれる | assay-TSV ベース検出を優先。protocol-only hit は手動確認 |
| `instrument` 欄が `"Bruker"` でも MS 機器 (microtof 等) | 同一研究で Bruker NMR + Bruker MS を使用 | `BRUKER_MS_RE` で除外 |
| NUC1 が `<19F>` (山括弧付き) または `19F` (なし) 混在 | acqus 書式の差異 (TopSpin バージョン依存) | `nuc1.strip("<>")` で正規化 |

### Metabolomics Workbench

| 問題 | 原因 | 対処 |
|---|---|---|
| `instrument` に `"varian"` → ovarian が誤マッチ | regex に word boundary なし | `\bvarian\b` で修正済み |
| ZIP が空 / 構造不明 | スタディによって FID の有無がバラバラ | `probe_zip_content()` で ZIP 内 `procpar`/`acqus` を確認 |

### Zenodo

| 問題 | 原因 | 対処 |
|---|---|---|
| ZIP ファイル名に空白・特殊文字 | Zenodo ファイル名はそのままアップロードされる | `urllib.parse.quote(fname)` でエンコード |

### BMRB

| 問題 | 原因 | 対処 |
|---|---|---|
| FTP ルートが HTML ディレクトリ一覧 | HTML スクレイピングで `href` 抽出が必要 | `re.findall(r'href="([^"]+)"', html)` |
| API v2 `_NMRSpectrometer.Manufacturer` タグが 404 | BMRB v2 入力エンドポイント変更 | timedomain.shtml への直接アクセスで JEOL 言及をテキスト検索するほうが確実 |
| BMRB timedomain entries は全て Bruker / Varian | タンパク質 NMR 主体。JEOL は protein NMR に使われない | JEOL ¹⁵N (NUC-A9) は BMRB では期待できない (❌ 確認済み 2026-04-08) |

### JEOL JDF バイナリ核種パーサー

| 問題 | 原因 | 対処 |
|---|---|---|
| 単純バイナリスキャンで `b"15N"` → 偽陽性 | 浮動小数点データ中に "15N" バイト列が偶然出現 | JDF `X_PRESCANS` ブロック (64-byte 整列ブロック, bytes 4-31=name, 48-55=value) を正確にパースして nucleus 文字列を読む |
| JDF value フィールドは 8 バイト制限 | `X_PRESCANS` の value が 8 char で truncation | "Nitrogen" (8 文字) はそのまま格納。"Phosphorus" → "Phosphor", "Fluorine19" → "Fluorine" で truncated。`normalizeJeolNucleus` の match 時に not-found の場合が起きる可能性。現行コードでは vstr を as-is 返す |

---

## 5. 再利用可能スクリプト一覧

> `tools/` 配下のうち、次回以降の探索でも使い回せるもの。
> `_tmp_` プレフィックスはその場限りの調査用スクリプト。参照のみ可。

### ✅ 再利用推奨 (品質検証済み)

| スクリプト | 用途 | 主要 CLI オプション |
|---|---|---|
| `tools/fetch_metabolights_bruker.py` | MetaboLights から Bruker NMR を探索・DL・登録 | `--scan --nucleus <NUC> --limit N` / `--download --register` |
| `tools/fetch_metabolights_varian.py` | MetaboLights から Varian NMR を探索・DL・登録 | `--nucleus <NUC>` / `--study MTBLS_ID` / `--dry-run` |
| `tools/fetch_workbench_1d.py` | Metabolomics Workbench から 1D NMR を探索・DL・登録 | `--scan` / `--download` / `--probe-zips` |
| `tools/_nuc_a3_zenodo_search.py` | Zenodo で NMR raw FID データセットを検索 | 引数なし (QUERIES リストを編集) |
| `tools/_nuc_a3_scan_bruker19f.py` | MetaboLights で Bruker 指定核種を探索 | `--scan --start N --limit N` / `--download` |
| `tools/_nuc_a3_fast_scan.py` | MetaboLights を並列スキャン (高速版) | `python tools/_nuc_a3_fast_scan.py` |
| `tools/_nuc_a4_nmrglue_19f.py` | nmrglue で Bruker FID を MATLAB 参照値と比較 | 引数なし (SAMPLES リストを編集) |

### 参照用 (調査用スクリプト、再実行非推奨)

| スクリプト | 調査内容 |
|---|---|
| `tools/_tmp_probe_bmrb_ftp.py` | BMRB FTP ディレクトリ構造確認プローブ |
| `tools/_tmp_probe_bmrb2/3.py` | BMRB エントリーの acqus 解析 |
| `tools/_tmp_dl_bruker19f_full.py` | Zenodo 14965862 一括ダウンロード (F001-F003) |
| `tools/_tmp_zenodo_19f_scan*.py` | Zenodo ¹⁹F 探索の試行錯誤 |

---

## 6. 次タスクごとの推奨探索先

| タスク (PLAN.md) | 対象 | 最優先 DB | 次点 DB | 参考スクリプト |
|---|---|---|---|---|
| NUC-A5 | Varian ³¹P | Metabolomics Workbench | MetaboLights | `fetch_workbench_1d.py --nucleus 31P` / `fetch_metabolights_varian.py --nucleus 31P` |
| NUC-A7/2D-1〜4 | JEOL COSY/HSQC `.jdf` | SDBS | MetaboLights (JDF なし可能性大) | 手動 SDBS 検索 + `_nuc_a3_scan_bruker19f.py` のパターンを JEOL 向けに派生 |
| NUC-A9 | JEOL ¹⁵N | BMRB | MetaboLights | `_tmp_probe_bmrb_ftp.py` を参考に BMRB ¹⁵N エントリー探索 |
| NUC-A10 | JEOL ³¹P | chemserv_jeol_research (ローカル) | — | SDBS 外部探索不要。ローカルに 373 件 (BF=161.835 MHz) → Phase1–4 全 PASS (2026-04-09) |
| 2D-5/2D-6 | Varian HMBC | MetaboLights | BMRB | `fetch_metabolights_varian.py` に seqfil=HMBC フィルタ追加 |
| 2D-9/2D-10 | Varian DQF-COSY | — | — | **❌ 凍結確定 (2026-04-09)**。Zenodo/Figshare/Workbench/OSF で seqfil=dqcosy/gDQCOSY 等を全探索 → 0件。HMDB=403/MetaboLights FTP=接続リセット。追加探索スクリプト: `tools/_2d9_*.py` |
| NUC-A11 | ¹¹B raw FID | Figshare/Dryad | NMRShiftDB2 | 手動 DOI 追跡。Figshare API: `https://api.figshare.com/v2/articles?search_for=11B+NMR+bruker` |
| NUC-A12 | ²⁹Si raw FID | Figshare/Dryad | Materials Data Facility | 同上。`TEOS NMR bruker acqus` 等でキーワード検索 |

---

## 7. 新規探索時のチェックリスト

1. **このドキュメントの §3 テーブルを確認** — 既に ❌ 確定なら凍結へ。⬜ なら探索開始。
2. **§2 のエンドポイントとスクリプトを流用** — `_nuc_a3_scan_bruker19f.py` の核種フィルタ部分を変更するだけで多くのケースに対応可。
3. **nmrglue 比較スクリプト** — `_nuc_a4_nmrglue_19f.py` の `SAMPLES` リストを変更して新核種・新サンプルに流用。
4. **取得成功 → §3 テーブルを ✅ に更新**。失敗 → ❌ に更新 + 理由を「詳細メモ」行に追記。
5. **`data/list/dataset_registry.csv` に新 ID を登録**。
6. **`data_inventory.md` の集計値を更新**。

---

## 8. 更新履歴

| 日付 | 更新内容 |
|---|---|
| 2026-04-08 | 初版作成 (NUC-A1〜A4 完了時点の知識を集約) |
