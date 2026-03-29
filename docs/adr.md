# Architecture Decision Records (ADR)

プロジェクトの主要な設計判断を記録する。  
各 ADR は「何を決めたか」「なぜそう決めたか」「却下した代替案」を含む。

---

## ADR-001: 物理軸計算の共通化と非破壊管理 (2026-03-17)

- **状態**: 採用
- **決定**: `nmr.util.calcAxes(nmrData)` を冪等な軸再計算関数として新設
- **詳細**:
  - `params.bf`, `params.sw_hz`, `params.npts`, `params.ref_ppm` から `spec.ppm`, `spec.hz` を毎回再計算
  - `ref_ppm` 変更時はデータ配列 (`spec.data`) をシフトせず、軸ベクトルのみ更新
  - 核種テーブル (`nmr.util.nucleusTable`) はサニティチェック・2D異核推算用途に限定。軸計算自体は `bf` のみで核種非依存
  - 2D の場合は `_f1` 系フィールドも同時計算
- **却下案**: パーサーごとに軸計算を実装 → 重複・バグの温床になるため不採用

---

## ADR-002: Bruker デジタルフィルタのパーサー内完結 (2026-03-17)

- **状態**: 採用（補足 2026-03-24）
- **決定**: GRPDLY 補正は `loadBruker` 内で完結し、クリーンな FID を `raw.fid` に出力
- **詳細**:
  - 当初は周波数領域補正方式（`fft → phase_shift → ifft`）を想定
  - **実装 (M1)**: 時間領域循環シフト (`round(grpdly)` 点分の左回転 + ゼロ埋め) を採用 (`loadBruker.m` L296–313)。小数部は未補正
  - `params.grpdly` は監査用に保持、`proc.grpdly_corrected = true` フラグを追加
  - 共通パイプラインは `info.vendor` を一切参照しない設計を保証
  - 一般原則: パーサーはベンダー固有前処理を全て吸収する
  - **✅ M3.7 P04 評価結果**: `frac = grpdly − round(grpdly)` による残留位相誤差は最大 `Δφ = 2π·|frac|·(N−1)/N ≈ 0.044°`（N=8192, |frac|=0.5 の場合）。スペクトル位相ノイズ底（>1°）を大幅に下回るため、周波数領域補正 `exp(-1i·2π·frac·k/N)` は不要と判断。整数シフトのみの現実装を維持する（`correctGrpdly` / `correctGrpdly2D` にコメント追記済み）
- **却下案**: 共通パイプラインで `info.vendor == 'Bruker'` 分岐 → ベンダー非依存の原則に違反するため不採用

---

## ADR-003: 処理履歴の構造体配列管理 (2026-03-17)

- **状態**: 採用
- **決定**: `proc.history` を構造体配列として追加し、処理パラメータのトレーサビリティを確保
- **詳細**:
  - 各エントリ: `.operation` (char), `.params` (struct), `.timestamp` (char)
  - `spec.data` は常に複素数保持。位相補正は回転適用、`real()` は描画時のみ
  - 自動位相補正: エントロピー最小化 + `fminsearch` (Nelder-Mead) を第一候補
  - 再位相: `raw.fid` が常に保持されているため、FFT → 新位相適用で再計算可能
- **却下案**: 処理パラメータを `spec` 内に散在させる → 履歴追跡不能、再処理困難

---

## ADR-004: ZIP ラッパーは Phase 4 で実装 (2026-03-17)

- **状態**: 採用（実装は M7 まで延期）
- **決定**: `nmr.io.loadFromZip` の仕様を定義し、実装は M7 (Web Deployment) で実施
- **詳細**:
  - `unzip()` で `tempname()` ディレクトリに展開 → ベンダー自動判定 → パーサー呼出
  - ダウンサンプリング用 `spec.data_display` は不採用（YAGNI）
  - Web App Server はサーバーサイドレンダリングのため、1D/2D データサイズは問題にならない
- **却下案**: `spec.data_display` でダウンサンプル版を保持 → 複雑性に見合う効果なし (YAGNI)

---

## ADR-005: 2D 拡張は現行 `_f1` サフィックス規約を維持 (2026-03-17)

- **状態**: 採用
- **決定**: 配列化 (`[F2, F1]`) およびネスト構造 (`params.f2.sw_hz`) は不採用
- **詳細**:
  - F2 パラメータ (`params.sw_hz`) はスカラーのまま維持し、1D コードへの影響ゼロ
  - F1 パラメータ (`params.sw_hz_f1`) は `raw.dim == 2` 時のみ必須
  - App Designer のスカラーバインドとの互換性を優先
  - `validateNmrData` に 2D 時の `_f1` フィールド必須チェックを追加
- **却下案**: 
  - 配列化 `params.sw_hz = [F2, F1]` → 1D コードに影響大。スカラー前提のコードが全て壊れる
  - ネスト `params.f2.sw_hz` → App Designer のプロパティバインドと相性が悪い

### ADR-005 rev.1 是正記録 (2026-03-24)

- **背景**: M4 Phase 1 実装時に `params2` サブ構造体が誤って導入された。これは ADR-005 が明示的に
  却下した「ネスト構造」の変形 (`params2.sw_hz` は実質 `params.f2.sw_hz` と同義) であり、
  NMR ドメイン言語 (F1/F2) との不一致・将来の 3D 拡張時の命名破綻リスクがあった。
- **是正 (M3.8)**: `params2.*` を全廃し、ADR-005 の `_f1` サフィックス規約に統一する。
  - `params2.bf`      → `params.bf_f1`
  - `params2.sw_hz`   → `params.sw_hz_f1`
  - `params2.npts`    → `params.npts_f1`
  - `params2.ni`      → `params.ni_f1`
  - `params2.nucleus` → `params.nucleus_f1`
  - `params2.fnmode`  → `params.fnmode_f1`
  - `params2.ref_ppm` → `params.ref_ppm_f1`
  - `spec.ppm2`       → `spec.ppm_f1`
  - `spec.hz2`        → `spec.hz_f1`
- **変更ファイル**: `loadBruker.m`, `loadVarian.m`, `loadJeol.m`, `doFFT2D.m`,
  `calcAxes.m`, `plotContour2D.m`, `validateNmrData.m`、ならびに対応テスト・ドキュメント群
- **再発防止**: `TestNmrDataConvention.m` (禁止パターン自動検査) を追加。マイルストーン完了
  ゲートに ADR 準拠確認を追加。

---

## ADR-006: FFT スペクトル軸方向の NMR 慣習準拠 (2026-03-20)

- **状態**: 採用
- **決定**: `doFFT` の順変換を `flip(fftshift(fft(fid)))` で実装し、配列先頭 (index 1) = 高 ppm（ダウンフィールド）とする
- **詳細**:
  - NMR の表示慣習: スペクトルは右→左に ppm が増加（高 ppm が左）
  - MATLAB の `fft` は index 1 = DC 成分（0 Hz）のため、そのままでは軸が逆順かつ DC が端に来る
  - `fftshift` で DC を中心に移動 → `flip` で高周波数（高 ppm）を先頭に配置
  - `calcAxes` の `hz = linspace(sw/2, -sw/2, N)` と厳密に整合
  - **iFFT の逆変換**: `ifft(ifftshift(flip(spec)))` — 代数的に `ifft(fft(fid)) = fid` を確認済み
  - ユニットテスト `testIFFT_reconstructsFid` で数値的に AbsTol=1e-9 での確認済み
- **却下案**:
  - `fftshift(fft(fid))` のみ（flip なし）→ 低 ppm が先頭になり `calcAxes` と不整合
  - `ifft(conj(...))` などの代替逆変換 → 符号誤りが生じやすく採用しない

---

## ADR-007: 可視化の品質確認は 2 層テストで行う (2026-03-20)

- **状態**: 採用
- **決定**: 可視化関数の品質確認を「Layer 1: 自動ユニットテスト」+「Layer 2: smoke による目視検品」の 2 層構成で実施する
- **背景**: 可視化は「見た目」を完全に自動化できないが、Figure オブジェクトのプロパティ（軸方向・ラベル・データ整合性）は自動検証可能。不必要な全量目視を排除しつつ最低限の品質を担保する
- **詳細**:
  - **Layer 1 — `TestVisualization.m`** (`matlab.unittest`):
    - `ax.XDir == 'reverse'`（NMR の ppm 軸右→左慣例）
    - `ax.XLabel.String` でラベル・単位文字列を検証
    - `ax.XLim` と `spec.ppm` の範囲整合を数値比較（AbsTol 許容）
    - `findobj(ax, 'Type', 'line').YData` と `real(spec.data)` の一致を検証
    - ピーク注釈の `text` オブジェクト数と `nmrData.peaks` 件数の一致を検証
    - export 後のファイル存在・サイズ > 0 を `dir()` で確認
  - **Layer 2 — `tests/smoke/test_visualization_smoke.m`**:
    - 実データでフルパイプラインを通し、PNG を `result/runs/<timestamp>/` に保存
    - 実行後に人間が 1 回だけ PNG を確認 → OK なら採用。毎回全量目視は不要
- **役割分担**:
  - 自動テストで担う: 構造的正しさ（軸方向、データ整合、ファイル生成）
  - 人間が担う: 見た目の品質（フォント、色、注釈の重なり、実データへの適用感）
- **却下案**:
  - 目視のみ → 毎実行で人的コストが発生し再現性がない
  - 自動テストのみ → 見た目の品質劣化を検知できない
  - ピクセル差分比較 → ゴールデンイメージ管理コストが高く MATLAB 環境差で不安定

---

## ADR-008: 可視化関数のインターフェースは 'Parent' Name-Value で App Designer 互換にする (2026-03-20)

- **状態**: 採用
- **決定**: 全可視化関数 (`plotSpectrum1D`, `plotFid`, `overlaySpectra` 等) は `'Parent'` Name-Value を受け付け、省略時は内部で `figure` を生成して返す
- **詳細**:
  - `'Parent'` 省略時: `fig = figure('Visible', 'on')` を内部生成し、その `axes` に描画。`fig` ハンドルを返す
  - `'Parent'` 指定時: 渡された `axes` (または `UIAxes`) に描画。`figure` ハンドルは返さない（`nargout` で判定）
  - MATLAB 標準の `inputParser` で実装。`'Parent'` のデフォルト値は `[]`
  - M4 App Designer では `plotSpectrum1D(nmrData, 'Parent', app.UIAxes)` で呼ぶだけ。ラッパー不要
- **却下案**:
  - 案 A（Figure を常に内部生成）→ M4 で UIAxes に描画するためのラッパーが別途必要になり、コード重複が生じる
  - `Parent` を第2位置引数にする → MATLAB の慣習（Name-Value）と合わない

---

## ADR-009: 可視化は Desktop MATLAB 先行、MATLAB Online 対応は将来タスクに先送り (2026-03-20)

- **状態**: 採用（Online 対応は将来）
- **決定**: M3〜M4 は Desktop MATLAB (R2024b+) のみを対象とする。MATLAB Online 対応は M7 (Web Deployment) で組み込む
- **背景**:
  - MATLAB Online では `figure` の `KeyPressFcn` / `WindowButtonDownFcn` 等のインタラクティブ callback が制限または動作が異なる
  - Web App Server (M5) はサーバーサイドレンダリングのため figure callback は使用不可
  - 制約を先に考慮した設計より、Desktop で動くものを先に完成させ、判明した制約に対処する方が開発効率が高い
- **将来対応 (M7 時に検討)**:
  - インタラクティブ位相調整は App Designer の `Slider` に完全移譲（callback 不要）
  - headless 動作の確認: `figure('Visible','off')` + `print` による PNG 出力が Online/Web App Server で動作するか検証
  - MATLAB Online 固有の制限一覧を `docs/adr.md` に追記
- **却下案**:
  - Online 制約を M3 から考慮した設計 → 複雑性が増し、Desktop での開発速度が落ちる

---

## ADR-010: Figure の表示・非表示は呼び出し元が 'Visible' Name-Value で制御する (2026-03-20)

- **状態**: 採用
- **決定**: 可視化関数は `'Visible'` Name-Value を受け付け、デフォルト `'on'`。headless 化は呼び出し元（smoke テスト等）が `'Visible', 'off'` を渡す
- **詳細**:
  - 通常使用: `fig = nmr.visualization.plotSpectrum1D(nmrData);` → 画面に表示
  - smoke テスト: `fig = nmr.visualization.plotSpectrum1D(nmrData, 'Visible', 'off');` → 非表示で PNG 保存
  - `'Parent'` が指定された場合（App Designer UIAxes）は `'Visible'` は無視（UIAxes を持つ Figure の表示状態は App が管理）
  - `inputParser` で `'Visible'` を `{'on','off'}` バリデーション付きで実装
- **却下案**:
  - デフォルト `'off'` → Desktop でデバッグするたびに `'Visible','on'` を明示要する。直感に反する
  - 関数内で自動判定（headless 環境検知）→ 環境依存の挙動が生じ、テストの再現性が低下

---

## ADR-011: プロジェクトの位置づけと段階的拡張戦略 (2026-03-23, rev.2)

- **状態**: 採用 (rev.1: 「読み込みインフラ特化」→「共通機器室向けオールインワン NMR ツール」に改定。rev.2: L1/L2 範囲・検証数・`.quant` 層を実態に合わせて更新)
- **決定**: 本プロジェクトは**共通機器室向けオールインワン NMR ツール**として位置づける。「測定データから見やすいスペクトルまで」を 1 ツールで完結させることを最大の価値とし、L1→L2→L3 の段階的拡張で研究者の成長に伴走する
- **背景 (rev.0 からの変更理由)**:
  - rev.0 では「読み込みインフラに特化、高度な解析は外部に委ねる」としたが、M2 で FFT・位相・ベースライン・ピーク検出・SNR 推定、M3 で可視化・エクスポートを実装済みであり、実態と乖離していた
  - nmrglue 等の Python ライブラリはプログラマ向けの低レベル API であり、NMR 初学者には敷居が高い。「Python/R/MATLAB のどれを使うか」で迷う段階の利用者が nmrglue に引き込まれ、無駄に時間を費やすリスクがある
  - 共通機器室の利用者層（学部生〜博士課程）は経験値に幅がある。全機能を内蔵しつつ「使うかどうかは利用者に委ねる」設計が適切
- **段階的拡張モデル (L1/L2/L3)**:

  | 層 | 対象 | 機能群 | 状態 |
  |---|---|---|---|
  | **L1: 基盤** | 学部生・共通機器室利用者 | マルチベンダー読み込み → FFT → 位相 → ベースライン → きれいなスペクトル出力 | **✅ 実装済 (M0–M3.6)** |
  | **L2: 実務** | 修士・卒研レベル | 2D 表示 (HSQC/COSY/HMBC)、qNMR 積分・定量、レポート生成 | **✅ 済 (M4)** |
  | **L3: 研究** | 博士・研究者 | 多変量解析 (PCA/PLS-DA)、緩和フィッティング ($T_1$/$T_2$)、ML 前処理パイプライン、DOSY | **将来拡張 (M5)** |

- **詳細**:
  - **L1 (済)**: パース → FFT → 位相補正 → ベースライン補正 → ピーク検出 → 可視化・エクスポート
  - **L2 (済)**: 2D NMR パース・等高線プロット ✅、スペクトル積分・内部標準校正 (qNMR) ✅、出版品質エクスポート・インタラクティブ位相調整 ✅
  - **L3 (将来)**: `nmrData` → `table`/`timetable` 変換で Classification Learner / Deep Learning Toolbox に直接接続。MATLAB の Statistics and ML Toolbox / Optimization Toolbox / Deep Learning Toolbox との親和性を活かす。L3 機能は初期実装しないが、`nmrData` 構造体の拡張性で受け入れを保証する
  - **`nmrData` の戦略的資産性**: 全ベンダーで `spec.ppm` + `spec.data` が同一形式に正規化済み。`proc.history` で前処理再現性を保証。`[spec.data]` で行列化するだけで ML 特徴量行列になる。この正規化済みデータは nmrglue 等にない決定的優位性
  - **差別化の核**: (1) 異常データ耐性 (silent failure = 0) (2) マルチベンダー・マルチバージョン検証 (354+ pass, 551 エントリ) (3) 経験値に依存しない操作性 (4) MATLAB エコシステムとの直接接続
- **`nmrData` 拡張ポイント**:
  - `.quant` サブ構造体 (積分値・濃度・内部標準情報) — **✅ M4 Phase 3 で L2 として実装済み**
  - `.ml` サブ構造体 (特徴量行列・ラベル・前処理パラメータ) — L3 で実装予定
  - `.relax` サブ構造体 ($T_1$/$T_2$フィッティング結果) — L3 で実装予定
  - いずれも L1 コードに影響しない追加フィールドとして設計する
- **却下案**:
  - rev.0「読み込みインフラ特化」を維持 → M2/M3 の実態と乖離。将来の拡張余地を設計段階で切り捨てるリスク
  - MestReNova/TopSpin と直接競合する全機能路線 → 開発リソースに見合わない。段階的拡張 (L1→L2→L3) で差別化を維持
  - Python (nmrglue) エコシステムと統合 → ターゲットが Campus-Wide License の MATLAB ユーザーであり、エコシステムが異なる。nmrglue は L1 相当の正規化機能すら不足

---

## ADR-012: 位相補正 ph1 の pivot 規約 (2026-03-24)

- **状態**: 採用
- **決定**: `correctPhase` の ph1 pivot デフォルトを `0.5`（スペクトル中心）とし、TopSpin / MestReNova の標準規約に揃える
- **背景**:
  - M2 初期実装では pivot = 0（スペクトル左端、高 ppm 端）をデフォルトとしていた
  - この場合の位相式: `phi(n) = (ph0 + ph1 * n/N) * π/180`
  - TopSpin / MestReNova はスペクトル中心を pivot とするため、本実装の ph1 値と直接比較できなかった
  - M4.5 Publication Reproduction で商用ソフトの結果と照合するために、標準規約への統一が必要
- **詳細**:
  - **位相式** (pivot = 0.5): `phi(n) = (ph0 + ph1 * (n/N - 0.5)) * π/180`
  - pivot 点 (n = N/2) での位相 = ph0 のみ。ph1 はスペクトル全幅に対する 1 次位相変質量 (degrees)
  - `correctPhase.m`: `addParameter(p, 'pivot', 0.5, ...)` に変更
  - `autoPhase.m`: コスト関数内の位相式および `correctPhase` 呼び出しで pivot=0.5 を使用
  - `proc.ph0` / `proc.ph1` は累積加算。pivot 情報は `proc.history` の `params.pivot` に記録
  - 既存テストは全て行動ベース（負信号削減・振幅保存・フラグ設定）のため、テスト期待値の変更は不要
- **影響範囲**:
  - `autoPhase` の出力 ph1 値が変化する（同一データで pivot=0 の場合と異なる数値になる）
  - `proc.history` の `params.pivot` が 0 → 0.5 に変わる
  - スペクトルの外見（位相補正結果）は同一。ph0/ph1 の「数値の意味」のみが変わる
- **却下案**:
  - pivot = 0 を維持 → TopSpin/MestReNova との直接比較ができず、M4.5 再現検証での照合が困難
  - pivot をピーク位置に動的設定 → 実装が複雑化し、異なるデータ間で ph1 値の比較ができなくなる

---

## ADR-013: M4.7 Phase B — スペクトル品質メトリクスの `proc` サブ構造体拡張 (2026-03-25)

- **状態**: 採用
- **決定**: M4.7 Phase B でスペクトル品質を定量化するため、`proc` に以下の 3 サブ構造体を追加し、
  `doFFT` の `firstPointCorr` デフォルトを `true` に変更する。
  フィールド追加は ADR-003 (処理履歴管理) および ADR-011 (L2 実装方針) の延長線上にあり、
  既存フィールドには一切触れない。

### B-1: `proc.phase_quality` — 位相補正品質

| フィールド | 型 | 説明 |
|---|---|---|
| `.negative_fraction` | double | `sum(real(spec) < 0) / N`。理想 < 0.05 |
| `.negative_integral_ratio` | double | `\|integral(negative)\| / integral(\|all\|)`。理想 < 0.02 |
| `.largest_negative_peak` | double | 最大負ピーク振幅 / 最大正ピーク振幅。理想 < 0.1 |

- `autoPhase` が `correctPhase` 後に自動付与する
- `nmrData.proc.isPhased == true` のときのみ有効
- **科学的根拠**: 正しく位相補正された吸収モードスペクトルは全ピークが正。
  負信号はノイズ由来のみで全体の数%以下。位相誤りがあると広い負ローブが出現する。

### B-2: `proc.baseline_quality` — ベースライン補正品質

| フィールド | 型 | 説明 |
|---|---|---|
| `.residual_mean` | double | ベースライン領域の平均値。理想 ≈ 0 |
| `.residual_std` | double | ベースライン領域の標準偏差。ノイズσと一致すべき |
| `.offset_ratio` | double | `\|residual_mean\| / noise_sigma`。≥ 1.0 で有意なオフセット残留 |

- `correctBaseline` が補正後に自動記録する
- **科学的根拠**: ICH Q2(R2) — 定量分析の精度はベースラインの平坦性に直接依存。
  `offset_ratio ≥ 1.0` は系統的バイアスの存在を示す。

### B-3: `proc.snr_noise_region` — SNR 推定に使用したノイズ領域記録

| フィールド | 型 | 説明 |
|---|---|---|
| `.ppm_min` | double | ノイズ領域の低端 (ppm) |
| `.ppm_max` | double | ノイズ領域の高端 (ppm) |
| `.n_points` | int | ノイズ推定に使用した点数 |

- `estimateSNR` が付与する (`proc.snr` と同時)
- **科学的根拠**: ASTM E386-90 — SNR 定義はノイズ測定領域に依存。
  再現性確保のためにノイズ領域を記録する。

### B-4: `doFFT` / `doFFT2D` の `firstPointCorr` デフォルト変更

- **決定**: `firstPointCorr` のデフォルトを `false` → `true` に変更する
- **科学的根拠**: Hore (1983), Ernst et al. "Principles of NMR in One and Two Dimensions" —
  FID 第 1 点は DSP サンプリング特性により真の振幅の約 2 倍になることが多い。
  未補正のまま FFT すると直流オフセット (DC バンプ) がスペクトルに現れる。
  MestReNova / TopSpin ともにデフォルト有効であり、標準規約への統一が適切。
- **影響範囲**:
  - 既存の `runReproduction` 10/10 PASS に影響しうる → Phase B 実装時に評価し、
    許容値調整が必要な場合はその時点で対応する (PLAN.md 方針 D-2)
  - `firstPointCorr=false` を明示指定しているテスト・スモークは引き続き動作する

### 命名規約の整合確認

- `proc.phase_quality`, `proc.baseline_quality`, `proc.snr_noise_region`:
  いずれも既存の `proc.*` フィールド群 (`.isFT`, `.isPhased`, `.ph0`, `.snr`, `.history` 等) と
  名前衝突なし。`TestNmrDataConvention.m` の禁止パターンチェックで自動検出可能
- 本 ADR で定義するフィールドを `docs/nmr_data_spec.md` に追記することを実装時の条件とする

### 却下案

- **`spec` サブ構造体に品質メトリクスを置く** → `spec` はスペクトルデータ本体の保管場所 (ADR-003)。
  処理結果の評価値は `proc` が適切
- **独立した `quality` トップレベル構造体を作る** → 構造体が増えると補完・バインドが煩雑になる。
  既存の `proc` に格納することでパイプライン「出力」の一部として自然に扱える
- **品質メトリクスを `proc.history` のエントリに埋め込む** → フィールドキーが可変長になり、
  `nmrData.proc.phase_quality.negative_fraction` のような直接アクセスができなくなる

---

## ADR-014: D-3 Phase 1 — qNMR 実験条件パラメータの `params` 拡張 (2026-03-26)

- **状態**: 採用
- **決定**: `validateQuant` がパルス角・デカップリング検証に使用する実験条件パラメータを
  `params` サブ構造体に追加する。フィールドは取得可能なベンダーのみ格納し、
  JEOL など取得不可能なケースはフィールドを作成しない（未定義 = `unchecked` 扱い）。

### 追加フィールド一覧

| フィールド | 型 | 単位 | 格納ベンダー | 説明 |
|---|---|---|---|---|
| `params.d1` | double | s | Bruker, Varian | 繰り返し待ち時間 (recycle delay) |
| `params.pw` | double | µs | Bruker, Varian | 励起パルス幅 (F2 チャネル) |
| `params.flip_angle` | double | ° | Varian のみ | 実測フリップ角 = `pw/pw90 × 90`。pw90 未取得時は格納しない |

### ベンダー別取得元

| フィールド | Bruker | Varian | JEOL |
|---|---|---|---|
| `params.d1` | `acqus` の `D[1]` = `orig_header.D(2)` | `procpar` の `d1` | **なし（格納しない）** |
| `params.pw` | `acqus` の `P[1]` = `orig_header.P(2)` (µs) | `procpar` の `pw` (µs) | **なし（格納しない）** |
| `params.flip_angle` | 格納しない（pw90 校正値が acqus にない） | `pw / pw90 * 90` (pw90 存在時のみ) | **なし（格納しない）** |

### `validateQuant` の新チェック

1. **パルス角検証**: `params.flip_angle` が存在すれば 85–95° 範囲外で WARN (Varian)
2. **Bruker パルス幅 heuristic**: `params.pw` が存在すれば 5–30 µs の合理範囲外で WARN
3. **NOE/デカップリング警告**: `info.experiment` (PULPROG/seqfil) が 13C 実験かつ
   `dept`, `jmod`, `bilevel` 等の NOE 非一様系列を含む場合は注意 WARN

### 命名規約の整合確認

- `params.d1`, `params.pw`, `params.flip_angle`: 既存フィールド (`bf`, `sw_hz`, `npts`, `nucleus`,
  `ref_ppm`, `grpdly`, `at`, `solvent`, `temp`) と名前衝突なし
- `TestNmrDataConvention.m` の禁止パターンチェックに抵触しないことを実装後に確認する
- 本 ADR で定義するフィールドを `docs/nmr_data_spec.md` に追記することを実装時の条件とする

### 却下案

- **`params.d1` に NaN を格納してフィールドを常時作成する** → フィールドが空であることと
  「明示的に取得されなかった」ことが区別できない。isfield がベンダー判定の代替になるのを防ぐ
- **`info.orig_header` 経由のみで全チェックを実装する** → `validateQuant` がベンダー内部構造を
  知る必要があり、関心分離に反する。パーサーが責任を持って格納するのが正しい設計
- **Bruker にも `flip_angle` を計算する** → Bruker acqus には `P[1]` (µs) のみで
  pw90 校正値が標準格納されないため精確な角度計算が不可。heuristic チェックに留める

---

## ADR-015: D-3 Phase 2 — 繰り返し積分 RSD + 温度チェック (2026-03-26)

- **状態**: 採用
- **決定**: `validateQuant` に `'Integrals'` (繰り返し積分行列) と `'temp'` (測定温度) の
  Name-Value オプションを追加する。繰り返し積分の RSD チェックと温度の合理範囲チェックを
  既存の信号機ロジック (safe/warning/critical/unchecked) に統合する。

### 追加 Name-Value オプション

| パラメータ | 型 | 説明 |
|---|---|---|
| `'Integrals'` | [n×M double] | n 回測定 × M 領域の積分値行列。n >= 2 必要 |
| `'temp'` | double (K) | 測定温度。未指定時は `nmrData.params.temp` から自動取得 |

### RSD チェック基準

| 条件 | ステータス | 説明 |
|---|---|---|
| `Integrals` 未指定、または n < 2 | unchecked | 繰り返し測定なし: チェック不可 |
| max RSD < 1% | safe | 全領域で再現性 [OK] |
| 1% ≤ max RSD < 5% | warning | 再現性要注意 [WARNING] |
| max RSD ≥ 5% | critical | 再現性不足 [CRITICAL] |

- RSD (%) = `std(integrals(:,j)) / mean(integrals(:,j)) * 100` (列 j ごとに計算)
- 最大 RSD を総合 RSD として判定する

### 温度チェック基準 (IUPAC 勧告 NMR 温度範囲参考)

| 条件 | ステータス | 説明 |
|---|---|---|
| 200 ≤ temp ≤ 360 K | safe | 実用測定温度範囲 [OK] |
| 範囲外 | warning | 温度異常の可能性 [WARNING] |
| 取得不可 | unchecked | ステータスに影響しない |

### 追加出力フィールド

| フィールド | 型 | 説明 |
|---|---|---|
| `quant.validation.integrals_rsd` | [1×M double] または `[]` | 各領域 RSD (%)。未計算時は `[]` |
| `quant.validation.temp` | double | 使用した温度 (K)。取得不可なら `NaN` |

### 自動取得ロジック

- `temp`: 引数 `'temp'` 未指定時 → `nmrData.params.temp` を参照。不在なら `NaN`
- `Integrals`: 自動取得なし。呼び出し元で n 回分の積分値を渡す設計

### 命名規約の整合確認

- `quant.validation.integrals_rsd`, `quant.validation.temp`:
  既存の `d1`, `t1max`, `snr`, `flip_angle`, `pw` と名前衝突なし
- `integrals_rsd` の命名: `_rsd` サフィックスで「RSD 値そのもの」と分かる。
  `integrals_rsd_status` は別途残さない（総合 status に統合されるため）

### 却下案

- **積分行列を `nmrData.quant.regions` に自動集約する** → `integrate` の責務を超える。
  呼び出し元が n 回分のワークフローを管理するべき設計
- **RSD を `integrate` 関数内で計算する** → 単一スペクトルの積分と複数測定の統計は別関心。
  `validateQuant` に集約するほうが qNMR 検証の一元管理になる
- **温度閾値を 273–313 K (0–40°C) に限定する** → 変性研究・低温実験 (200 K) を排除するため
  200–360 K (–73°C〜+87°C) の広めの範囲を採用する

---

## ADR-016: M5 nmr.ml パッケージ — toTable インターフェース設計 (2026-03-26)

- **状態**: 採用
- **決定**: `nmr.ml.toTable` を `nmrData` 配列 → MATLAB `table` 変換の標準インターフェースとして定義する。
  各スペクトルは共通 ppm グリッドに補間され、1 行 = 1 サンプルの数値列として格納する。
  MATLAB Classification Learner / Statistics and ML Toolbox に直接接続可能な形式を優先する。

### 設計決定事項

#### 1. 出力形式: 個別数値列 (`f0001`...`fN`) + メタデータ列

- 特徴量 f0001〜fN は個別の `double` 列として格納する
- **却下案**: 単一 `Features` 列 (N×M 行列) → Classification Learner / `fitcsvm` 等は
  ネスト行列列を直接読めない。テーブルから行列を手作業で抽出する煩雑さを排除するために不採用
- **却下案**: `double array` のみ返す → メタデータ (Vendor/Nucleus/Source) を失う。
  再現性・フィルタリングのためにメタデータは table に同梱するべき

#### 2. 列命名: `f%04d` 形式 + `VariableDescriptions` に ppm 値を記録

- 列名: `f0001`, `f0002`, ..., `f1024` (NPts≤9999 の場合 4 桁)。有効な MATLAB 識別子
- `T.Properties.VariableDescriptions{k} = 'ppm=X.XXXX'` で ppm 値にアクセス可能
- **却下案**: `ppm_0.00` 形式の列名 → MATLAB 変数名は `.` を含めないため不採用
- **却下案**: `ppm_pos1`, `ppm_neg2` のような説明的命名 → NPts が大きいと冗長。
  `VariableDescriptions` による付帯情報が十分

#### 3. ppm グリッド方向: 降順 (ppm_max → ppm_min)、ADR-006 に準拠

- 特徴量 f0001 = 最高 ppm 点、fN = 最低 ppm 点
- `spec.ppm` と同じ降順を維持することで `interp1` に余計な変換不要
- `UserData.ppm_grid` に降順グリッドを保存することで、特徴量を ppm にマップバック可能

#### 4. nmrData 不変性: `toTable` は nmrData を変更しない純粋変換関数

- `.ml` サブ構造体 (特徴量行列・前処理パラメータ) は `buildFeatureMatrix` (M5 Phase 2) で設定
- `toTable` は読み取り専用。ADR-003 (処理履歴) への書き込みも行わない

#### 5. 2D 入力: v1 では `error` で停止

- 2D スペクトルは F2 × F1 の行列であり、単純な ppm グリッド補間が適用できない
- 「2D 入力の場合は F2 の 1 スライスを抽出してから呼ぶ」という明確なエラーメッセージで対処
- **却下案**: 最初の t1 インクリメントを自動選択 → 暗黙の次元選択がバグの温床になる

#### 6. ppm 範囲自動検出: 全入力の共通範囲 (交差) を計算

- `PpmRange` 未指定時: `[max(min(ppm_k)), min(max(ppm_k))]` で交差を計算
- 重複なし (異核種混在等) → `error` で停止し、`'PpmRange'` の明示指定を促す

### インターフェース仕様

```matlab
T = nmr.ml.toTable(nmrDataArray)
T = nmr.ml.toTable(nmrDataArray, 'PpmRange', [0 10], 'NPts', 512, ...)
```

| Name-Value | 型 | デフォルト | 説明 |
|---|---|---|---|
| `'PpmRange'` | [1×2 double] | [] (自動) | [ppm_lo, ppm_hi]。自動: 全入力の交差範囲 |
| `'NPts'` | integer ≥ 2 | 1024 | 出力グリッド点数 |
| `'UseReal'` | logical | true | true: 実部。false: 絶対値 |
| `'Normalize'` | char | 'none' | 'none'｜'max'｜'area' |
| `'IncludeMeta'` | logical | true | Vendor/Nucleus/Source 列を追加 |

### 出力 table の構成

| 列 | 型 | 条件 | 説明 |
|---|---|---|---|
| `f0001`...`fN` | double | 常時 | 補間済みスペクトル強度 |
| `Vendor` | categorical | IncludeMeta=true | `info.vendor` |
| `Nucleus` | categorical | IncludeMeta=true | `params.nucleus` |
| `Source` | string | IncludeMeta=true | `info.source_path` |
| `T.Properties.UserData.ppm_grid` | double vector | 常時 | 降順 ppm グリッド (length=NPts) |
| `T.Properties.UserData.ppm_range` | [1×2 double] | 常時 | [ppm_lo, ppm_hi] |

### 命名規約の整合確認

- `nmr.ml` パッケージ: `src/+nmr/+ml/` に配置。`nmr.ml.toTable()` として呼び出す
- `.ml` サブ構造体: ADR-011 rev.2 で「L3 で実装予定」と宣言済み。`toTable` は nmrData に書かないため衝突なし
- `TestNmrDataConvention.m` の禁止パターンには抵触しない (nmrData 変更なし)

---

## ADR-017: nmr.ml.buildFeatureMatrix — ビニング・PQN 正規化インターフェース設計 (2026-03-26)

- **状態**: 採用
- **決定**: `nmr.ml.buildFeatureMatrix` を ppm ユニフォームビニング + Probabilistic Quotient
  Normalization (PQN) による NMR メタボロミクス向け特徴量行列生成の標準インターフェースとして定義する。
  `toTable` (補間・高密度) と相補的な低次元・ノイズ頑健な表現を提供する。

### toTable との差別化

| 観点 | `toTable` | `buildFeatureMatrix` |
|---|---|---|
| リサンプリング | 線形補間 | ユニフォームビニング (sum/mean/max) |
| 次元数 | 高密度 (1024 点等) | 低次元 (0.005 ppm ビン ≈ 数百〜数千) |
| 正規化 | なし・max・area | PQN・TSA・max・none |
| 主用途 | Classification Learner | PCA/PLS-DA 等の多変量解析 |
| 列プレフィックス | `f%04d` | `b%04d` |

### 設計決定事項

#### 1. デフォルト正規化: PQN (Probabilistic Quotient Normalization)

- 参照文献: Dieterle et al. (2006) Anal. Chem. 78:4281–4290
- アルゴリズム:
  1. 参照スペクトル = 全サンプルの列ごと中央値 (median spectrum)
  2. 各サンプルで `ref > 0.05×max(ref)` の bins の quotient `sample/ref` を計算
  3. quotient の中央値 `f` でサンプルを割り算
- **採用理由**: TSA より外れ値に頑健。NMR メタボロミクスのデファクトスタンダード
- **却下案**: TSA (total spectral area) → 単一の大きなシグナルに歪められる
- **単一サンプル時**: 参照 = 自サンプル → 変化なし (factor=1 と等価、恒等変換)

#### 2. ビン方向: 降順 ppm (ADR-006 準拠)

- `b0001` = 最高 ppm ビン、`bN` = 最低 ppm ビン
- `UserData.bin_centers` / `bin_edges` も降順で格納
- 内部計算は MATLAB `discretize` のため昇順エッジを使用し、最後に `fliplr` で反転

#### 3. 列命名: `b%04d` (toTable の `f%04d` と明確に区別)

- 同一テーブルに `toTable` 出力と `buildFeatureMatrix` 出力を結合する場合の列名衝突を防止
- `VariableDescriptions` に `'ppm=X.XXXX'` (ビン中心 ppm) を格納

#### 4. ExcludeRegions の適用タイミング: 正規化の前

- 水ピーク (4.5–5.0 ppm)・基準化合物ピーク等を除外した後に正規化を行うことが正しい NMR 慣行
- 除外ビンはゼロ埋めし、PQN の quotient 計算では参照が閾値以上のビンのみ使用するため自動的に除外される

#### 5. nmrData 不変性: `buildFeatureMatrix` は nmrData を変更しない

- ADR-016 (toTable) の不変性方針を継承
- `.ml` サブ構造体への書き込みは行わない (パイプライン関数として分離)

#### 6. PQN の実装上の注意

- `accumarray` + `@sum/mean/max` でビニング
- 空ビン (スペクトル点がないビン) はデフォルト値 0 を使用
- quotient 計算で `inf/NaN/≤0` の値は `median` の計算から除外

### インターフェース仕様

```matlab
T = nmr.ml.buildFeatureMatrix(nmrDataArray)
T = nmr.ml.buildFeatureMatrix(nmrDataArray, 'BinWidth', 0.01, 'Normalize', 'pqn', ...)
```

| Name-Value | 型 | デフォルト | 説明 |
|---|---|---|---|
| `'PpmRange'` | [1×2 double] | [] (自動) | [ppm_lo, ppm_hi]。自動: 全入力の交差範囲 |
| `'BinWidth'` | double > 0 | 0.005 | ビン幅 (ppm) |
| `'BinMethod'` | char | 'sum' | 'sum'｜'mean'｜'max' |
| `'Normalize'` | char | 'pqn' | 'pqn'｜'tsa'｜'max'｜'none' |
| `'UseReal'` | logical | true | true: 実部。false: 絶対値 |
| `'ExcludeRegions'` | N×2 double | [] | 除外 ppm 範囲リスト (各行: [lo hi]) |
| `'IncludeMeta'` | logical | true | Vendor/Nucleus/Source 列を追加 |

### 出力 table の構成

| 列 | 型 | 条件 | 説明 |
|---|---|---|---|
| `b0001`...`bN` | double | 常時 | ビニング済みスペクトル強度 (降順 ppm 順) |
| `Vendor` | categorical | IncludeMeta=true | `info.vendor` |
| `Nucleus` | categorical | IncludeMeta=true | `params.nucleus` |
| `Source` | string | IncludeMeta=true | `info.source_path` |
| `T.Properties.UserData.bin_centers` | double vector | 常時 | 降順ビン中心 ppm (length=nBins) |
| `T.Properties.UserData.bin_edges` | double vector | 常時 | 降順ビン端 ppm (length=nBins+1) |
| `T.Properties.UserData.ppm_range` | [1×2 double] | 常時 | [ppm_lo, ppm_hi] |
| `T.Properties.UserData.bin_width` | double | 常時 | 実際のビン幅 (ppm) |
| `T.Properties.UserData.normalize` | char | 常時 | 使用した正規化方法 |

---

## ADR-018: nmr.ml.runPCA / runPLSDA — 多変量解析インターフェース設計 (2026-03-26)

- **状態**: 採用
- **決定**: `nmr.ml.runPCA` / `nmr.ml.runPLSDA` を NMR メタボロミクス向け多変量解析の標準インターフェースとして定義する。
  Statistics and Machine Learning Toolbox の `pca`・`plsregress` を利用する。
  `buildFeatureMatrix` / `toTable` の出力 table を直接受け取り、解析結果 struct を返す純粋関数とする。

### 設計決定事項

#### 1. 入力: table (特徴量列自動検出)

- `buildFeatureMatrix` 出力 (`b%04d` 列) と `toTable` 出力 (`f%04d` 列) の両方を受け付ける
- 特徴量列の検出は `'^[bf]\d'` 正規表現によるヒューリスティック
- ppm 値は `UserData.bin_centers` → `UserData.ppm_grid` → `VariableDescriptions` の順で取得

#### 2. スケーリング: デフォルト 'center' (平均中心化)

| オプション | 動作 | 用途 |
|---|---|---|
| `'center'` | 平均中心化のみ | NMR 標準。PQN 正規化済みデータに推奨 |
| `'auto'` | 平均中心化 + 単位分散 (autoscale) | 異なる核種・濃度混在時 |
| `'none'` | 前処理なし | `buildFeatureMatrix` で正規化済みの場合の確認用 |
| 注意 | ゼロ分散列は sigma=1 で保護 | 除外領域のゼロビンが含まれる場合|

#### 3. PCA: MATLAB `pca()` に委譲 (ADR-018-PCA)

- `'Centered', false` で呼び出し (手動スケーリング後)
- デフォルト成分数: `min(N-1, nFeatures)` (Economy モード)
- 出力: `.score`, `.coeff`, `.latent`, `.explained`, `.cum_explained`, `.mu`, `.sigma`, `.ppm`

#### 4. PLS-DA: `plsregress()` + ダミー変数展開 (ADR-018-PLSDA)

- ダミー Y: クラスごとの 0/1 列 (N × nClasses)
- クラスラベル: categorical / string / cell of char / numeric を全て受け付け、内部で categorical に統一
- デフォルト成分数: `min(N-1, nFeat, 10)` (オーバーフィット防止の上限 10)
- VIP 計算: Galindo-Prieto 式 (2014)。YS の SS を重みとして X ウェイト W を積分
  `VIP_j = sqrt(p * Σ_a[SS_ya * (w_ja/||w_a||)^2] / Σ_a SS_ya)`, VIP > 1.0 = 重要変数
- 出力: `.XScores`, `.XLoadings`, `.XWeights`, `.YScores`, `.YLoadings`, `.Bpls`, `.VIP`, `.explained`

#### 5. k-fold CV: `cvpartition` による層化抽出 (CVFolds >= 2)

- 各 fold でスケーリング統計をトレーニングセットのみから計算 (データリーク防止)
- 予測: `Y_hat = [1, X_test] * beta`、最大値列 = 予測クラス
- 出力: `.cv.confusion`, `.cv.accuracy`, `.cv.folds`
- CVFolds=0 (デフォルト): CV なし、`.cv` フィールドなし

#### 6. nmrData 不変性: 両関数とも nmrData を変更しない

- ADR-016/017 の不変性方針を継承
- `.ml` サブ構造体への書き込みは呼び出し側の責任

### インターフェース仕様

```matlab
% PCA
result = nmr.ml.runPCA(T)
result = nmr.ml.runPCA(T, 'NumComponents', 3, 'Scale', 'auto')

% PLS-DA
result = nmr.ml.runPLSDA(T, labels)
result = nmr.ml.runPLSDA(T, labels, 'NumComponents', 5, 'Scale', 'auto', 'CVFolds', 5)
```

| 関数 | Name-Value | デフォルト | 説明 |
|---|---|---|---|
| 両関数 | `'Scale'` | `'center'` | `'center'` ｜ `'auto'` ｜ `'none'` |
| 両関数 | `'NumComponents'` | 自動 | 1 以上の整数 |
| `runPLSDA` | `'CVFolds'` | 0 | 0 (CV なし) ｜ k >= 2 |

### 出力 struct の主要フィールド

| フィールド | 関数 | 型 | 説明 |
|---|---|---|---|
| `.score` | PCA | N×nComp | PCA スコア |
| `.coeff` | PCA | nFeat×nComp | ローディング |
| `.latent` | PCA | nComp×1 | 固有値 |
| `.explained` | PCA | nComp×1 | 寄与率 (%) |
| `.cum_explained` | PCA | nComp×1 | 累積寄与率 (%) |
| `.XScores` | PLSDA | N×nComp | X スコア |
| `.XLoadings` | PLSDA | nFeat×nComp | X ローディング |
| `.XWeights` | PLSDA | nFeat×nComp | X ウェイト |
| `.VIP` | PLSDA | nFeat×1 | Variable Importance in Projection |
| `.explained.X` | PLSDA | 1×nComp | X 分散説明率 (%) |
| `.explained.Y` | PLSDA | 1×nComp | Y 分散説明率 (%) |
| `.classes` | PLSDA | categorical vector | ソート済みクラス |
| `.cv.confusion` | PLSDA | nC×nC | 混同行列 (CVFolds>=2 時) |
| `.cv.accuracy` | PLSDA | double | 全体分類精度 (CVFolds>=2 時) |
| 共通 | `.mu`, `.sigma` | 1×nFeat | スケーリングパラメータ (再現性確保) |
| 共通 | `.ppm` | 1×nFeat | ppm グリッド |
| `T.Properties.UserData.use_real` | logical | 常時 | UseReal 設定値 |

---

## ADR-019: nmr.relax パッケージ — T1/T2 緩和フィッティング設計 (2026-03-26)

- **状態**: 採用
- **決定**: T1/T2 緩和フィッティングを `src/+nmr/+relax/` 専用パッケージに配置する。
  Curve Fitting Toolbox の `fittype` + `fit` でカスタムモデルを定義し、
  遅延時間ベクトルと積分強度行列から T1/T2 を推定する。
  結果は `result.fits` 構造体配列に格納し、`nmrData.relax` への書き込みは呼び出し側が担う。

### 設計決定事項

#### 1. 独立パッケージ `+relax` (物理フィッティング vs ML)

- `+ml` は統計的機械学習 (PCA/PLS-DA)、`+relax` は物理モデルへの曲線フィッティング
- `+processing` は汎用前処理。緩和解析はスペクトル処理系とは独立した実験解析
- 将来の DOSY 解析 (`fitDOSY`) も同パッケージに配置予定

#### 2. 対応実験タイプ (3 種)

| 識別子 | 実験 | モデル |
|---|---|---|
| `'T1_IR'` | Inversion Recovery | `M(τ) = M0 * (1 − c * exp(−τ/T1))` |
| `'T1_SR'` | Saturation Recovery | `M(τ) = M0 * (1 − exp(−τ/T1))` |
| `'T2_CPMG'` | CPMG T2 Decay | `M(t) = M0 * exp(−t/T2)` |

- T1_IR: c を自由パラメータ (下限 0.5 / 上限 2.5) とし、不完全反転・部分飽和を吸収する
- T1_SR: 2 パラメータモデル (M0, T1)。完全飽和を仮定
- T2_CPMG: 2 パラメータ単指数モデル。多指数モデル (bi-exp) は将来拡張として Defer

#### 3. 初期値の自動推定

- T1_IR: ゼロ交差点 τ₀ から `T1est = τ₀ / ln(c_start)` で推定
- T1_SR: 最大値の 63% に到達する遅延を T1 初期値とする
- T2_CPMG: 正の強度のみ対数線形回帰 (`polyfit(delays, log(y), 1)`) で T2 初期値を推定

#### 4. 信頼区間: `confint(fo, 0.95)` による 95% CI

- フィットオブジェクト `fo` から直接取得
- 収束失敗時は NaN で埋めた `i_emptyFit` を格納し警告を出す (silent failure 禁止)

#### 5. 複数領域の同時フィット

- `intensities` を M×N 行列 (M 領域 × N 遅延点) として受け取る
- 各領域を独立にフィットし、`result.fits(k)` に格納
- 行列の向きは自動判定 (N が `numel(delays)` と一致する側を N とする)

#### 6. nmrData 不変性 (ADR-016/017/018 と同方針)

- `fitRelaxation` は `nmrData` を受け取らず、純粋関数 (遅延+強度 → 結果)
- `nmrData.relax = result` への書き込みは呼び出し側が行う
- 将来のパイプライン統合 (JEOL Arrayed Data J-03 対応後) で wrapper 関数を追加予定

#### 7. Toolbox 依存

- `fit`, `fittype`, `fitoptions`, `confint`: Curve Fitting Toolbox 必須
- Campus-Wide License ターゲット (ADR-011) のため条件分岐は設けない

### インターフェース仕様

```matlab
result = nmr.relax.fitRelaxation(delays, intensities, experiment)
result = nmr.relax.fitRelaxation(delays, intensities, experiment, Name, Value)
```

| Name-Value | デフォルト | 説明 |
|---|---|---|
| `'MaxIter'` | 1000 | 最大反復回数 |
| `'TolFun'` | 1e-9 | 関数許容差 |
| `'TolX'` | 1e-9 | パラメータ許容差 |
| `'Robust'` | `'off'` | ロバスト重み: `'off'` ｜ `'LAR'` ｜ `'Bisquare'` |

### 出力 result struct の主要フィールド

| フィールド | 型 | 説明 |
|---|---|---|
| `.experiment` | char | 実験タイプ |
| `.delays` | N×1 double | 遅延時間 (s) |
| `.nRegions` | int | フィットした領域数 M |
| `.nPoints` | int | データ点数 N |
| `.model` | char | モデル式文字列 |
| `.fitOptions` | struct | 使用オプション |
| `.timestamp` | char | 実行日時 |
| `.fits(k).T_value` | double | T1 または T2 (s) |
| `.fits(k).T_ci` | 1×2 double | 95% CI |
| `.fits(k).M0` | double | 漸近値 |
| `.fits(k).M0_ci` | 1×2 double | 95% CI |
| `.fits(k).c` | double | 係数 (T1_IR のみ、他は NaN) |
| `.fits(k).c_ci` | 1×2 double | 95% CI (T1_IR のみ、他は [NaN NaN]) |
| `.fits(k).intensities_obs` | 1×N | 観測強度 |
| `.fits(k).intensities_fit` | 1×N | フィット値 |
| `.fits(k).residuals` | 1×N | 残差 |
| `.fits(k).r_squared` | double | R² |
| `.fits(k).rmse` | double | RMSE |
| `.fits(k).converged` | logical | 収束フラグ |

### 却下案

- `+processing` 配置: 処理パイプライン (FFT/位相補正) とは責務が異なる。緩和解析は実験設計依存の物理解析
- 2 パラメータ T1_IR (`M(τ) = M0*(1-2*exp(-τ/T1))`): c = 2 固定は完全反転を前提とし、実際の測定では過剰制約になる。c を自由パラメータとした 3 パラメータモデルを標準とする
- bi-exponential T2: 実用的だが初期値の自動推定が困難。`Defer` とし、将来 `'T2_biexp'` として追加予定

---

## ADR-020: M5 完了 — nmrData.ml / nmrData.relax サブ構造体仕様 (2026-03-26)

- **状態**: 採用
- **決定**: ADR-011 rev.2 の「L3 実装予定」として宣言された `.ml` サブ構造体（特徴量・ラベル・前処理パラメータ）と `.relax` サブ構造体（T1/T2 フィッティング結果）を正式定義し、格納ヘルパー関数 `nmr.ml.attachMl` / `nmr.relax.attachRelax` を実装する。

### 設計決定事項

#### 1. 純粋関数 + 明示的 attach 関数の分離（ADR-016〜019 継承）

ADR-016〜019 の純粋関数群（`toTable`, `buildFeatureMatrix`, `runPCA`, `runPLSDA`, `fitRelaxation`）は nmrData を変更しない。
これらの出力を nmrData に格納する責任を明示的な attach 関数に委ねる。

- `nmrData = nmr.ml.attachMl(nmrData, mlData)` — ML 関連データを `nmrData.ml` に格納・更新
- `nmrData = nmr.relax.attachRelax(nmrData, relaxResult)` — 緩和フィッティング結果を `nmrData.relax` 配列に追加

#### 2. nmrData.relax の設計: struct array（実験タイプ複数対応）

1 つのサンプルで T1_IR と T2_CPMG を両方測定するケースに対応するため、
`nmrData.relax` を struct array として設計する。`attachRelax` は既存の配列末尾に append する。

#### 3. nmrData.ml の設計: 平坦 struct（フィールド直置き）

`.ml` はラベル・特徴量ベクトル・多変量解析スコア等を直置きする。
`attachMl` は渡された mlData の既知フィールドを `nmrData.ml.*` に merge し、
常に `nmrData.ml.timestamp` を現在時刻で更新する。

| フィールド | 型 | 説明 |
|---|---|---|
| `nmrData.ml.label` | categorical (1×1) | グループラベル (char/string も自動変換) |
| `nmrData.ml.features` | struct | 特徴量情報（`row`, `ppm`, `method`, `options`, `timestamp`） |
| `nmrData.ml.pca_score` | double vector (1×nComp) | PCA スコア |
| `nmrData.ml.plsda_score` | double vector (1×nComp) | PLS-DA スコア |
| `nmrData.ml.pred_class` | categorical (1×1) | PLS-DA 予測クラス |
| `nmrData.ml.timestamp` | char | `attachMl` 最終実行日時 |

#### 4. nmrData.relax の各要素は fitRelaxation 出力と同一構造

型変換・コピーは行わず、`fitRelaxation` の出力 struct をそのまま配列要素として格納する。
`attachRelax` は `experiment`, `delays`, `fits` の 3 フィールド存在のみを検証する。

### 命名規約の整合確認

- `nmrData.ml`, `nmrData.relax`: 既存トップレベルフィールド（`raw`, `spec`, `params`, `proc`, `info`, `peaks`, `quant`）と名前衝突なし
- `TestNmrDataConvention.m` の禁止パターンチェックに抵触しない
- 本 ADR で定義するフィールドを `docs/nmr_data_spec.md` に追記済み（実装時条件充足）

### 却下案

- **純粋関数に nmrData 書き込みを追加**: `toTable` 等はアレイ操作（N サンプル対 1 サンプル）のため、どのサンプルに書くかを special-case する必要があり設計が複雑化する。ADR-016〜019 の不変性方針を維持する
- **`nmrData.relax` を struct（単体）にする**: 同一サンプルで T1 + T2 の両実験を保持できない。struct array とすることで実験を累積できる
- **`nmrData.ml` を struct array にする**: ML 関連フィールドは単一サンプルにつき 1 セット（ラベル、スコア等）であるため、平坦 struct が自然

---

## ADR-021: M4.7 Phase E-1 — 反復ベースライン補正 (ALS/SNIP) インターフェース設計 (2026-03-27)

- **状態**: 採用
- **決定**: `correctBaseline` に `'method'` パラメータを追加し、
  ALS (Asymmetric Least Squares Smoothing) と SNIP (Statistics-sensitive Non-linear
  Iterative Peak-clipping) を新規メソッドとして実装する。デフォルト `'poly'` を維持し
  完全な後方互換性を確保する。

### 背景・動機

- 既存の多項式ベースライン補正 (`'poly'`) は、スペクトル端部に均一にベースライン点が
  存在することを前提とする。指数的リップル・広域うねり・溶媒ピーク残留など，形状が複雑な
  ベースライン歪みには対応できない場合がある。
- ALS (Eilers & Boelens 2005, Anal. Chem.) は反復加重最小二乗法で平滑なベースラインを推定。
  明示的なベースライン点の指定なしに頑健な推定が可能。
- SNIP (Ryan et al. 1988, Nucl. Instr. Meth.) は反復ピーク・クリッピングでベースラインを推定。
  NMR ピークが十分に狭い場合（SNIP 反復数 > ピーク半幅）にほぼ完全にピークを除去できる。

### 設計決定事項

#### 1. 拡張方式: `'method'` パラメータを `correctBaseline` に追加

- 新関数を作らず既存関数を拡張することで `proc.history` エントリを統一する
- **却下案**: `correctBaselineALS.m` / `correctBaselineSNIP.m` を別関数として作成 →
  Pipeline 管理・history 統合が煩雑になる。YAGNI に反する

#### 2. `'method'` パラメータ仕様

| 値 | アルゴリズム | 主要パラメータ |
|---|---|---|
| `'poly'` (デフォルト) | 多項式最小二乗 | `degree`, `regions`, `threshold` |
| `'als'` | Asymmetric Least Squares | `lambda`, `p_asym`, `niter` |
| `'snip'` | Statistics-sensitive Non-linear Iterative Peak-clipping | `niter` |

- `'poly'` 以外のメソッドを選択した場合も `degree`, `regions`, `threshold` の入力は
  無視される（既存コードの互換性のため受け付けるが警告を出さない）。
- `regions` は全メソッドで品質評価マスク（ベースライン基準領域）として利用可能。

#### 3. ALS パラメータ設計

| パラメータ | デフォルト | 説明 | 推奨範囲 |
|---|---|---|---|
| `lambda` | 1e6 | スムーズネス. 大きいほど平滑 | 10^3 – 10^8 |
| `p_asym` | 0.01 | 非対称性. 小さいほどベースライン下側を強調 | 0.001 – 0.1 |
| `niter` | 10 (method='als' 時) | 反復回数 | 5 – 20 |

- **科学的根拠**: Eilers & Boelens (2005) — NMR ベースライン向けデフォルトとして
  `lambda=10^5` を推奨。本実装は若干強め (`10^6`) を採用。
- 疎行列 `D = diff(speye(N), 2)` を用いた線形方程式 `(W + λD'D)z = Wy` を MATLAB
  バックスラッシュ演算子で解く。N=1024 でも数十ミリ秒で収束。

#### 4. SNIP パラメータ設計

| パラメータ | デフォルト | 説明 | 推奨範囲 |
|---|---|---|---|
| `niter` | 50 (method='snip' 時) | 反復回数 = 最大窓幅 (points) | 10 – 200 |

- **科学的根拠**: Ryan et al. (1988) — 窓幅を 1 から `niter` まで増加させて反復クリッピング。
  `niter` > ピーク半幅 (points) でピークを完全に除去できる。
  典型的な 1H ピーク (10 points 以下) には niter=50 が十分余裕を持つ。
- エッジ境界: 左端は先頭値、右端は末尾値でパディング（零パディングより安定）

#### 5. `niter` の method-specific デフォルト

- `niter=0` をデフォルト値とし、`computeALS_` / `computeSNIP_` 内部で
  実効値 (`10` / `50`) に自動設定する。これにより inputParser のシグネチャを共通化できる。
- **却下案**: `als_niter`, `snip_niter` の 2 パラメータ → パラメータ名が冗長

#### 6. ベースライン品質評価 (ADR-013 B-2) との統合

- 全メソッドで `proc.baseline_quality` を同様に計算する
- 品質評価用ベースライン点: `regions` 指定時はその領域、未指定時は `threshold` による自動検出。
  この方針は 'poly' / 'als' / 'snip' で共通。
- `proc.history` の `params.method` に選択メソッドを記録する

#### 7. ローカル関数として実装

- `computeALS_(y, lambda, p, niter)` → correctBaseline.m 末尾のローカル関数
- `computeSNIP_(y, niter)` → 同ローカル関数
- 独立ファイルにしない（現時点では内部実装のみ。将来 `nmr.processing.estimateBaseline` として
  公開する場合は別途検討）

### 命名規約の整合確認

- `method`, `lambda`, `p_asym`, `niter`: 既存パラメータ (`degree`, `regions`, `threshold`) と
  名前衝突なし
- `proc.history.params.method`: `proc.history` の `params` サブフィールドへの追加は ADR-003
  準拠 (自由形式 struct)
- `TestNmrDataConvention.m` の禁止パターンには抵触しない (nmrData フィールド構造変化なし)

### 却下案

- **`'als'` / `'snip'` を独立した関数として実装**: history 管理・他のメソッドとの一貫性欠如
- **ALS の D を 1 次差分にする**: 2 次差分 (`diff(speye, 2)`) の方がスムーズネスの制御が
  直感的で NMR ベースライン推定に適している (Eilers & Boelens 原著論文の標準実装)
- **SNIP に log 変換を適用**: 放射線スペクトル (常に正) 向けの拡張。NMR スペクトルは
  位相補正後に負の値が残る場合があり log 変換が適用できないため不採用
- **`niter` の method-specific な Named Value**: `als_niter` / `snip_niter` → パラメータ名が
  冗長。`niter=0` による自動設定で十分

---

## ADR-022: M4.7 Phase E-2 — Lorentzian/Voigt ピークフィッティング設計 (2026-03-27, rev.1)

- **状態**: 採用
- **決定**: `nmr.processing.fitPeaks` を新規実装し、`pickPeaks` で検出されたピーク位置を起点に
  Lorentzian または疑似 Voigt (pseudo-Voigt) プロファイルをフィットする。
  rev.1 では重なりピークの同時フィットと、局所ベースラインの同時推定を追加する。
  Curve Fitting Toolbox の `fittype`/`fit` を使用し、拡張を `fitRelaxation` と
  `T2*` 推定で連携させる。

### 背景・動機

- `pickPeaks` はピーク位置・高さ・幅の近似値を `findpeaks` で取得するが、
  精度はビン分解能に制限され FWHM の不確かさが大きい。
- NMR ピーク形状は原理的にローレンツ関数に従う（均一磁場中の指数緩和 FID → フーリエ変換後）。
  磁場不均一性・化学交換等が重なると Gaussian 成分が加わり Voigt 形状になる。
- 精密な FWHM フィットにより有効横緩和時間 `T2* = 1/(π * FWHM_Hz)` を推定でき、
  `nmr.relax.fitRelaxation('T2_CPMG')` の初期値として活用できる。

### 設計決定事項

#### 1. 配置: `nmr.processing.fitPeaks`

- ピークフィッティングはスペクトル処理パイプラインの一部。`pickPeaks` → `fitPeaks` の
  自然な順序に収まる。
- `+relax` パッケージ (時系列緩和フィッティング) および `+ml` パッケージ (多変量解析) とは
  責務が異なる。
- **却下案**: `+relax` に `fitLineShape` として配置 →
  緩和解析は時系列データ (遅延 × 強度) が入力であり、スペクトル x 軸 (ppm) の曲線フィッティング
  とは異なる処理層

#### 2. モデル設計

| 値 | モデル | 式 | 自由パラメータ |
|---|---|---|---|
| `'lorentzian'` (デフォルト) | 純ローレンツ | `L(x) = A*(γ/2)²/((x-x₀)²+(γ/2)²)` | A, x₀, γ |
| `'voigt'` | 疑似 Voigt | `PV(x) = A*[η*L_norm(x)+(1-η)*G_norm(x)]` | A, x₀, γ, η |

- **疑似 Voigt**: 真の Voigt (数値畳み込み) の代わりに Thompson et al. (1987) 近似を使用。
  `G_norm(x) = exp(-4·ln(2)·(x-x₀)²/γ²)`, `L_norm(x) = (γ/2)²/((x-x₀)²+(γ/2)²)`。
  L_norm(x₀) = G_norm(x₀) = 1。γ は L/G 共通 FWHM。η ∈ [0, 1]: Lorentzian 割合
- **T2* の計算**: `T2* = 1/(π·fwhm_hz)` — ローレンツ FID との変換式
  (Friebolin (2010), "Basic One- and Two-Dimensional NMR Spectroscopy")。
  Voigt でも同式を近似として使用し、均一広がり成分を表す。

#### 3. 出力フィールド (nmrData.peaks.fit_*)

| フィールド | 型 | 説明 |
|---|---|---|
| `fit_model` | char | `'lorentzian'` または `'voigt'` |
| `fit_center` | Kx1 double | フィット済み中心 (ppm) |
| `fit_height` | Kx1 double | フィット済み振幅 |
| `fit_fwhm_ppm` | Kx1 double | フィット済み FWHM (ppm) |
| `fit_fwhm_hz` | Kx1 double | フィット済み FWHM (Hz) = `fit_fwhm_ppm * bf` |
| `fit_t2star` | Kx1 double | 推定 T2* (s) = `1/(π·fit_fwhm_hz)` |
| `fit_r2` | Kx1 double | 決定係数 R² per ピーク |
| `fit_area` | Kx1 double | 解析的ピーク面積 (ppm 単位) |
| `fit_eta` | Kx1 double | Voigt 混合比 η (voigt のみ) |
| `fit_residuals` | Kx1 cell | 残差ベクトル per ピーク |
| `fit_group` | Kx1 double | 同時フィットに用いたピーク群 ID |
| `fit_baseline_offset` | Kx1 double | 局所ベースライン定数項 |
| `fit_baseline_slope` | Kx1 double | 局所ベースライン線形傾き |

- `fit_area` の定義: Lorentzian `= A·π·γ/2`、Voigt `= A·γ/2·(η·π + (1-η)·√(π/ln(2)))`
  (**解析式**: 区間 [-∞, +∞] の定積分)

#### 4. フィット窓と重なり群: 動的 half-width per ピーク

- デフォルト: `halfWin = max(5 * peak.width, 0.05)` — 検出幅の 5 倍、最小 0.05 ppm
- 明示指定: `'fitRange'` Name-Value で ppm half-width を固定値で指定可能
- 5 点未満の場合は window を 20× に拡大し再試行。それでも不足なら warn して pickPeaks 結果を流用
- rev.1: `fitMode='auto'` では各ピークの half-width 窓が重なった場合、それらを 1 グループに統合して同時フィットする
- rev.1: `fitMode='individual'` を指定すると従来通りピークごとに独立フィットする

#### 5. 局所ベースライン同時推定

- `baselineModel='none'|'constant'|'linear'` を追加し、ラインシェイプ係数と同時に局所ベースラインを推定する
- デフォルトは `linear`。混み合ったスペクトルや補正残差がわずかに残る窓でも FWHM の偏りを抑える
- 出力は `fit_baseline_offset`, `fit_baseline_slope` に保存し、同一グループ内の全ピークに共有値として格納する

#### 6. 事前条件

1. `proc.isFT = true` (doFFT 済み)
2. `isfield(nmrData, 'peaks') && ~isempty(nmrData.peaks.ppm)` (pickPeaks 実行済み)

- 条件不満足時は `error('nmr:processing:fitPeaks:notFT')` /
  `error('nmr:processing:fitPeaks:noPeaks')` で停止

#### 7. ソート: x-data は昇順でフィットに渡す

- `spec.ppm` は降順 (ADR-006) だが、Curve Fitting Toolbox の `fit` は昇順を期待する。
  `[ppm_s, si] = sort(ppm_win)` で昇順にしてから `fit` を呼ぶ。

#### 8. Toolbox 依存

- `fittype`, `fit`, `feval`: Curve Fitting Toolbox 必須 (ADR-021 の `fitRelaxation` と同じ方針)
- Campus-Wide License ターゲット (ADR-011) のため条件分岐は設けない

#### 9. fitRelaxation との連携方法 (利用者向けガイド)

```matlab
% ピークフィッティングで T2* を推定
nmrData = nmr.processing.pickPeaks(nmrData);
nmrData = nmr.processing.fitPeaks(nmrData);
t2star = nmrData.peaks.fit_t2star;   % 初期値として使用

% Arrayed data の T2_CPMG フィット (J-03 対応後)
result = nmr.relax.fitRelaxation(echoTimes, peakAmplitudes, 'T2_CPMG');
% t2star と result.fits(1).T_value を比較: T2* >= T2 であることを検証
```

### 命名規約の整合確認

- `peaks.fit_*` フィールド: 既存の `peaks.ppm / .hz / .height / .width` と衝突なし
- `'fit_'` プレフィックスで「フィット結果」と「pickPeaks 結果」を区別
- `TestNmrDataConvention.m` の禁止パターン (`params2`, `spec.ppm2` 等) には不該当

### 却下案

- **`fitPeaks` が `pickPeaks` を内部で呼ぶ**: 単一責任原則に反する。`pickPeaks` の
  パラメータ (minProm 等) は呼び出し元が制御すべき
- **重なりピークも常に個別フィットする**: 近接ピークの肩をベースラインとして誤吸収しやすく、FWHM と面積が不安定になる
- **真の Voigt プロファイル (数値畳み込み)**: 計算コストが高く、NMR ピークへの適用で
  疑似 Voigt と実用上の差は小さい
- **lsqcurvefit (Optimization Toolbox) の使用**: Curve Fitting Toolbox の `fit` は
  `fitRelaxation` との一貫性・`feval` インターフェース・`confint` 取得の観点で優れる
- **η の上限を 1 に制限しない自由フィット**: NMR ラインシェイプとして η > 1 は物理的に
  無意味であるため [0, 1] にバインド

---

## ADR-023: 意味層予約フィールドと将来拡張接続点の設計 (2026-03-29)

- **状態**: 採用
- **背景**: 本プロジェクトは「NMR データ処理ツール」であり自動構造解析は行わないが（ADR-011 rev.2）、将来の拡張（外部ツール連携・ML 教師データ構築・NMReDATA エクスポート）に向けて、データ構造に「意味層の痕跡」を最低限残す必要がある。「意味を使わない」と「意味を保持しない」は異なる判断であり、後者は再設計コストを発生させる。
- **決定**: `nmrData` に以下の予約フィールドを定義する。**本 ADR は構造定義のみであり、実装（2D ピーク検出・相関抽出等）は別マイルストーンで行う**。

### 1. `info.sample_id` — サンプル識別子

| フィールド | 型 | 必須 | 説明 |
|---|---|---|---|
| `nmrData.info.sample_id` | char | ○ | ユーザー定義のサンプル一意識別子。初期値: `''`（空文字） |

- パーサーは `info.sample_id = ''` を初期値として設定する
- ユーザーまたはバッチスクリプトが後から設定する
- 同一試料の 1H/13C/2D をグループ化する際の結合キーとして機能する
- 既存の `info.sample`（ベンダーが記録した測定時サンプル名）とは別フィールド
- **却下案**: `info.sample` を流用する → ベンダー依存の値と衝突する

### 2. `correlations` — 2D 相関データ予約構造

2D クロスピーク検出（将来実装）の出力先として予約する struct array。

| フィールド | 型 | 説明 |
|---|---|---|
| `nmrData.correlations(k).peak_idx_f2` | int | F2 ピークインデックス（`peaks` 配列参照、または独立 ID） |
| `nmrData.correlations(k).peak_idx_f1` | int | F1 ピークインデックス |
| `nmrData.correlations(k).ppm_f2` | double | F2 ppm 座標 |
| `nmrData.correlations(k).ppm_f1` | double | F1 ppm 座標 |
| `nmrData.correlations(k).intensity` | double | クロスピーク強度 |
| `nmrData.correlations(k).type` | char | 実験タイプ: `'COSY'`, `'HSQC'`, `'HMBC'`, `'NOESY'`, `'TOCSY'` |
| `nmrData.correlations(k).semantic_tag` | char | 意味ラベル: `'H-H_bond'`, `'H-C_1bond'`, `'H-C_longrange'`, `'H-H_spatial'` |
| `nmrData.correlations(k).confidence` | double | 信頼度 (0–1)。計算ロジックは 2D ピーク検出 ADR で定義 |

#### 実験タイプ → 意味タグ マッピング

| `info.experiment` パターン | `type` | `semantic_tag` | 物理的根拠 |
|---|---|---|---|
| `*cosy*`, `*dqfcosy*` | `'COSY'` | `'H-H_bond'` | J-coupling through bond (2-3 bond) |
| `*tocsy*` | `'TOCSY'` | `'H-H_bond'` | J-coupling relay (spin system) |
| `*hsqc*`, `*hmqc*` | `'HSQC'` | `'H-C_1bond'` | $^1J_\text{CH}$ direct bond |
| `*hmbc*` | `'HMBC'` | `'H-C_longrange'` | $^{2\text{-}4}J_\text{CH}$ long-range |
| `*noesy*`, `*roesy*` | `'NOESY'` | `'H-H_spatial'` | through-space NOE |

- マッピングは `info.experiment` の case-insensitive パターンマッチで決定論的に付与
- `semantic_tag` は `type` から一意に決まるため冗長だが、外部ツール（NMReDATA 等）との連携で直接参照できる利便性のため保持する
- 不明な実験タイプの場合: `type = 'unknown'`, `semantic_tag = ''`

#### 前提条件: `peaks` の将来拡張

`correlations` の `peak_idx_f2` / `peak_idx_f1` は `peaks` 配列のインデックスを参照する設計だが、現在の `peaks` には明示的な ID フィールドがない（配列インデックスが暗黙の ID）。2D ピーク検出の実装時に以下を検討する:

- `peaks.id` フィールドの追加（安定参照用）
- または `correlations` 側に ppm 座標を持たせてインデックス非依存にする（本 ADR では両方記載済み）

### 3. `assignments` — 帰属データ予約フィールド名

**フィールド名のみ予約する。構造定義は帰属機能の ADR 起票時に確定する。**

- `nmrData.assignments` を将来の帰属格納先として予約
- 想定される最小構造: `peak_id`, `atom_label` (char), `source` (`'manual'` / `'external'`)
- 自動帰属は本プロジェクトのスコープ外（ADR-011 rev.2）だが、人手帰属や外部ツール結果の保存を可能にする
- 構造の詳細は、帰属機能が具体的なユースケースとともに要求された時点で ADR を起票する

### 設計原則

1. **「保持だけする」原則**: 意味層の実装（Graph 構築・自動帰属・スコアリング）は行わない。データ構造に接続点を残すことで、将来の拡張コストを最小化する
2. **後方互換**: 全予約フィールドはオプション（`○`）。既存コードは影響を受けない
3. **段階的具体化**: `correlations` は構造を定義、`assignments` はフィールド名のみ予約。設計の確度が高い部分から先に凍結する

### 命名規約の整合確認

- `correlations`, `assignments`, `info.sample_id`: 既存トップレベルフィールド（`raw`, `spec`, `params`, `proc`, `info`, `peaks`, `quant`, `ml`, `relax`）と名前衝突なし
- `semantic_tag`: NMReDATA の `Correlation` ブロック命名と整合
- `TestNmrDataConvention.m` の禁止パターンには抵触しない

### 却下案

- **Graph / Assignment / Confidence の完全設計を今行う**: 消費するユースケースが不在の状態で構造を凍結すると、実際の利用時に再設計が必要になるリスクが高い。「予約 + 最小定義」が適切な粒度
- **`correlations` を `peaks2d` として設計**: 「2D ピーク」と「相関」は別概念。COSY クロスピークは「H-H 結合制約」であり、単なる「2D 上の点」ではない。意味を持たせるためにも `correlations` が適切
- **`info.sample` を sample_id として流用**: ベンダーが記録する測定時サンプル名（任意文字列・重複あり）と、ユーザーが定義する一意識別子は分離すべき
