# M4 事前調査: 2D NMR & qNMR 設計リサーチ

> **目的**: M4 実装前に、既存ツールのデザインパターン・業界標準・技術制約を調査し、設計指針を確立する。
> **対象**: 商用ソフト (TopSpin / Delta / MestReNova)、OSS (NMRium / nmrglue / NMRPipe / MatNMR / rNMR / OpenVnmrJ)
> **日付**: 2026-03-23

---

## 0-1. 2D スペクトル表示デザインパターン

### 商用ソフトの共通パターン

#### Bruker TopSpin (v3.x–4.x)
- **等高線レベル**: 幾何級数 (geometric progression)。基準レベル × 乗数^n で自動生成
  - デフォルト: 正ピーク 8–20 レベル、乗数 1.2–1.4
  - 負ピーク (HSQC edited): 別カラーで同数レベル
- **カラーマップ**: 正=青系 (blue gradient)、負=赤系 (red gradient) が伝統的デフォルト
- **投影 (Projection)**: F1/F2 の 1D スペクトルを 2D プロットの上辺・右辺に配置
  - 内部投影 (skyline projection from 2D data) と外部投影 (別途測定した 1D) を切替可能
- **インタラクション**: マウスドラッグでズーム矩形、右クリックメニュー、スクロールで等高線レベル調整
- **十字カーソル**: F1/F2 の ppm 値をリアルタイム表示。投影上にも追従ライン

#### JEOL Delta (v5.x–6.x)
- **等高線レベル**: 閾値ベース。最低等高線レベルを指定し、乗数で段階的に増加
- **カラーマップ**: 等高線重ね塗り (filled contour) も対応。正/負で赤/青
- **投影**: 上辺と左辺に 1D 投影を表示。2D データからの skyline 投影がデフォルト
- **特徴的機能**: 2D ピーク検出→テーブル表示→構造帰属へのリンク

#### Mestrelab MestReNova (v14+)
- **等高線レベル**: 自動レベル設定 (ノイズ推定ベース)。手動でも fine-tune 可
  - "Contour Levels" ダイアログ: 最小レベル、レベル数、乗数
- **カラーマップ**: 正=暖色系、負=寒色系。カスタムカラーマップ対応
- **投影**: F1/F2 投影がドッキングパネルとして表示。1D スペクトルをオーバーレイ可
- **qNMR 統合**: 2D から 1D に戻って積分→純度算出のシームレスワークフロー
- **出版品質**: SVG/PDF エクスポート。フォント・線幅の詳細カスタマイズ

### 共通デザイン原則 (全商用ソフト共通)

| 要素 | デファクト仕様 |
|---|---|
| 等高線レベル計算 | 幾何級数: `level_n = base × factor^n` |
| レベル数 | 8–20 (デフォルト) |
| 乗数 (factor) | 1.2–1.4 |
| 正/負ピーク | 2色分離 (blue/red が最多) |
| 投影配置 | F2 (直接検出核): **上辺**、F1 (間接検出核): **左辺** |
| 投影ソース | skyline (2D max projection) or 別途 1D |
| 軸方向 | ppm、高→低 (左→右、上→下) |
| ズーム | 矩形選択 (rubber-band zoom) |
| レベル調整 | スクロールホイール or スライダー |

### OSS ツールの 2D 表示

#### NMRium (v2.0, TypeScript/React)
- **等高線**: WebGL/Canvas ベース。リアルタイム等高線レンダリング
- **投影**: 上辺と左辺に自動配置。外部 1D スペクトルも指定可能
- **ズーム**: マウスドラッグで矩形ズーム、ダブルクリックで戻る、スクロールで vertical zoom
- **カラー**: 正=青、負=赤 (TopSpin 互換)
- **入力**: Bruker folder / JEOL .jdf / JCAMP-DX / .nmrium をドラッグ＆ドロップ
- **特徴**: ブラウザ完結。サーバー不要。UX が洗練されており参考になる

#### nmrglue (Python, matplotlib)
- **等高線**: `matplotlib.pyplot.contour()` で描画
  - 典型コード: `cl = start * factor ** np.arange(n)` → `ax.contour(data, cl, cmap=Blues_r)`
- **投影**: 手動で `ax.plot()` でスライスを描画 (自動配置機能なし)
- **カラー**: `matplotlib.cm` カラーマップを自由に指定 (Blues_r がサンプルでのデフォルト)
- **ライブラリとしての位置づけ**: GUI は提供しない純粋な解析ライブラリ

#### MatNMR (MATLAB, v3.9.x — 開発停止)
- **等高線**: MATLAB `contour()` ベース
- **投影**: 別 figure or subplot
- **制約**: GUIDE ベースの旧 GUI。R2020 以降は非推奨 (App Designer 移行対象)
- **教訓**: MATLAB での NMR 2D 表示の先行例だが、UI が古い

#### rNMR (R)
- **等高線**: R `contour()` ベース。NMR に特化した等高線レベル自動設定
- **投影**: 統合表示
- **特徴**: ROI (Region of Interest) ベースのピーク選択・積分。2D 特化

### 本プロジェクトへの設計指針

1. **等高線レベル**: 幾何級数方式を採用 (`base × factor^n`)。ノイズ推定から自動 `base` 決定
2. **投影レイアウト**: 4 パネル構成 (上: F2 投影、左: F1 投影、中央: 2D contour、右/フローティング: コントロール)
3. **正/負分離**: 2 色 contour (デフォルト: blue/red)。HSQC edited で CH/CH2/CH3 色分け
4. **ズーム**: ラバーバンド矩形ズーム (点線枠)
5. **レベル調整**: `Ctrl+Wheel` でベースレベル、`Shift+Wheel` で乗数 (factor)

### 確定 UI/UX 仕様

#### 4 パネル・ドッキング構成

| パネル | 配置 | 内容 | 同期 |
|---|---|---|---|
| **メインキャンバス** | Center | 2D 等高線プロット。ウィンドウサイズ追従 (アスペクト比非固定) | — |
| **F2 投影** | Top | 直接検出核 (1H 等) 1D スペクトル | 2D X 軸と完全同期 |
| **F1 投影** | Left | 間接検出核 (13C 等) 1D スペクトル | 2D Y 軸と完全同期 |
| **コントロール** | Right or Floating | 等高線レベル、カラーマップ、qNMR パラメータ | — |

#### 十字カーソル (Crosshair) 仕様
- **常時追従**: マウス移動に合わせ、F1/F2 軸まで届く点線ガイドラインを表示
- **HUD 表示**: カーソル近傍に `ppm (F2, F1)` をフローティングテキストで表示
- **投影シンクロ**: カーソル位置に対応する投影上のポイントに縦線/ドットを表示
- **MATLAB 実装**: `WindowButtonMotionFcn` callback + `line` オブジェクトの `XData`/`YData` 更新

#### ズーム & スクロール仕様
| 操作 | 機能 | 実装 |
|---|---|---|
| ドラッグ | 矩形ズーム (ラバーバンド・点線枠) | `rbbox` or custom callback |
| ダブルクリック | 前のズームレベルに戻る | zoom stack |
| `Ctrl + Wheel` | 等高線ベースレベル調整 | `WindowScrollWheelFcn` |
| `Shift + Wheel` | 等高線乗数 (factor) 調整 | `WindowScrollWheelFcn` |
| `Wheel` (投影上) | 投影の vertical scale | callback で `YLim` 調整 |

#### 描画パフォーマンス
- 連続更新時は `drawnow limitrate` でチラつき抑制
- ズーム時は表示領域外データをクロップして再描画

---

## 0-2. qNMR ワークフロー業界標準

### 規制ガイドライン

#### ICH Q2(R2) — 分析法バリデーション (2023 年改訂)
- **適用範囲**: 医薬品の定量分析法。qNMR は "含量測定 (Assay)" に該当
- **主要パラメータ**:
  - **特異性 (Specificity)**: 目的ピークが他成分と重複しないこと
  - **直線性 (Linearity)**: 濃度と積分値の直線関係 (r² ≥ 0.999 推奨)
  - **範囲 (Range)**: 通常 80–120% of target concentration
  - **真度 (Accuracy)**: 回収率 98–102% (既知量に対する実測値)
  - **精度 (Precision)**:
    - 併行精度: RSD ≤ 1.0% (同一条件6回以上)
    - 室内再現精度: RSD ≤ 2.0%
  - **頑健性 (Robustness)**: パルス角度、繰返し待ち時間 (d1)、温度等の変動に対する感度
- **qNMR 固有の要件**:
  - T1 緩和の完全回復 (d1 ≥ 5×T1, 理想は 7×T1)
  - 十分な S/N (≥ 200:1 推奨)
  - 溶媒ピーク・回転サイドバンドの除外

#### USP 〈761〉 — NMR Spectroscopy
- **定量 NMR セクション**: 内部標準法による純度測定手順を規定
- **必須要件**:
  - 適切な内部標準の選定 (認証標準物質: DMSO2, マレイン酸, TSP 等)
  - 積分範囲の適切な設定 (ピーク裾まで含める)
  - ベースラインの適切な補正
  - 十分な繰返し時間 (d1)

#### NMIJ/AIST (日本の国家計量機関) qNMR ガイド
- 認証標準物質 (CRM) を用いた絶対定量法
- DSS, DMSO2, 1,4-BTMSB-d4 等の内部標準を推奨
- ピーク重複判定: 2D (HSQC/COSY) で確認してから 1D で定量

### qNMR ワークフロー (標準的手順)

```
1. 試料調製
   ├─ 既知量の試料秤量
   ├─ 既知量の内部標準秤量
   └─ 重溶媒に溶解

2. NMR 測定
   ├─ d1 ≥ 5×T1 (最長 T1 のプロトンに合わせる)
   ├─ パルス角度: 90° (フリップ角校正済み)
   ├─ 積算回数: S/N ≥ 200 確保
   └─ 温度安定化 (±0.5 K)

3. データ処理
   ├─ ゼロフィリング (2× 以上)
   ├─ 窓関数: EM (LB = 0.1–0.3 Hz) ※過度な広がりを避ける
   ├─ FFT
   ├─ 位相補正 (手動推奨、自動は検証要)
   └─ ベースライン補正 (多項式 or Whittaker)

4. 積分・定量
   ├─ 内部標準ピークの積分
   ├─ 目的ピークの積分
   ├─ 純度計算: P_x = (I_x / I_std) × (N_std / N_x) × (M_x / M_std) × (m_std / m_x) × P_std
   │   I: 積分値, N: プロトン数, M: 分子量, m: 秤量, P: 純度
   └─ 不確かさ評価

5. バリデーション
   ├─ 繰返し測定 (n ≥ 6) の RSD 確認
   ├─ ピーク重複チェック (2D で確認)
   └─ レポート出力
```

### MestReNova qNMR 機能 (参考)
- **自動積分**: ノイズ閾値ベースでピーク検出→積分範囲自動設定
- **内部標準データベース**: 予め登録した標準物質から自動選択
- **純度計算ウィザード**: 秤量値入力→積分選択→純度算出→レポート
- **GLP対応**: 監査証跡 (Audit Trail)、電子署名

### 本プロジェクトへの設計指針

1. **純度計算式を `nmr.processing.integrate` に組み込む**:
   - 入力: 積分範囲 (ppm)、内部標準情報 (MW, 純度, 秤量, プロトン数)
   - 出力: `nmrData.quant` サブ構造体
2. **`.quant` サブ構造体**:
   ```
   nmrData.quant.regions    — struct array {ppm_start, ppm_end, integral, nH}
   nmrData.quant.reference  — struct {name, mw, purity, mass_mg, nH, region_idx}
   nmrData.quant.results    — struct array {name, purity, uncertainty}
   nmrData.quant.method     — 'internal_standard' | 'ERETIC' | 'PULCON'
   ```
3. **バリデーションチェック**: S/N ≥ 200、ピーク重複警告、d1 不足警告
4. **将来拡張**: ERETIC / PULCON 法 (外部標準) は M5 以降

### qNMR 視覚バリデーション仕様

計算結果の信頼性を色でフィードバックし、ヒューマンエラーを防ぐ。

#### 積分領域 (ROI) の視覚化
| 要素 | 表示 | MATLAB 実装 |
|---|---|---|
| **内部標準 (IS)** | 薄い緑のハッチング | `patch` + `FaceAlpha=0.15` + green |
| **目的成分 (Target)** | 薄い青のハッチング | `patch` + `FaceAlpha=0.15` + blue |
| **除外領域** | 薄い赤の背景 | `patch` + `FaceAlpha=0.08` + red |

#### ステータスインジケータ (信号機カラー)
| 状態 | 条件 | 色 | 表示 |
|---|---|---|---|
| **Safe** | $d_1 \ge 7 \times T_1$ かつ $S/N \ge 200$ | 🟢 緑 | 定量値は信頼できる |
| **Warning** | $5 \times T_1 \le d_1 < 7 \times T_1$ | 🟡 黄 | 条件を確認せよ |
| **Critical** | $d_1 < 5 \times T_1$ | 🔴 赤 | 定量値として不適切 |

> **設計思想**: 初心者が気づかない測定条件の不備を視覚的に警告する。
> `nmrData.quant.validation` に `status` ('safe'|'warning'|'critical') と `messages` (cell array) を格納。

---

## 0-3. OSS NMR ツール機能マッピング

### 機能マトリクス

| 機能 | NMRium | nmrglue | NMRPipe | MatNMR | rNMR | OpenVnmrJ | **本プロジェクト (計画)** |
|---|---|---|---|---|---|---|---|
| **言語** | TypeScript | Python | C/Fortran | MATLAB | R | Java/C | **MATLAB** |
| **GUI** | ◎ Web | × (ライブラリ) | △ (CLI+nmrDraw) | ○ GUIDE | ○ R GUI | ◎ Java | **○ App Designer** |
| **1D 表示** | ◎ | ○ (matplotlib) | ○ (nmrDraw) | ○ | ○ | ◎ | **◎ (実装済)** |
| **2D 表示** | ◎ contour+proj | ○ (matplotlib) | ○ (nmrDraw) | ○ | ◎ ROI特化 | ◎ | **○ (M4)** |
| **Bruker 読込** | ◎ | ◎ | ◎ | ◎ | ○ | × | **◎ (実装済)** |
| **Varian 読込** | × | ◎ | ◎ (変換後) | ◎ | ○ | ◎ | **◎ (実装済)** |
| **JEOL 読込** | ◎ JDF | × | × | × | × | × | **◎ (実装済)** |
| **3 ベンダー統合** | △ (Varian×) | △ (JEOL×) | × | △ (JEOL×) | × | × | **◎ 全3社** |
| **FFT** | ◎ | ◎ | ◎ | ◎ | × | ◎ | **◎ (実装済)** |
| **位相補正** | ◎ auto+手動 | ○ | ◎ | ○ | △ | ◎ | **◎ auto (実装済)** |
| **ベースライン** | ◎ poly+AirPLS | ◎ | ◎ | ○ | ○ | ◎ | **◎ poly (実装済)** |
| **qNMR** | △ (積分のみ) | △ (積分のみ) | × | × | △ | × | **○ (M4 計画)** |
| **ピーク帰属** | ◎ | × | × | × | ○ | ◎ | **× (将来)** |
| **多変量解析** | × | × | × | × | × | × | **○ (M5 計画)** |
| **緩和解析** | × | ○ T1 fit | × | × | × | △ | **○ (M5 計画)** |
| **構造連携** | ◎ SMILES/MOL | × | × | × | × | ◎ | **× (将来)** |
| **エクスポート** | SVG/PNG/nmrium | NMRPipe/Sparky | 各種 | × | PDF | JCAMP/PDF | **PNG/PDF (実装済)** |
| **ライセンス** | MIT | BSD-3 | 商用 (無料) | GPL | GPL | Apache-2.0 | **MIT 予定** |
| **メンテ状態** | ◎ 活発 (2026) | ○ (月次更新) | △ (安定版) | × 停止 | △ 低頻度 | ○ | **◎ 活発** |

### OSS 各ツールの特徴と教訓

#### NMRium — 最も参考になる UI/UX
- **強み**: ブラウザ完結、JEOL JDF 対応、洗練された 2D 表示、構造帰属ワークフロー
- **弱み**: Varian 未対応、qNMR 機能が限定的、MATLAB 非連携
- **教訓**: 3 パネル 2D レイアウト (投影 + contour) は UI の標準形。採用すべき

#### nmrglue — 2D 処理パイプラインの参照実装
- **強み**: Bruker/Varian/NMRPipe の 2D 読込が充実。States/TPPI/Echo-AntiEcho 処理例あり
- **弱み**: JEOL 未対応、GUI なし、ユーザーがコード記述必要
- **教訓**: 2D 処理の contour level 計算式 (`start × factor^n`) と matplotlib contour の使い方が参考になる。MATLAB `contour()` に直接移植可能

#### NMRPipe — 処理パイプラインの業界標準
- **強み**: バイオ NMR の事実上の標準。多次元処理が完璧。nmrDraw で可視化
- **弱み**: 商用ライセンス (無料配布)、独自バイナリ形式、学習曲線が高い
- **教訓**: パイプライン設計 (各処理を独立コマンドとして連結) は参考になるが、我々は `nmrData` 構造体を中心としたオブジェクト指向で統合済み

#### MatNMR — MATLAB 先行者の失敗と教訓
- **強み**: 唯一の MATLAB ネイティブ NMR ツール (だった)
- **弱み**: GUIDE ベースで R2020+ 非推奨、開発停止、JEOL 未対応、2D 処理が限定的
- **教訓**: **GUIDE → App Designer 移行の失敗例**。我々は最初から App Designer 前提で設計

#### rNMR — ROI ベース分析の参考
- **強み**: 2D スペクトルの ROI (Region of Interest) ベースのピーク選択・積分が独自
- **弱み**: R 限定、ベンダー対応が限定的、メンテ低頻度
- **教訓**: ROI ベースの 2D ピーク積分は将来の qNMR 拡張で参考になる

### 本プロジェクトの差別化ポイント

| 差別化要素 | 説明 |
|---|---|
| **3 ベンダー統合** | JEOL + Bruker + Varian を 1 ツールで完結。他に類例なし |
| **MATLAB エコシステム** | ML Toolbox / Signal Processing / Curve Fitting への直接接続 |
| **silent failure = 0** | 551 エントリで検証済みの堅牢性。OSS では未達成レベル |
| **段階的 UX (L1–L3)** | 初心者でも使える + 上級者は ML パイプラインまで到達可能 |
| **App Designer GUI** | MatNMR の GUIDE 失敗を踏まえた現代的 UI |
| **qNMR 統合** | 読込→処理→積分→純度算出→レポートを 1 ツールで |

---

## 0-4. 表示デザイン・カラーパレット

### NMR 分野のデファクト配色

#### 2D 等高線 (Contour) — 3 モード確定仕様

| モード | 正ピーク | 負ピーク | 用途 |
|---|---|---|---|
| **Standard** | Deep Blue `#0000CD` | Pure Red `#FF0000` | TopSpin/Delta 互換。日常使用 |
| **CBF** | Blue `#0072B2` | Vermilion `#D55E00` | Okabe-Ito 準拠。色覚バリアフリー |
| **Publication** | Black `#000000` | Gray `#808080` | モノクロ印刷・論文投稿用 |

> 切替: `nmr.visualization.plotContour2D(nmrData, 'ColorMode', 'standard'|'cbf'|'publication')`

#### 実験タイプ別の配色ルール
| タイプ | 正ピーク | 負ピーク | 用途 |
|---|---|---|---|
| **HSQC edited** | Blue (CH/CH3) | Red (CH2) | 多重度編集 HSQC |
| **COSY/TOCSY** | 単色 (Blue) | — (正ピークのみ) | 同種核相関 |

#### ライン設定確定仕様
| 要素 | 線幅 | 根拠 |
|---|---|---|
| 等高線 | **0.5 pt** | 重なり防止・密度表現 |
| 投影スペクトル | **1.0 pt** | 背景に埋もれない視認性 |
| 軸線 | **1.5 pt** | フレームとしての存在感 |
| グリッド | **非表示** (or 極薄グレー 0.2 pt) | NMR スペクトルの清廉さ維持 |

#### 1D スペクトル
| 要素 | 推奨色 | 根拠 |
|---|---|---|
| スペクトル線 | `[0 0 0]` (黒) or `[0 0 0.8]` (濃青) | 出版物標準 |
| 積分曲線 | `[0.8 0 0]` (赤) | 視認性確保 |
| ベースライン | `[0.5 0.5 0.5]` (グレー) | 背景に退く |
| ピークマーク | `[0 0.6 0]` (緑) | 3 色区別 |

### カラーバリアフリー対応

#### 色覚異常の有病率
- 男性: ~8% (赤緑色覚異常)、女性: ~0.5%
- **NMR 利用者の ~4% が該当** (男女半々として)

#### 推奨カラーバリアフリーパレット

##### 2D 正/負ピーク
| 通常 | CBF 代替 | 色覚シミュレーション |
|---|---|---|
| Blue / Red | **Blue / Orange** | Deuteranopia でも区別可能 |
| 代替案 | **Teal (#009E73) / Vermilion (#D55E00)** | Okabe-Ito パレット準拠 |

##### MATLAB 実装
```matlab
% Okabe-Ito カラーバリアフリーパレット (主要 8 色)
cbf_colors = [
    0.000 0.447 0.698;  % blue
    0.835 0.369 0.000;  % vermilion (orange)
    0.000 0.620 0.451;  % bluish green
    0.800 0.475 0.655;  % reddish purple
    0.941 0.894 0.259;  % yellow
    0.337 0.706 0.914;  % sky blue
    0.902 0.624 0.000;  % orange
    0.651 0.651 0.651;  % gray
];

% 2D contour: 正=blue, 負=vermilion
pos_color = cbf_colors(1,:);  % [0 0.447 0.698]
neg_color = cbf_colors(2,:);  % [0.835 0.369 0]
```

##### カラーバリアフリーの等高線カラーマップ
```matlab
% 正ピーク用: blue gradient (CBF-safe)
n_levels = 12;
pos_cmap = [linspace(0.7, 0, n_levels)', ...
            linspace(0.85, 0.447, n_levels)', ...
            linspace(1.0, 0.698, n_levels)'];

% 負ピーク用: vermilion gradient (CBF-safe)
neg_cmap = [linspace(1.0, 0.835, n_levels)', ...
            linspace(0.7, 0.369, n_levels)', ...
            linspace(0.6, 0, n_levels)'];
```

### 出版品質出力要件

| 項目 | 要件 | MATLAB 実装 |
|---|---|---|
| 解像度 | 300 DPI 以上 (印刷用: 600 DPI) | `exportgraphics(fig, 'spec.png', 'Resolution', 300)` |
| ベクター形式 | PDF/EPS/SVG | `exportgraphics(fig, 'spec.pdf', 'ContentType', 'vector')` |
| フォント | Arial/Helvetica (sans-serif) | `set(gca, 'FontName', 'Arial', 'FontSize', 10)` |
| 線幅 | 0.5–1.0 pt (等高線)、1.5 pt (軸) | `contour(..., 'LineWidth', 0.5)` |
| 余白 | タイト (figure 外余白最小化) | `exportgraphics` は自動 tight crop |
| カラーモード | RGB / CMYK | RGB for screen, CMYK は印刷所指定時 |

### 本プロジェクトへの設計指針

1. **3 モード切替**: `'ColorMode'` で Standard / CBF / Publication を一括切替
2. **デフォルト**: Standard (blue/red)。NMR コミュニティの期待に合致
3. **出版モード**: `'PublicationQuality', true` でフォント (Arial 10pt)・線幅・解像度 (300 DPI)・タイトクロップを一括設定
4. **WYSIWYG プレビュー**: エクスポート前にアスペクト比・フォント・線幅を固定した出力専用ビューでプレビュー
5. **カラーマップ API**: `nmr.visualization.plotContour2D(nmrData, 'ColorMode', 'cbf')` の Name-Value 指定

---

## 0-5. MATLAB 固有制約の確認

### `contour` / `contourf` パフォーマンス

#### ベンチマーク予測 (2D NMR 典型サイズ)

| データサイズ | 等高線数 | 予想描画時間 | 備考 |
|---|---|---|---|
| 512×256 | 16 | < 0.1 s | COSY/TOCSY 標準 |
| 1024×512 | 16 | ~0.2 s | HSQC/HMBC 標準 |
| 2048×1024 | 20 | ~0.5–1.0 s | 高分解能 2D |
| 4096×2048 | 20 | ~2–5 s | 大規模 2D (ストレスケース) |

#### パフォーマンス最適化戦略
1. **データ間引き**: 表示領域外のデータをクロップ (ズーム時)
2. **レベル数制限**: 初期表示は 12–16 レベル。ズーム時に増加
3. **`contour` vs `contourf`**: `contour` (線のみ) の方が `contourf` (塗りつぶし) より高速
4. **`imagesc` フォールバック**: 超大規模データでは `imagesc` + `colormap` が桁違いに高速 (ヒートマップモード)
5. **`drawnow limitrate`**: 連続更新時のレンダリング抑制

#### 注意点
- `contour` は `NaN` 値のある領域をスキップする (discontinuity 対応済み)
- GPU Arrays 対応 (`contour` は Parallel Computing Toolbox で GPU 加速可)
- 大規模データでの `contourc` (計算のみ) + `line` (描画) 分離がパフォーマンス改善に有効

### UIAxes 制限事項 (App Designer)

| 項目 | `axes` (figure) | `UIAxes` (App Designer) | 対応策 |
|---|---|---|---|
| `contour` | ◎ 完全サポート | ◎ R2020b+ で完全サポート | — |
| `contourf` | ◎ | ◎ R2020b+ | — |
| `datacursormode` | ◎ | △ 制限あり | カスタム callback で実装 |
| `zoom` / `pan` | ◎ | ◎ (ツールバーから) | `axtoolbar` で明示追加 |
| 右クリックメニュー | ◎ | △ `uicontextmenu` 要構築 | 明示的に作成 |
| `ginput` | ◎ | × 非対応 | `ButtonDownFcn` callback で代替 |
| `exportgraphics` | ◎ | ◎ | — |
| subplot レイアウト | ◎ | × (UIAxes は独立) | `tiledlayout` or 手動配置 |
| パフォーマンス | ◎ | ○ (若干遅い) | — |

#### 重要な制約
- **`ginput` 非対応**: App Designer では `ginput` が使えないため、インタラクティブ位相調整やピーク選択は `ButtonDownFcn` / `WindowButtonMotionFcn` で実装する必要がある
- **`subplot` 非対応**: 投影 + contour の 3 パネルレイアウトは `tiledlayout` (Code) or 個別 UIAxes 配置 (App Designer) で対応
- **`tiledlayout`**: UIFigure 内でも R2023b+ で `tiledlayout` 対応。ただし App Designer の Design View では手動配置が主流

### MATLAB Online 制限

| 項目 | デスクトップ MATLAB | MATLAB Online | 対応策 |
|---|---|---|---|
| `contour` | ◎ | ◎ | — |
| `figure` UI | ◎ ネイティブ | ○ Web figure (制限あり) | web figure 互換を確認 |
| ファイル I/O | ◎ ローカル | △ MATLAB Drive 経由 | `nmr.io.loadFromZip` (M7) |
| データサイズ | 制限なし | ~5 GB (Drive 制限) | 2D NMR は十分 |
| `exportgraphics` | ◎ | ◎ | — |
| `py.*` | ◎ | × 非対応 | Python 非依存設計 (ADR-009) |
| `App Designer` | ◎ | ○ 制限あり | M6 で確認 |
| 実行速度 | ◎ | △ (サーバー依存) | — |

#### 重要な制約
- MATLAB Online の figure は HTML5 Canvas ベース。`contour` は表示可能だが、大規模 2D データでの応答性はデスクトップ版より劣る
- **ファイルアクセス**: ローカルファイルパスが使えないため、MATLAB Drive or アップロードが必要。M7 (`loadFromZip`) で対応予定
- **Toolbox**: Signal Processing / Curve Fitting は MATLAB Online でも利用可能 (ライセンスがあれば)

### 本プロジェクトへの設計指針

1. **Core API は `axes` / `UIAxes` 両対応**: 描画関数は `ax` 引数を受け取り、figure axes / UIAxes のどちらでも動作
2. **3 パネルレイアウト**: Code 版は `tiledlayout`、App Designer 版は個別 UIAxes 配置
3. **インタラクティブ機能**: `ginput` に依存せず、callback ベースで実装 (App Designer 移行時にゼロ修正)
4. **パフォーマンスガード**: 2048×1024 以上のデータは自動間引きオプション
5. **MATLAB Online 意識**: `py.*` 非依存、ファイルパスの抽象化

---

## 設計判断サマリ

以下の設計判断を ADR に記録予定:

| 判断 | 選択 | 根拠 |
|---|---|---|
| 等高線レベル方式 | 幾何級数 (`base × factor^n`) | 全商用ソフト・OSS の共通方式 |
| レベル自動決定 | ノイズ推定ベースで `base` 自動設定 | MestReNova 方式。初心者でも使える |
| 画面レイアウト | 4 パネル (上F2 + 左F1 + 中央2D + 右コントロール) | 商用ソフト共通 + コントロール集約 |
| 正/負カラー | Standard / CBF / Publication 3 モード切替 | 伝統 + アクセシビリティ + 出版 |
| 十字カーソル | HUD ppm 表示 + 投影シンクロ | TopSpin/NMRium 共通パターン |
| ホイール操作 | Ctrl+Wheel=レベル、Shift+Wheel=乗数 | TopSpin 互換。修飾キー分離 |
| qNMR 純度式 | 内部標準法 (ICH Q2 準拠) | 規制標準。最も広く使われる手法 |
| qNMR 視覚検証 | 信号機カラー (緑/黄/赤) + ROI ハッチング | silent failure 防止の可視化 |
| `.quant` 構造体 | `regions` / `reference` / `results` / `validation` | ADR-011 rev.1 拡張 |
| 描画関数の `ax` 引数 | 必須 (figure/UIAxes 両対応) | M6 App Designer 移行をゼロコスト化 |
| `ginput` 不使用 | callback ベースでインタラクション | App Designer / MATLAB Online 互換性 |
| エクスポート | WYSIWYG プレビュー + タイトクロップ | 「論文にそのまま載せられる」UX |
| 大規模データ | `imagesc` フォールバック + 自動間引き | 4K×2K データでも応答性確保 |

---

## 補足: 手持ち 2D テストデータ

| ID | ベンダー | 実験 | サイズ | ステータス | 備考 |
|---|---|---|---|---|---|
| J003 | JEOL | COSY (1H) | 20 MB | pass | Rutin/DMSO-d6 |
| J004 | JEOL | HMBC (1H/13C) | 32 MB | pass | Rutin/DMSO-d6 |
| J005 | JEOL | HSQC (1H/13C) | 32 MB | pass | Rutin/DMSO-d6 |
| XU2D_001–005 | Bruker | COSY/TOCSY/HSQC/HMBC | — | skip | TopSpin 3.2、ser 読込待ち |
| WB446_001–015 | Varian | gHSQCAD | — | skip | 15 試料、procpar 読込待ち |
| WB462_001–015 | Varian | gHSQCAD | — | skip | 15 試料、procpar 読込待ち |
| MRRC-J-003–006 | JEOL | T1ir/HSQC/COSY/NOESY | — | skip | 旧フォーマット |

**ベンダーカバレッジ**: JEOL (pass 3) / Bruker (skip 5) / Varian (skip 30) → M4 で全て pass 目標

---

## ユーザー補完依頼事項

> ✅ = UI/UX 仕様書 (2026-03-23) で回答済み

1. ✅ ~~**2D 表示の優先 UI 機能**~~ → 十字カーソル HUD + 投影シンクロ + Ctrl/Shift+Wheel を採用
2. ✅ ~~**カラー設定の好み**~~ → Standard/CBF/Publication 3 モード確定
3. **商用ソフトの UI 評価**: TopSpin/Delta を普段使っている場合、「この操作が使いやすい/使いにくい」の所感
4. **qNMR 実務フロー**: 共通機器室で実際に行っている手順 (内部標準の選定基準、d1 の決め方等)
