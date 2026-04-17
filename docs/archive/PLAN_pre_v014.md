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
| M4.7 E-4 | 2D F1 自動位相補正 (`autoPhaseF1`) | ✅ | v0.7 |
| M3.12 コア | Open Format Hub コア実装 (JCAMP-DX / nmrML / JSON Export) | ✅ | v0.7 |
| **M3.12 完了** | **Open Format Hub 完了 (Smoke テスト + ベンダー方言)** | **✅ Phase D ✅** | **v0.8** |
| **v0.9** | **核種実データ検証 NUC-1 (¹⁹F) + NUC-2 (³¹P)** | **✅** | **v0.9** |
| **v0.10** | **L2 帰属アルゴリズム (ADR-023 設計 → 2D クロスピーク)** | **✅** | **v0.10** |
| v0.11 | **NUC-3・緩和拡張 (ADR-028/029)・L1/L2 強化 (GRPDLY・JDX-9・SNR・DEPT-HSQC・STR-1)** | **✅** | **v0.11** |
| **v0.12** | **JDX-7 NTUPLES 読込完了 + テスト品質強化** | **🚧** | **v0.12** |
| **v0.13** | **DOSY 解析 (ADR-030) — fitDOSY / plotDOSY** | **🚧** | **v0.13** |
| M6 | App Designer GUI | ⬜ | — |
| M7 | Web Deployment | 保留 | — |

**最新テスト状況 (2026-04-04)**: Unit 1,293 PASS / 0 FAIL (+63件 DOSY-D2/D3/テスト品質監査 追加)。ADR 30 件。TestLoadJeolArrayed 12件は実データ依存・既存。
リリース履歴・各バージョンの変更詳細 → [`CHANGELOG.md`](CHANGELOG.md)

---

## M3.12: Open Format Hub — ✅ v0.8.0 完了

> 実装詳細 → [dev_history_archive.md](docs/dev_history_archive.md)

残タスク:

| # | タスク | 状態 | 理由 |
|---|---|---|---|
| JDX-4 | Bruker JCAMP 方言 | ❄️ 凍結 | 公開データなし。実機接続が必要 |
| JDX-5 | JEOL Delta JCAMP 方言 | ❄️ 凍結 | 公開データなし。実機接続が必要 |
| JDX-6 | MestReNova JCAMP 方言 | ❄️ 凍結 | 商用ライセンス依存。入手経路なし |
| **JDX-7** | **JCAMP-DX NTUPLES (R+I pages)** | **✅ v0.12.0 完了** | **IUPAC 8 ファイル PASS (JDX-I1〜I8)。TestLoadJcampDx 31 件 PASS** |
| JDX-9 | NMRShiftDB2 追加検証 | ✅ v0.11 完了 | |
| NML-4 | 2D nmrML | ❄️ 凍結 | NP-MRD は nmrML 形式だが API 非公開。公開 raw データなし |
| NML-6 | NP-MRD データ検証 | ❄️ 凍結 | NP-MRD サイトは API 非公開。入手手段なし |

---

## M6: App Designer GUI (L1–L3) — ❄️ 凍結（協力者待ち）

> バックエンドのロジックは完成済み。UI を被せる作業自体は技術的に可能だが、
> 現在の開発体制（個人の余暇活動）では継続が困難。
> 貢献を歓迎します → [CONTRIBUTING.md](CONTRIBUTING.md)

- [ ] `nmr.io.loadData` ファクトリ関数: `detectVendor` + 個別パーサー呼び出しを統合した単一エントリ
- [ ] ファイル選択ダイアログ（ベンダー自動判定）
- [ ] 処理パラメータパネル (CONFIG 構造体 → パイプラインガード条件の体系化)
- [ ] リアルタイムプレビュー
- [ ] 位相調整スライダー
- [ ] `nmr.util.diagnosticDump`: MATLAB バージョン・OS・nmrData メタデータのテキスト出力 (Issue 報告用)
- [ ] mlapp パッケージング

---

## v0.10.0: L2 帰属アルゴリズム (ADR-023) — ✅ v0.10.0 完了

> 実装詳細 → [dev_history_archive.md](docs/dev_history_archive.md)

---

## v0.11.0: NUC-3・緩和拡張 (ADR-028/029)・L1/L2 強化 + TEST修正 — ✅ 完了

> 実装詳細 → [dev_history.md](docs/dev_history.md)

| タスク | 内容 | 状態 |
|---|---|---|
| NUC-3 | ¹⁵N 実データ検証 (BMRB HSQC Bruker×3 + Varian×1) | ✅ |
| ADR-028 | 多指数緩和フィッティング T2\_biexp + AIC/BIC モデル選択 (`fitRelaxation` 拡張) | ✅ |
| ADR-029 | nmrData エクスポート双方向化 (`exportJcampdx` / `exportNmrMl` 新設) | ✅ |
| ① | Bruker TopSpin 4.x + GRPDLY 機種別検証 (MRRC 多世代 + HV TS4) | ✅ |
| ② | JDX-9 NMRShiftDB2 追加検証 (`test_load_nmrshiftdb2_smoke.m` 3/3 PASS) | ✅ |
| ③ | 2D クロスピーク検出 → `correlations` | ✅ v0.10.0 完了 |
| ④ | 2D SNR 推定 (`estimateSNR2D` 新設) | ✅ |
| ⑤ | DEPT-HSQC 多重度統合 (`editHsqcWithDept` 新設) | ✅ |
| ⑥ | STR-1 string 型移行 Phase 1 | ✅ |
| TEST-A1 | `editHsqcWithDept` 非 HSQC 保護バグ修正 | ✅ 2026-04-03 |
| TEST-B1 | `estimateSNR2D` tooFewNoisePoints テスト追加 | ✅ 2026-04-03 |
| TEST-B2 | `TestEstimateSNR.m` 新規作成 (18 件) | ✅ 2026-04-03 |
| TEST-B3 | MAD 外れ値除去テスト追加 | ✅ 2026-04-03 |
| TEST-C1 | `editHsqcWithDept` deptResult フィールド検証追加 | ✅ 2026-04-03 |
| TEST-C2 | `estimateSNR` / `estimateSNR2D` proc.history 記録追加 | ✅ 2026-04-03 |

---

## v0.12.0: Open Format 拡張 (JDX-7) + JEOL Arrayed (J-03) — 🚧 実装中

### タスク状況

| # | タスク | 難易度 | 状態 | 根拠 |
|---|---|---|---|---|
| JDX-7 | **JCAMP-DX NTUPLES (R+I pages)** | 中 | ✅ 完了 | IUPAC 8 ファイル PASS。TestLoadJcampDx 31 件 PASS |
| J-03 | **JEOL Arrayed Data (T1/T2 多重 FID)** | 中 | ✅ 完了 | `MRRC-J-003` (T1 IR, 旧 Delta) で動作確認。TestLoadJeolArrayed 12 件 |

> J-03 実装は DOSY 解析の前提でもある。

---

## v0.13: DOSY 解析 (ADR-030) — 🚧 進行中

> J-03 完了 (v0.12.0) により前提が整った。設計は ADR-030 に確定。
> DOSY-D1 完了 (2026-04-04)。取得済みデータ: **DOSY_B001〜B008 + DOSY_V001** (合計 9 件)。

### 取得済み DOSY データセット (DOSY-D1 成果)

| ID | vendor | ソース | 特記 |
|---|---|---|---|
| DOSY_B001 | Bruker 500MHz | Manchester DOSY Toolbox v2.7 (GPL) | PULPROG=Doneshot, ngrad=10 |
| DOSY_V001 | Varian 500MHz | Manchester DOSY Toolbox v2.7 (GPL) | seqfil=Doneshot, ngrad=125 |
| DOSY_B002 | Bruker 400MHz | Zenodo 16756131 (CC-BY 4.0) | gdp_dosyoneshot_tlg, ngrad=16 |
| DOSY_B003 | Bruker 400MHz | Zenodo 12170718 CoLD-CoP (CC-BY 4.0) | ledbpgp2s, ngrad=256; **skip** (NMRPipe .ft1 のみ) |
| DOSY_B004 | Bruker 400MHz | Zenodo 12170718 CoLD-CoP (CC-BY 4.0) | ledbpgp2s, ngrad=256; **skip** (NMRPipe .ft1 のみ) |
| DOSY_B005 | Bruker 400MHz | Zenodo 12170718 CoLD-CoP (CC-BY 4.0) | ledbpgp2s, ngrad=256; test.fid あり |
| DOSY_B006 | Bruker 400MHz | Zenodo 12170718 CoLD-CoP (CC-BY 4.0) | ledbpgp2s, ngrad=256; ser あり |
| DOSY_B007 | Bruker 400MHz | Zenodo 12170718 CoLD-CoP (CC-BY 4.0) | ledbpgp2s, ngrad=256; ser あり |
| DOSY_B008 | Bruker 400MHz | Zenodo 12170718 CoLD-CoP (CC-BY 4.0) | ledbpgp2s, ngrad=256; ser あり |

> **参考実装スクリプト** (CC-BY 4.0 Snyder; `tools/reference/` に配置):
> `das_dosy_mn.m`, `linear_dosy_mn.m` (DOSY Toolbox + NMRPipe 連携)。
> AnyNMR への組み込み時はアルゴリズムのみ参考にした独自実装とし、
> コメントに `% cf. Snyder et al., doi:10.5281/zenodo.12170718` を付記。
> `THIRD_PARTY_NOTICES.md` への帰属記載が必要 (TODO)。

### タスク一覧

| # | タスク | 難易度 | 状態 | 備考 |
|---|---|---|---|---|
| DOSY-D1 | **実データ調査・取得** (Bruker/Varian DOSY raw) | 中 | ✅ | 9件取得・登録完了 (DOSY_B001〜B008, DOSY_V001)。registry 571行 |
| DOSY-D2 | **パーサー修正 — Bruker** (`loadBruker.m` + `difflist`/`vdlist` 読込) | 中 | ✅ | `difflist` 検出 → `raw.grad` (G/cm→T/m), `params.dosy_delta` (P[30]/1e6), `params.dosy_Delta` (D[20]). TestLoadBrukerDOSY 22 tests PASS |
| DOSY-D3 | **パーサー修正 — Varian** (`loadVarian.m` + `gzlvl1`/`del`/`gt1` 読込) | 中 | ✅ | `array="gzlvl1"` 検出 → `raw.grad` (DAC×DAC_to_G×0.01 T/m), `dosy_delta`(gt1), `dosy_Delta`(del). `validateNmrData` に DOSY 例外追加. TestLoadVarianDOSY 29 tests PASS |
| DOSY-D4 | **パーサー修正 — JEOL** (J-03 arrayed の grad 値取得) | 低〜中 | ✅ | `FIELD_STRENGTH` ブロック解析・companion file (.gdt/.gtb/.txt) 読込・`attachJeolDosyParams` 実装。TestLoadJeolArrayed 5件追加 |
| DOSY-F1 | **`computeDosyB`** (b-ファクター計算ヘルパー) | 低 | ✅ | `nmr.relax.computeDosyB(nmrData)` → [nGrad × 1] b-values. 14 Unit tests PASS |
| DOSY-F2 | **`fitDOSY`** (単一指数フィッティング) | 中 | ✅ | `nmr.relax.fitDOSY(bValues, specMatrix, ...)`。22 Unit tests PASS. b-scaling 実装済み |
| DOSY-F3 | **`attachDosy`** (nmrData ← result) | 低 | ✅ | `nmr.relax.attachDosy(nmrData, result)` → `nmrData.dosy`. 13 Unit tests PASS |
| DOSY-V1 | **`plotDOSY`** (2D DOSY マップ可視化) | 中 | ✅ | `nmr.visualization.plotDOSY` 実装。TestPlotDOSY 15件 PASS |
| DOSY-T1 | **合成データジェネレータ** + 単体テスト | 中 | ✅ | `generateSyntheticDosyData.m` 作成済み。51/51 Unit tests PASS |
| DOSY-T2 | **実データ smoke テスト** | 低 | ✅ | `tests/smoke/test_dosy_smoke.m`: Bruker (DOSY_B001) + Varian (DOSY_V001) エンドツーエンド PASS |
| DOSY-DOC | **`algorithm_guide.md` + `function_reference.md` 更新** | 低 | ✅ | `plotDOSY` 可視化セクション (6.7) 追加。`loadJeol` DOSY-D4 詳細追加。function_reference 7 関数に更新 |

### 完了基準

- `fitDOSY` に合成データを入力し、真の D (既知) を 5% 以内で回復できる
- 少なくとも 1 ベンダーの実 DOSY データで smoke テスト PASS
- `plotDOSY` が 2D DOSY マップを正常描画
- 全ユニットテスト 0 FAIL

---

## M7: Web Deployment (L1–L3) — ❄️ 凍結（協力者待ち）

> MATLAB Web App Server では `py.*` が使えないため RDKit 連携には REST API が必要。
> 現在の開発体制では継続不可。貢献を歓迎します → [CONTRIBUTING.md](CONTRIBUTING.md)

- [ ] MATLAB Web App Server 配信調査
- [ ] ブラウザ互換 UI 設計
- [ ] `nmr.io.loadFromZip`: ZIP アップロード → 自動判定 → `nmrData` 変換
- [ ] デプロイスクリプト

---

## 追加候補タスク

> M3.12 Phase D 完了後、v0.9 以降で段階的に取り組む候補。
> 優先度: **Must** (次バージョン) / **Should** (中期) / **Could** (長期・需要発生時) / **Won't** (当面見送り)

### 核種実データ検証 (NUC)

> 現状: ¹H / ¹³C / ¹⁹F / ³¹P / ¹⁵N は ◎ 検証済み。他核種は ppm 登録済みだが実データ検証不足。
> 主要公開 DB (MetaboLights / BMRB / Zenodo / Workbench) は Phase I–VI 調査済み。

| # | 核種 | 状態 | 在庫 | 備考 |
|---|---|---|---|---|
| NUC-1 | **¹⁹F** | ✅ | ZN_V002–006 (Varian) + CCS_0038 (JEOL) | ◎ 検証済み |
| NUC-2 | **³¹P** | ✅ | MRRC-B-TS32 (Bruker) + chemserv series | ◎ 検証済み |
| NUC-3 | **¹⁵N** | ✅ | BMRB_TD001/002/004/005 (Bruker 3件 + Varian 1件) | ◎ 検証済み (2026-04-02) |
| NUC-4 | ¹¹B | ❄️ 凍結 | chemserv に存在可能性あるが未確認 | 公開 DB には raw FID なし。Zenodo API 調査済みで空振り |
| NUC-5 | ²H | ❄️ 凍結 | なし | 実機依存。専用測定需要も低い |
| NUC-6 | ²⁹Si | ❄️ 凍結 | MRRC-B-TS13 × 1件のみ | 公開データなし。データ寄贈があれば対応可 |
| NUC-7 | ²³Na | ❄️ 凍結 | なし | 公開 DB 皆無 |
| NUC-8 | ¹⁷O | ❄️ 凍結 | なし | 低感度核種。測定事例自体が稀 |

> **凍結核種への対応方法**: 測定データを持つ方は Issue でご連絡ください。データ寄贈 / Pull Request を歓迎します。

### L1 補強 (パーサー・基盤)

| 項目 | 状態 | 難易度 | 備考 |
|---|---|---|---|
| Bruker TopSpin 4.x `acqus` 差異対応 (DSPFVS/DECIM) | ✅ v0.11 完了 | — | MRRC 多世代 + HV TS4 検証済み |
| Bruker GRPDLY 機種別検証 (1.x–4.x) | ✅ v0.11 完了 | — | 同上 |
| XWIN-NMR 互換性修正 | ⬜ 問題報告時 | 低 | 現状では問題報告なし |
| **JEOL Arrayed Data (J-03)** | **✅ v0.12.0** | **中** | MRRC-J-003 実データ動作確認。旧 Delta フォーマット自動判定 + TestLoadJeolArrayed 12件 |
| JEOL 2D Axis Swap (J-04) | ⬜ 問題顕在化時 | 低 | 現状では問題報告なし |
| JCAMP-DX NTUPLES (JDX-7) | **✅ v0.12.0** | — | IUPAC 8 ファイル PASS。loadJcampDx NTuple R+I ページ対応完了 |
| nmrML 2D (NML-4) | ❄️ 凍結 | 中 | 公開 raw データなし |

### L2 拡張

| 項目 | 状態 | 難易度 | 備考 |
|---|---|---|---|
| 2D クロスピーク検出 → `correlations` | ✅ v0.10.0 完了 | — | `detectCorrelations` 実装済 (ADR-023) |
| 2D SNR 推定 | ✅ v0.11.0 完了 | — | `estimateSNR2D` 実装済 |
| DEPT-HSQC 多重度分類 | ✅ v0.11.0 完了 | — | `editHsqcWithDept` 実装済 |
| 2D ベースライン補正 | ❄️ 凍結 | 中〜高 | GUI での ROI 指定が前提。M6 凍結に伴い保留 |
| 2D ボリューム積分 | ❄️ 凍結 | 中 | 同上 |
| レポート生成テンプレート (PDF/HTML) | ❄️ 凍結 | 中 | M6 App Designer と連動。M6 凍結に伴い保留 |
| データベース連携 | ❄️ 凍結 | 中 | 実験記録との紐付け。協力者が必要 |
| RDKit 連携 | ❄️ 凍結 | 高 | 構造提案スコアリング。Python 依存。協力者が必要 |

### L3 拡張

| 項目 | 状態 | 難易度 | 備考 |
|---|---|---|---|
| 多指数緩和フィッティング | ✅ v0.11.0 完了 | — | T2\_biexp + AIC/BIC (ADR-028) |
| `nmrData` エクスポート (JCAMP-DX/nmrML) | ✅ v0.11.0 完了 | — | exportJcampdx + exportNmrMl (ADR-029) |
| 固体 NMR 強化 (MAS) | ⬜ 問題報告時 | 中 | cpmastest PASS 確認済み。拡張は需要発生時 |
| **DOSY 解析** | 🔄 v0.13 進行中 | 高 | ADR-030。DOSY-F1/F2/F3/T1 ✅ (51 tests)。D1/D2/D3/V1/T2/DOC が残タスク |
| Deep Learning (位相補正・ピーク検出) | ❄️ 凍結 | 高 | 訓練データ収集が大きな障壁。協力者が必要 |

### コードモダナイズ

| 項目 | 状態 | 備考 |
|---|---|---|
| STR-1 `string` 型移行 Phase 1 | ✅ v0.11.0 完了 | |
| STR-2 `string` 型移行 Phase 2 | ❄️ 凍結 | `nmrData` フィールドの char→string。ADR 改訂必要。現実的な需要が不明 |

---

## テスト品質改善 (TEST) — ✅ 2026-04-03 全件完了

| ID | 対象 | 状態 |
|---|---|---|
| TEST-A1 | `editHsqcWithDept` 非 HSQC 保護バグ | ✅ |
| TEST-B1 | `estimateSNR2D` tooFewNoisePoints テスト | ✅ |
| TEST-B2 | `TestEstimateSNR.m` 新規作成 (18 件) | ✅ |
| TEST-B3 | MAD 外れ値除去テスト | ✅ |
| TEST-C1 | `editHsqcWithDept` フィールド検証 | ✅ |
| TEST-C2 | `estimateSNR`/`estimateSNR2D` history 記録 | ✅ |

---

## リスクと対策

| リスク | 対策 | 状態 |
|---|---|---|
| Toolbox 依存 | Campus-Wide License 契約校ターゲット | 受容 |
| Bruker 2D XDIM de-tiling 未実装 | WARN 追加済み。完全 de-tiling は XDIM>1 実データ入手後 | 継続 |
| MATLAB Online 制限 | M7 で対処 (ADR-009) | 先送り |
| JCAMP-DX ベンダー方言差異 | Phase 式で対応: AFFN → 圧縮 → 方言。IUPAC 公式テストデータで早期検証 | M3.12 |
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
| `CHANGELOG.md` | リリース履歴・各バージョンの変更サマリー |
| `docs/algorithm_guide.md` | 全 51 関数のアルゴリズム根拠・テスト検証戦略 |
| `docs/function_reference.md` | 全 51 関数のシグネチャ・オプション一覧 |
| `docs/quickstart.md` | 実行手順・FAQ |
| `docs/dev_history.md` | 実装ログ（未リリースの作業中バージョンのみ） |
| `docs/dev_history_archive.md` | アーカイブ済み開発ログ（リリース済み全バージョン） |
| `docs/adr.md` | 設計決定記録 (ADR-001～027) |
| `docs/nmr_data_spec.md` | `nmrData` 構造体仕様 |
| `docs/batch_validation.md` | バッチ検証結果・カバレッジ行列 |
| `docs/data_inventory.md` | データ在庫・レジストリ管理 |
| `docs/archive/` | 完了済み調査資料 (m4_research 等) |

---

## 参考資料

- [MathWorks FEX#168886](https://jp.mathworks.com/matlabcentral/fileexchange/168886): NMR Data Processing (Hossein Jooya) — Bruker 1D/2D/3D 処理例
- `docs/archive/m4_research.md`: M4 事前調査 (2D/qNMR 設計リサーチ) ※アーカイブ済み
- `docs/parser_investigation.md`: パーサーバグ調査 (BUG-01/02, CAL-01)
