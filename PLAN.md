# PLAN.md — AnyNMR

> **役割**: v0.6.0 以降のアクティブタスク管理と未着手計画のみを記載する。
> 完了済みの実装詳細 → [`docs/dev_history.md`](docs/dev_history.md) / [`docs/dev_history_archive.md`](docs/dev_history_archive.md)
> 関数一覧・シグネチャ → [`docs/function_reference.md`](docs/function_reference.md)
> バッチ検証・カバレッジ → [`docs/batch_validation.md`](docs/batch_validation.md)
> データ在庫 → [`docs/data_inventory.md`](docs/data_inventory.md)
> 設計決定 (ADR) → [`docs/adr.md`](docs/adr.md)

## ゴール

JEOL / Bruker / Varian のNMR生データを共通フォーマットで読み込み、処理・可視化する MATLAB アプリケーション。最終的に MATLAB Web App Server によるブラウザベース提供を目指す。

## 位置づけ

**共通機器室向けオールインワン NMR ツール** (ADR-011 rev.2)。L1(基盤)→L2(実務)→L3(研究) の 3 層全て稼働済み。

| 層 | 状態 | スコープ |
|---|---|---|
| **L1** | ✅ | 3 ベンダー読込→FFT→位相→ベースライン→1D/2D 可視化 |
| **L2** | ✅ | 2D パース・qNMR 積分・定量・不確かさ (GUM)・出版品質エクスポート |
| **L3** | ✅ | PCA・PLS-DA・緩和フィッティング・ML パイプライン |

---

## マイルストーン総覧

> 完了済みの詳細は dev_history 系を参照。ここでは状態とリリースのみ記載する。

| # | タイトル | 状態 | リリース |
|---|---|---|---|
| M0–M3.8 | L1 基盤 (パーサー・処理・可視化・堅牢化) | ✅ | v0.3–v0.4 |
| M4–M4.6 | L2 (2D/qNMR) + 再現検証 10/10 + パーサー修正 | ✅ | v0.4 |
| M4.7 A–E-3b | Scientific Accuracy (ppm精度/品質メトリクス/2D/qNMR/高度処理) | ✅ | v0.5 |
| M5 | Advanced Analytics (ML + 緩和。DOSY defer) | ✅ | v0.5 |
| M5.5 | テスト品質見直し | ✅ | v0.5 |
| **M3.9** | **First-User Experience (uifigure 移行・診断ガイダンス)** | **✅** | **v0.6** |
| **M3.10** | **Visualization & UX Enhancement** | **✅** | **v0.6** |
| **M3.11 PUB-9** | **`.m` 内日本語コメント英語化 (M3.11 先行タスク)** | **✅** | **v0.6** |
| **M3.11** | **Public Release Preparation (PUB-9 除く残タスク)** | **✅** | **v0.6** |
| M4.7 E-4 | 2D F1 自動位相補正 (`autoPhaseF1`) | ⬜ | v0.7 |
| M3.12 | Open Format Hub (JCAMP-DX / nmrML) | ⬜ | v0.7+ |
| M6 | App Designer GUI | ⬜ | — |
| M7 | Web Deployment | 保留 | — |

**v0.5.0 時点の累計**: Unit 28 ファイル / 805 PASS、Smoke 13、レジストリ 551 エントリ、ADR 22 件
**M3.10 着手時点 (2026-03-29)**: Unit 29 ファイル / 832 PASS、`TestPrintMeta.m` (+26) 追加
**VIS-7統合・VIS-1テスト強化 (2026-03-29)**: Unit 29 ファイル / **838 PASS** (+6: `TestVisualization` PeakAnnot フィルタテスト)
**M3.10 完了 (2026-03-29)**: VIS-8 (3層 UX 導線・英語化) 完了。Must タスク全 8 件 PASS (VIS-5 は defer)。
**PUB-9 完了 (2026-03-29)**: `src/**/*.m` 非 ASCII ゼロ達成。Unit テスト 823 PASS / 0 FAIL（`TestReproduction` 15件除く、全体 838）。
**ADR-023 追加 (2026-03-29)**: 意味層予約フィールド (`correlations`, `info.sample_id`, `assignments`) 文書化。ADR 23 件。
**M3.11 PUB-2〜7 完了 (2026-03-29)**: `LICENSE` / `THIRD_PARTY_NOTICES.md` / `CONTRIBUTING.md` 作成。`docs/templates/gitignore_public.txt` 作成。README から公開除外ファイルリンク削除。**PUB-6 除外リスト確定**: `CLAUDE.md` / `Introduction_for_LLM.txt` / `docs/dev_history*.md` を公開除外決定。
**M3.11 PUB-1・PUB-8 完了 / プロジェクト改名 (2026-03-29)**: リポジトリ改名 (`NMR-MATLAB-Universal-Analyzer` → **AnyNMR**)・GitHub ユーザー名変更 (`PiyoPapa` → `ynoda714`)。Dev repo: `ynoda714/AnyNMR_dev` (ローカル: `20260329_AnyNMR_dev`)、Public repo: `ynoda714/AnyNMR` (ローカル: `20260329_AnyNMR`)。`scripts/sync_to_public.ps1` 作成・動作確認済み。v0.6.0 公開 push 完了。**M3.11 全タスク完了 → v0.6.0 リリース準備完了**。

---

## M3.10: Visualization & UX Enhancement (L1–L3) — ✅ 完了 (2026-03-29)

> **背景**: M0–M5.5 + M3.9 で機能・第一印象の整備は完了したが、可視化の質（注釈视认性・FID表示・Quick Settings充実度・体験入口）がまだ最小限に留まっている。初回ユーザーが「最高の可視化」を即体験できる状態にする。
>
> **方針決定 (2026-03-27)**:
> - 論点①: 候補B + main_nmr.m Quick Settings 拡充。`scripts/quick_look.m` を追加（`scripts/` は `run_reproduction.m` の先例あり。CLAUDE.md に注記更新）
> - 論点②: デフォルトカラーは黒固定維持（`publication` スタイルとの一貫性）
> - 論点③: ピーク注釈の重なり → 上位N件 + 間隔閾値フィルタの組合せ
> - 論点④: FID は Section 4 でデフォルト表示（`NMR_SHOW_FID = true` でオプトアウト可能）
>
> **3層 UX 方針決定 (2026-03-29)**:
> `scripts/quick_look.m` / `main_nmr.m` / API 直接呼び出しの 3 層でターゲット別体験を提供する。
> アプリ化 (M6) でも同じ概念が対応する（クイックスタートボタン / 設定パネル / 外部 API）。
>
> | 層 | 入口 | 対象 | 特徴 |
> |---|---|---|---|
> | **Tier 1: 即体験** | `scripts/quick_look.m` | 初回ユーザー・学部生 | DATA_PATH 1行のみ変更 → F5。プリセット固定、エクスポートなし、画面表示で完結 |
> | **Tier 2: カスタマイズ＋保存** | `main_nmr.m` | 卒研～修士 | Quick Settings でパラメータ制御、セクション実行、成果物保存 (runDir)。再現性のある処理記録 |
> | **Tier 3: API 直接** | `nmr.*` 関数群 | 博士・開発者 | バッチ処理・ML・カスタムスクリプト。完全な自由度 |
>
> - `quick_look.m` は意図的に軽く保つ（Section 構成にしない、エクスポートなし）
> - `main_nmr.m` はフルパイプラインとして Quick Settings の充実を継続
> - 両スクリプト冒頭コメントに「誰向けか」「次のステップはどこか」の導線を明記

### タスク一覧

| # | タスク | 内容 | 優先 | 状態 |
|---|---|---|---|---|
| VIS-1 | ピーク注釈視認性改善 | `plotSpectrum1D` に `'PeakAnnotMaxN'`(デフォルト10) + `'PeakAnnotMinSpacing'`(デフォルト0.05 ppm) 追加。上位N件に絞り、隣接ppm < spacing のラベルは非表示 | Must | ✅ |
| VIS-2 | Quick Settings 拡充 | `NMR_SHOW_FID=true`, `NMR_XLIM=[]`, `NMR_PEAK_MAX_N=10`, `NMR_PEAK_MIN_SPACING=0.05` を Section 1 に追加。Section 4, Section 3 に各設定を反映 | Must | ✅ |
| VIS-3 | Section 4 FID 表示追加 | `NMR_SHOW_FID=true` 時に `nmr.visualization.plotFid(nmrData)` を Section 4 冒頭で呼ぶ。Section 5 の Export で `fid_plot.png` も保存 | Must | ✅ |
| VIS-4 | `scripts/quick_look.m` 新設 | データパス1行変更だけで最適設定（em窓・autoPhase・snipベースライン・ピーク検出・FID表示・Section4ヒント）で完走するクイック体験入口スクリプト | Must | ✅ |
| VIS-5 | Section 4 動的ガイダンス強化 | MATLAB ハイパーリンク (`<a href="matlab:...">`) を活用し、サマリー末尾のコマンドヒントをクリッカブルに。層別（学部/修士/博士）ヒントを状態ベースで出し分け | Should | ⏸ defer (M6) |
| VIS-6 | CLAUDE.md 規約注記更新 | `scripts/` は `run_reproduction.m` に加え `quick_look.m` も許容することを注記。「フロントスクリプトは `main_nmr.m` 1本のみ」の精神（`src/` 内のロジック散在防止）は維持 | Must | ✅ |
| VIS-7 | データ読込直後メタデータ表示 | `nmr.util.printMeta(nmrData)` を新設。Section 2 直後および `quick_look.m` のロード直後にベンダー・核種・周波数・溶媒・データ点数・SW・次元数を一覧表示。`nmr.util.log.print` 使用。nmrglue の `print_header()` に相当する機能 | Must | ✅ |
| VIS-8 | 3層 UX 導線コメント整備 | `quick_look.m` 冒頭に「次は main_nmr.m へ」、`main_nmr.m` 冒頭に「API 直接使用は CLAUDE.md 参照」の導線。各スクリプトの PURPOSE に対象ユーザーを明記 | Must | ✅ |

### 完了条件
- `scripts/quick_look.m` のパス1行変更で実行するだけで メタデータ + FID + スペクトル + ピーク表が表示される
- ピーク注釈が上位10件に絞られ、隣接ラベルが重なって判読不能になるケースがない
- Section 4 で FID Figure がデフォルト表示される（`NMR_SHOW_FID=false` で抑制可能）
- データ読込直後にメタデータ一覧が自動表示される（main_nmr / quick_look 両方）
- `quick_look.m` と `main_nmr.m` の役割区分が冒頭コメントで明確にユーザーに伝わる
- 既存回帰テスト全 PASS（`plotSpectrum1D` の新オプションは後方互換）

---

## M4.7 E-4: 2D F1 自動位相補正 — ⬜ defer → v0.7

> M4.7 Phase A–E-3b は v0.5.0 で完了。詳細 → [dev_history.md](docs/dev_history.md) / [dev_history_archive.md](docs/dev_history_archive.md)

| タスク | 内容 | 状態 |
|---|---|---|
| E-4 | `autoPhaseF1` + 品質メトリクス (ADR-024) | **Must**。Xu COSY で F1 位相 std=69° → 補正必須。全 FnMODE 対応。推奨UX=半自動 |

#### E-4 実行計画

| ステップ | 完了条件 |
|---|---|
| ~~E-4.0 ADR-023 予約フィールド文書化~~ | ~~`nmr_data_spec.md` に `correlations` / `assignments` / `info.sample_id` 追加~~ ✅ |
| E-4.1 要件固定・ADR-024 起票 | `phase_quality_f1` I/O・ログ仕様を ADR で凍結 |
| E-4.2 基本実装 (QF/TPPI) | `autoPhaseF1` 実装、Xu COSY で F1 位相分散改善確認 |
| E-4.3 States 系対応 | States / States-TPPI テスト通過 |
| E-4.4 Echo-AntiEcho 対応 | 実データ回帰テスト通過 |
| E-4.5 品質ゲート・UI連携 | 半自動UX + ログ可視化 |
| E-4.6 回帰・文書化 | Unit/Smoke/Batch 緑化 |

---

## M3.11: Public Release Preparation — ✅ 完了 (2026-03-29)

> **背景**: GitHub 公開に向けた整備。開発用リポジトリと公開用リポジトリを分離し、細かいコミット履歴を混入させない運用とする。
> コンプライアンス・ライセンス・帰属表示を整え、公開後のコミュニティ対応体制を最小限で確立する。

### 方針
- **リポジトリ分離**: 開発用 repo (private) → 公開用 repo (public) への一方向同期。`.git` 除外のファイルコピーで履歴を隔離
- **ライセンス**: MIT License（学術 MATLAB ツールの事実上の標準）
- **データポリシー**: NMR 生データの二次配布なし。`data/external/` は公開対象外
- **サポート方針**: 個人余暇プロジェクト。Issue 歓迎／対応は best-effort

### タスク一覧

| # | タスク | 内容 | 優先 |
|---|---|---|---|
| PUB-1 | 公開同期スクリプト作成 | `scripts/sync_to_public.ps1` (開発 repo 専用・非公開)。robocopy で `.git`/`data/external`/`result`/`venv`/`logs`/`config/settings.json`/`tools/_*`/一時ファイル を除外して公開ローカルへ上書きコピー。実行後に差分確認プロンプトを表示。公開 repo 先 `docs/templates/gitignore_public.txt` を `.gitignore` として配置 | Must | **✅ 完了** |
| PUB-2 | LICENSE ファイル作成 | MIT License テキストをリポジトリルートに配置 | Must | **✅ 完了** |
| PUB-3 | THIRD_PARTY_NOTICES.md 作成 | アルゴリズム帰属表示を集約。学術論文参照（実装を移植したコードはないが、アルゴリズムの出典を明記）。対象: Chen 2002 (autoPhase), Eilers & Boelens 2005 (ALS), Ryan 1988 (SNIP), Dieterle 2006 (PQN), Thompson 1987 (pseudo-Voigt), IUPAC 2001 (核種定数), ASTM E386-90 (SNR) | Must | **✅ 完了** |
| PUB-4 | README.md 公開向けセクション追加 | Disclaimer / Data Policy / Contributing / License セクション。開発用 README にも先行記載。Documents テーブルから公開対象外 (`CLAUDE.md`, `docs/dev_history*.md`) を削除済み | Must | **✅ 完了** |
| PUB-5 | .gitignore 公開版調整 | 公開 repo 用 `.gitignore` テンプレート作成。`tools/_*` 除外、`CLAUDE.md`/`Introduction_for_LLM.txt` の扱い決定 (除外) | Must | **✅ 完了** |
| PUB-6 | 公開除外ファイル一覧確定 | `data/external/`, `result/` 内実体, `logs/`, `venv/`, `config/settings.json`, `tools/_*.py`, `batch_tmp.txt`, `test_result*.txt`, `Introduction_for_LLM.txt`, `docs/dev_history*.md`(除外決定), `CLAUDE.md`(除外決定) の除外リスト最終確認 | Must | **✅ 完了** |
| PUB-7 | CONTRIBUTING.md 作成 | Issue テンプレート（バグ報告・機能リクエスト）、新ベンダー/実験タイプ対応リクエスト歓迎の旨を記載。最小限でよい | Should | **✅ 完了** |
| PUB-8 | 初回公開ドライラン | 同期スクリプト実行 → 公開 repo ローカルで全 Unit テスト PASS 確認 → `git diff` で意図しないファイル混入なしを確認 | Must | **✅ 完了** |
| PUB-9 | `.m` 内日本語残存チェック | `src/` 配下の `.m` ファイルに対して非 ASCII 文字を grep で洗い出し、全て英語化。コマンドウィンドウ出力（`nmr.util.log.*` / `fprintf` / `error` / `warning` / `disp`）および インラインコメント対象。新規コードは英語のみとし、本タスクで既存コードを一括確定 | Must | **✅ 完了** |

### PUB-6 除外リスト (確定済み 2026-03-29)

| 対象 | 判定 | 理由 |
|---|---|---|
| `data/external/` | 除外 | NMR 生データの二次配布禁止 |
| `result/` 内実体 | 除外 | 生成物 (`.gitignore` 管理済み) |
| `logs/` | 除外 | `.gitignore` 管理済み |
| `venv/`, `.venv/` | 除外 | `.gitignore` 管理済み |
| `config/settings.json` | 除外 | `.gitignore` 管理済み |
| `tools/_*.py` | 除外 | 開発専用プローブスクリプト (sync スクリプト不コピー) |
| `batch_tmp.txt`, `test_result*.txt` | 除外 | `.gitignore` 管理済み |
| `Introduction_for_LLM.txt` | 除外 | AI コンテキストファイル、非公開 |
| `CLAUDE.md` | **除外** | AI 開発規約・内部計画情報、ユーザー向けでない |
| `docs/dev_history.md` | **除外** | 開発ログ、内部実装記録 |
| `docs/dev_history_archive.md` | **除外** | 開発ログアーカイブ |
| `docs/templates/gitignore_public.txt` | sync 時に公開 repo の `.gitignore` として配置 |

---

### 帰属表示について

本プロジェクトのアルゴリズム実装は AI 支援による自動生成が中心であり、外部ライブラリのソースコードを直接コピーしたものはない。
ただし、以下の学術論文・規格に記載されたアルゴリズムを実装しているため、`THIRD_PARTY_NOTICES.md` で出典を明記する:

| アルゴリズム | 参照 | 使用箇所 |
|---|---|---|
| エントロピー最小化自動位相補正 | Chen et al. (2002) J. Magn. Reson. 158, 164-168 | `autoPhase.m` |
| 非対称最小二乗平滑化 (ALS) | Eilers & Boelens (2005) Anal. Chem. (Leiden Univ. report) | `correctBaseline.m` |
| SNIP ベースライン推定 | Ryan et al. (1988) Nucl. Instr. Meth. B 34, 396-402 | `correctBaseline.m` |
| 確率的商正規化 (PQN) | Dieterle et al. (2006) Anal. Chem. 78, 4281-4290 | `buildFeatureMatrix.m` |
| 疑似 Voigt 近似 | Thompson et al. (1987) J. Appl. Cryst. 20, 79-83 | `fitPeaks.m` |
| 核種定数 | IUPAC (2001) | `nucleusTable.m` |
| SNR 定義 | ASTM E386-90 | SNR 推定全般 |

### 完了条件
- `scripts/sync_to_public.ps1` が冪等に動作し、公開不要ファイルが混入しない
- 公開 repo ローカルで Unit テスト全 PASS
- `LICENSE`, `THIRD_PARTY_NOTICES.md`, `CONTRIBUTING.md` がルートに存在
- README に Disclaimer / Data Policy / Contributing / License セクションが存在

---

## M3.12: Open Format Hub — JCAMP-DX / nmrML (L1) — ⬜ 未着手

> **背景**: 本プロジェクトのフィロソフィーは「すべての NMR データを読める状態に戻す」こと。
> ベンダーバイナリ 3 種 (JEOL/Bruker/Varian) の対応は完了したが、オープンデータ交換規格への対応が未実装。
> JCAMP-DX は SDBS・HMDB・NMRShiftDB2 等の主要データベースで広く使われ、実データ入手が容易。
> nmrML は EU プロジェクト由来の XML ベース規格で、プロジェクト自体は休眠中 (最終コミット 2021年) だが、
> NP-MRD 等のデータベースに nmrML 形式データが存在するため「救命」の価値がある。
>
> **戦略的位置づけ**: `nmrData` を「フォーマットハブ」として確立する。
> ベンダーバイナリ + オープン規格の両方を吸収し、統一的に処理・可視化・ML に接続する。
> 将来のエクスポート (nmrData → JCAMP-DX/nmrML) でハブの双方向化を図る (L3)。
>
> ```
> JEOL .jdf ──────┐
> Bruker fid/ser ──┤
> Varian .fid ─────┤
> JCAMP-DX .jdx ───┼──→  nmrData  ──→  処理・可視化・ML
> nmrML .nmrML ────┤         ↓
> (将来: NMReDATA) ┘    エクスポート (L3)
>                     ├→ JCAMP-DX
>                     ├→ nmrML
>                     ├→ JSON
>                     └→ CSV / MAT
> ```

### JCAMP-DX 読込 (`nmr.io.loadJcampDx`)

> IUPAC 策定。拡張子 `.jdx` / `.dx`。テキスト形式。NMR 拡張は Davies & Lampen (1993)。
> Bruker `acqus` は JCAMP-DX サブセットであり、`parseAcqus` が既に LDR パーサーとして存在する。
> ベンダーごとの「方言」が最大のリスク ("most vendor implementations differ slightly")。

| # | タスク | 内容 | 優先 |
|---|---|---|---|
| JDX-1 | 1D FID 読込 (AFFN) | `##DATA TYPE= NMR FID` + `##XYDATA= (X++(Y..Y))` (ASCII 固定小数点)。最小限の LDR パース (`##.OBSERVE FREQUENCY`, `##NPOINTS`, `##XUNITS`, `##YUNITS`)。`nmrData` に正規化 | **Must** |
| JDX-2 | 1D スペクトル読込 (AFFN) | `##DATA TYPE= NMR SPECTRUM` + `##XYDATA`。処理済みデータを `spec.data` に格納し `proc.isFT=true` でロード。ppm 軸を `##FIRSTX`/`##LASTX` から構築 | **Must** |
| JDX-3 | 圧縮データ形式対応 | ASDF (`##XYDATA= (X++(Y..Y))` 差分圧縮)、SQZ (squeezed digits)、DIFDUP (差分+重複桁)、PAC (packed form) のデコーダー実装。SDBS 等の実ファイルで多用 | **Must** |
| JDX-4 | Bruker JCAMP 方言 | TopSpin エクスポートの `.jdx` 特有のパラメータ名・配列書式。`##$` プレフィックス付き LDR の扱い | Should |
| JDX-5 | JEOL Delta JCAMP 方言 | Delta エクスポート固有のメタデータ構造。実データ依存 | Should |
| JDX-6 | MestReNova JCAMP 方言 | MestReNova エクスポート固有。最も普及しているため実データ入手しやすい | Should |
| JDX-7 | 2D JCAMP-DX (NTUPLES) | `##DATA TYPE= nD NMR FID` + `##NTUPLES` ブロック。複雑度が高い | Could (実データ入手後) |
| JDX-8 | 検証: SDBS データ | 産総研 SDBS の 1H/13C JCAMP-DX でスモークテスト。日本の大学で最も使われる DB | Must |
| JDX-9 | 検証: HMDB / NMRShiftDB2 | 公開 DB データでの互換性確認 | Should |

### nmrML 読込 (`nmr.io.loadNmrMl`)

> XML (Base64 エンコード IEEE 754 FID)。MATLAB `xmlread()` でパース可能。
> プロジェクト休眠中 (GitHub 32 stars, 最終リリース 2017) だが、変換済みデータが存在する。

| # | タスク | 内容 | 優先 |
|---|---|---|---|
| NML-1 | 1D FID 読込 | `<fidData>` の Base64 デコード + IEEE 754 変換。`<acquisitionParameterSet>` から bf/sw/npts/nucleus 抽出。`nmrData` に正規化 | Should |
| NML-2 | 1D スペクトル読込 | `<spectrumData>` の Base64 デコード。ppm 軸構築。`proc.isFT=true` | Should |
| NML-3 | nmrCV オントロジーマッピング | nmrML は制御語彙 (CV) でパラメータを参照する。CV term → `nmrData` フィールドのマッピングテーブル作成 | Should |
| NML-4 | 2D nmrML | 2D データの読込。実データ確認後 | Could |
| NML-5 | 検証: nmrML example data | nmrML 公式リポジトリの example を `.nmrML` ファイルとして読込確認 (現在は生データとして NMRML_001/002/003 で PASS 済み) | Should |
| NML-6 | 検証: NP-MRD データ | Natural Products MRD の nmrML データ読込。現在は「全データが nmrML 形式」として除外中 (data_inventory.md) | Could |

### 共通タスク

| # | タスク | 内容 | 優先 |
|---|---|---|---|
| FMT-1 | `detectVendor` 拡張 | `.jdx`/`.dx` → JCAMP-DX、`.nmrML` → nmrML を自動判定に追加 | Must |
| FMT-2 | スペクトル入力モード ADR | 処理済みスペクトル読込時の `nmrData` 設計を ADR で定義。`raw.fid` が空で `spec.data` のみ設定されるケースの取り扱い | Must |
| FMT-3 | `info.vendor` 拡張 | `'JCAMP-DX'`, `'nmrML'` を `info.vendor` (または `info.format`) に追加。元ベンダー情報が取れる場合は `info.orig_vendor` に保持 | Must |
| FMT-4 | Unit テスト | `TestLoadJcampDx.m`, `TestLoadNmrMl.m` 新設。synthetic テストデータで基本動作検証 | Must |
| FMT-5 | Smoke テスト | 実データ依存テスト。SDBS / HMDB / nmrML examples | Must |
| FMT-6 | JSON エクスポート | `nmr.io.exportJson(nmrData, filePath)`: `nmrData` の params/info/proc/peaks/quant を JSON 出力。`spec.data`/`raw.fid` は巨大なため除外（オプション `'IncludeData', true` で含める）。`jsonencode` + `fwrite` で実装。外部ツール連携・Web API 入力・メタデータ保存用途 | Should |

### 実データ入手方針

| ソース | フォーマット | 入手性 | 優先 |
|---|---|---|---|
| **SDBS** (産総研) | JCAMP-DX | ◎ Web ダウンロード可 | 最優先 |
| **HMDB** | JCAMP-DX | ◎ FTP 公開 | 高 |
| **NMRShiftDB2** | JCAMP-DX | ◎ オープン | 高 |
| **nmrML GitHub examples** | nmrML | ○ 3 ファイル (既に生データとして検証済み) | 中 |
| **NP-MRD** | nmrML | △ アカウント要 | 低 |
| MestReNova エクスポート | JCAMP-DX | △ 手動生成 | 中 |
| TopSpin エクスポート | JCAMP-DX | △ 手動生成 | 中 |

### 完了条件
- `nmr.io.loadJcampDx` が SDBS 1H/13C の JCAMP-DX を正しく `nmrData` に変換できる
- 圧縮形式 (ASDF/DIFDUP/SQZ) の少なくとも 1 種が動作する
- `nmr.io.loadNmrMl` が nmrML 公式 example の 1D FID を `nmrData` に変換できる
- `detectVendor` が `.jdx` / `.nmrML` を自動判定できる
- 処理済みスペクトル入力時に `proc.isFT=true` で正しくロードされる
- `nmr.io.exportJson` が params/info/proc/peaks を正しく JSON 出力できる
- Unit + Smoke テストが全 PASS

---

## M6: App Designer GUI (L1–L3)

> M4.5 再現検証クリア後に UI を被せる。関数が揃い正確性も実証済みであればアプリ化は容易。

- [ ] `nmr.io.loadData` ファクトリ関数: `detectVendor` + 個別パーサー呼び出しを統合した単一エントリ
- [ ] ファイル選択ダイアログ（ベンダー自動判定）
- [ ] 処理パラメータパネル (CONFIG 構造体 → パイプラインガード条件の体系化)
- [ ] リアルタイムプレビュー
- [ ] 位相調整スライダー
- [ ] `nmr.util.diagnosticDump`: MATLAB バージョン・OS・nmrData メタデータのテキスト出力 (Issue 報告用)
- [ ] mlapp パッケージング

---

## M7: Web Deployment (L1–L3) — 保留

> MATLAB Web App Server では `py.*` が使えないため RDKit 連携には REST API が必要。

- [ ] MATLAB Web App Server 配信調査
- [ ] ブラウザ互換 UI 設計
- [ ] `nmr.io.loadFromZip`: ZIP アップロード → 自動判定 → `nmrData` 変換
- [ ] デプロイスクリプト

---

## 追加候補タスク

> M4.7 に含まれるタスク（ピークフィッティング・ベースライン高度化等）はここには記載しない。

### L1 補強 (パーサー・基盤)
- Bruker TopSpin 4.x `acqus` 差異対応 (DSPFVS/DECIM 世代差)  
- Bruker GRPDLY 機種別検証 (TopSpin 1.x–4.x 群遅延値差)
- XWIN-NMR 互換性修正 (acqus フォーマット差)
- 多核種 (19F/31P/29Si/27Al) `nucleusTable` 拡張 ← P09 で部分対応
- MRRC-J 旧フォーマット変換
- **JEOL Arrayed Data (J-03)**: T1/T2 測定等の多重FID 対応。`TOTAL_BLOCKS` に基づく 3D 行列化、`doFFT` の列ごと FFT 対応。**DOSY 解析の前提として先行実装が必要**
- **JEOL 2D Axis Swap (J-04)**: `DATA_PARTITION` フラグ解析による F1/F2 格納順自動検出 + `transpose()` 処理。問題が顕在化するデータ入手時に対応- **JCAMP-DX / nmrML 読込** → M3.12 として独立マイルストーン化（下記参照）
### L2 拡張
- データベース連携（実験記録との紐付け）
- RDKit 連携による構造提案スコアリング
- レポート生成テンプレート (PDF/HTML)
- **2D クロスピーク検出 → `correlations` 実装**: ADR-023 で予約済みの `nmrData.correlations` struct array を実データで populate する。2D ピーク検出アルゴリズム + `semantic_tag` 自動付与

### L3 拡張
- **固体 NMR 強化**: MAS 実験の専用パラメータ対応 (現在は cpmastest で PASS 確認済み程度)
- Deep Learning Toolbox による自動位相補正・ピーク検出の高度化
- `nmrData` → JCAMP-DX / nmrML / NMReDATA エクスポート (「ハブ」の双方向化、M3.12 完了後)

### コードモダナイズ (低優先)
- **STR-1 `string` 型移行 Phase 1 (即実施可)**: `inputParser` バリデータの `ischar(x)` を `ischar(x) || isstring(x)` に統一。新規コードは `"..."` リテラルを使用するルールを CLAUDE.md に追記。`fgetl` EOF 判定 (`ischar(line)`) は変更禁止（仕様上必須）。
- **STR-2 `string` 型移行 Phase 2 (ADR 改訂後)**: `nmrData` 構造体フィールド (`info.vendor`, `params.nucleus` 等) を `char` から `string` に移行。ADR 改訂・テスト更新が必要なため M3.11 完了後以降に対応。MathWorks コーディングガイドライン (2025-09) 準拠。

---

## リスクと対策

| リスク | 対策 | 状態 |
|---|---|---|
| Toolbox 依存 | Campus-Wide License 契約校ターゲット | 受容 |
| Bruker 2D XDIM de-tiling 未実装 | WARN 追加済み。完全 de-tiling は XDIM>1 実データ入手後 | 継続 |
| MATLAB Online 制限 | M7 で対処 (ADR-009) | 先送り |
| JCAMP-DX ベンダー方言差異 | Phase 式で対応: AFFN → 圧縮 → 方言。SDBS で早期検証 | M3.12 |
| nmrML 休眠・データ希少 | 公式 example + NP-MRD で検証。不足時は Could に格下げ | M3.12 |

---

## 品質プロセス

- **ADR 準拠検証**: `TestNmrDataConvention.m` 自動検査 + マイルストーン完了ゲート。詳細 → `CLAUDE.md`
- **許容差レビュー**: `AbsTol ≥ 0.05` の箇所を grep 確認、マイルストーン完了時
- **パーサー値テスト**: 改修時に isfield → 値テスト 1 件以上追加
- **2D ピーク許容差**: Phase E 着手時に `1.5×bin` の妥当性再検証

---

## 関連ドキュメント

| ファイル | 内容 |
|---|---|
| `CLAUDE.md` | アーキテクチャ・規約・コマンド早見表 |
| `docs/function_reference.md` | 全 42 関数のシグネチャ・オプション一覧 |
| `docs/quickstart.md` | 実行手順・FAQ |
| `docs/dev_history.md` | 実装ログ (M3.9 + M4.7 Phase E) |
| `docs/dev_history_archive.md` | アーカイブ済み開発ログ (M0–M5.5) |
| `docs/adr.md` | 設計決定記録 (ADR-001～023) |
| `docs/nmr_data_spec.md` | `nmrData` 構造体仕様 |
| `docs/batch_validation.md` | バッチ検証結果・カバレッジ行列 |
| `docs/data_inventory.md` | データ在庫・レジストリ管理 |
| `docs/release_v0.5.0.md` | v0.5.0 リリースノート |

---

## 参考資料

- [MathWorks FEX#168886](https://jp.mathworks.com/matlabcentral/fileexchange/168886): NMR Data Processing (Hossein Jooya) — Bruker 1D/2D/3D 処理例
- `docs/m4_research.md`: M4 事前調査 (2D/qNMR 設計リサーチ)
- `docs/parser_investigation.md`: パーサーバグ調査 (BUG-01/02, CAL-01)
