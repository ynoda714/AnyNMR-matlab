# App Designer 設計仕様

> **位置づけ**: `PLAN.md` の ★M6 タスクリストと対をなす設計ドキュメント。
> コールバックの実装前に本ドキュメントを参照して設計方針を確認すること。

---

## 対象ユーザー

| ユーザー層 | 利用形態 |
|---|---|
| 学生・院生 | App（TopSpin 代替体験） |
| 教職員・研究者 | 関数カタログ + Example スクリプト（既対応） |

---

## 設計方針

- **App は 1 本**: `nmrData.raw.dim` (1 or 2) で 1D / 2D の UI を切り替える
- **ベンダー差は App 側で吸収しない**: `load<Vendor>` / `loadAuto` で吸収済み
- **設計原則**: 「自動処理後に人間が確認・上書きできる段階を必ず設ける」

---

## タブ構成

| タブ | 内容 |
|---|---|
| [Load] | パス選択 → `loadAuto` 呼び出し → meta 確認 |
| [FID] | FID タイムドメイン表示・窓関数・ゼロフィル設定 |
| [Spectrum/Phase] | FFT 後スペクトル・位相スライダー (ph0/ph1) |
| [Baseline] | ベースライン補正法選択・結果確認 |
| [Peaks/Export] | ピーク検出・アノテーション・PNG/JSON エクスポート |

---

## コールバックロジック仕様（タブ別）

### [Load] タブ

- ファイル / ディレクトリ選択 → `nmr.io.loadAuto` 呼び出し
- `loadAuto` 成功後、UI 上の入力値を核種別デフォルト値にリセットする（B-1: ロード時 UI リセット）
  - `lb` スライダー: 核種ごとのデフォルト値（¹H=0.5 / ¹³C=2 / ¹⁹F=1 / ³¹P=5 Hz）
  - 窓関数ドロップダウン: `'em'`（Exponential Multiplier）
  - ゼロフィル factor: `2`
  - ph0 / ph1 スライダー: `0`
  - **理由**: 前データの残留値による意図しない処理を防ぐ。すべての Apply ボタンが「前データの設定を継承しない」前提で設計される
- 読み込み後に `buildMetaString(nmrData)` の戻り値を UITextArea に表示
  - `buildMetaString` はプロト内 inline local function として定義する。シグネチャ:
    ```matlab
    function str = buildMetaString(nmrData)
    % inline helper: vendor / nucleus / dim / npts / bf / sw_hz の要約文字列を返す
    ```
  - 将来的に `nmr.util.formatMeta(nmrData)` として格上げ可能だが、M6 スコープでは inline で十分 (YAGNI)
- 1D / 2D の判定は `nmrData.raw.dim` で行い、後続タブの enable/disable を切り替える

### [FID] タブ

- `nmr.visualization.plotFid` 結果を UIAxes に描画
  - **2D 時**: F2 方向の第 1 スキャン (`raw.fid(1, :)`) のみを表示する。全スキャン重ね合わせ・2D 時間領域マップは M6 スコープ外とする
- 窓関数: EM / GM / Cosine をドロップダウン選択
- lb スライダー（核種別デフォルト: ¹H=0.5 Hz / ¹³C=2 Hz / ¹⁹F=1 Hz / ³¹P=5 Hz）
  - **`ValueChangingFcn`**: ドラッグ中に rawNmrData からフルパイプラインを再実行してリアルタイムプレビュー（lb ライブプレビュー）
  - **`ValueChangedFcn`**: リリース時に `onAutoApply` を呼び最終 FFT を確定する
- ゼロフィル: factor を数値入力
  - `ValueChangedFcn` → `onAutoApply`（即時 FFT 再実行）
- 窓関数ドロップダウン `ValueChangedFcn` → `onAutoApply`（即時 FFT 再実行）
- **ボタン構成 (M6-2B 改定)**:
  - **「FFT only (skip window)」(全幅)**: 窓関数・ゼロフィルをスキップして生 FID のまま FFT → Spectrum/Phase タブを有効化
  - **「Auto: nucleus-default lb / em window / ZF×2 → FFT」(緑)**: 窓関数=em・lb=核種デフォルト・ZF=×2 を一括設定してから FFT を実行（ユーザーが FFT パラメータに不慣れな場合の入口）
  - `onAutoFftDefaults` コールバック: `rawNmrData.params.nucleus` から `defaultLb(nucleus)` で lb を決定し、winDrop / lbSlider / zfField を上書きしてから `onApplyWindow` を呼ぶ
  - ~~Apply Window & FFT~~ ボタンは M6-2B で廃止。コントロール変更時の自動再実行 (`onAutoApply`) があれば不要
- **`onAutoApply`**: winDrop / lbSlider / zfField の `ValueChangedFcn` から全て呼ばれる共通コールバック。`rawNmrData` から毎回フルパイプラインを再実行する（前 FFT 状態を汚染しない）

### [Spectrum/Phase] タブ

- `nmr.processing.doFFT` → `nmr.visualization.plotSpectrum1D` を UIAxes に描画
- ph0 スライダー (±180°)、ph1 スライダー (±3600°)
  - **スライダー適用タイミング**:
    - 1D データ: `ValueChangingFcn`（ドラッグ中にリアルタイム再描画）
    - 2D データ: `ValueChangedFcn`（確定時のみ再描画、大データのフリーズ回避）
    - 判定: コールバック内で `nmrData.raw.dim == 1` の分岐で binding を切り替える
- 「Auto Phase」ボタン → `nmr.processing.autoPhase` 実行
  - **実行後、計算結果を ph0/ph1 スライダーに反映する** (A-3 準拠)
    ```matlab
    nmrData = nmr.processing.autoPhase(nmrData);
    app.Ph0Slider.Value = nmrData.proc.ph0;
    app.Ph1Slider.Value = nmrData.proc.ph1;
    fig.UserData.nmrData = nmrData;
    ```
  - これにより「自動処理後に人間が確認・上書き」できる状態を保証する（設計原則に対応）
  - mlapp 移植時は `app.Ph0Slider` / `app.Ph1Slider` にコンポーネント名を合わせること

### [Baseline] タブ

- `nmr.processing.correctBaseline` を補正前後でオーバーレイ表示
- 補正法: polynomial / als / spline をドロップダウン選択

### [Peaks/Export] タブ

- `nmr.processing.pickPeaks` 実行後、`nmr.visualization.plotSpectrum1D` の `'PeakAnnot', true` オプションでアノテーションを描画する
  - ※ `annotatePeaks` という独立関数は存在しない。ピーク注釈は `plotSpectrum1D` に統合済み (ADR-031)
- 「Export PNG」→ `nmr.visualization.exportFigure`
- 「Export JSON」→ `nmr.io.exportJson`

---

## M6-D 確定事項 (2026-04-10)

| 項目 | 決定内容 |
|---|---|
| **2D ⬜ の表示方針** | **A: gray-out** — 未検証実験タイプのコントロールを `Enable = 'off'` で無効化（グレー表示）。機能の存在を示しつつ「現バージョン未対応」を明示する |
| **UI ラベル言語** | **英語** — TopSpin 等との用語統一を優先。`.m` ソースコードの英語規約とも一致 |
| **タブ依存フロー** | **段階解放** — `Load` 完了 → `FID` 有効化 → `Apply Window` 実行 → `Spectrum` 有効化 → `Baseline` … の順に `Tab.Enable` を `'on'` にする |

**gray-out 対象の判定**: `nmrData.raw.dim == 2` かつ `compatibility_matrix.md` で ⬜ / ❄️ の実験タイプのみ。判定は `nmr.util.isVerified2D(nmrData)` で行う。

### gray-out コントロールへの Tooltip 設定 (E-1)

`Enable='off'` のみでは「UI が壊れている」と誤認されるリスクがある。無効化する全コントロールに `Tooltip` を設定し、理由を明示する。

| 対象コントロール | `Tooltip` 文字列 |
|---|---|
| ph0/ph1 スライダー (2D 時) | `"Manual phase correction not supported for 2D in this version"` |
| Baseline ドロップダウン・Apply ボタン (2D 時) | `"Baseline correction for 2D is not available in this version"` |
| ピーク検出ボタン (2D 時) | `"Peak picking for 2D is not available in this version"` |
| Auto Phase ボタン (未検証 2D 時) | `"Not verified for this experiment type (see compatibility_matrix.md)"` |

```matlab
% gray-out と同時に Tooltip を付与する例
app.Ph0Slider.Enable  = 'off';
app.Ph0Slider.Tooltip = 'Manual phase correction not supported for 2D in this version';
```

> この対応は `Enable='off'` を設定する全箇所に適用する。Tooltip 文字列は英語固定（UIラベル言語ポリシーに準拠）。

- **実装場所**: `src/+nmr/+util/isVerified2D.m` に正式実装（プロト / mlapp 共用・単体テスト可能）
- **シグネチャ**: `tf = nmr.util.isVerified2D(nmrData)`
  - `nmrData.raw.dim ~= 2` の場合は常に `false` を返す
  - `nmrData.info.experiment` が未定義または空の場合は **未検証扱い (`false`)** とする（フェイルセーフ）
  - `nmrData.info.experiment` 文字列を大文字小文字正規化した上で以下テーブルと照合する

| `info.experiment` パターン（正規化後） | Bruker | Varian | JEOL | 判定 |
|---|:---:|:---:|:---:|:---:|
| `cosyqf` / `cosy` / `gcosy` / `dqfcosy` | ✅ | ✅ | ✅ | `true` |
| `hsqcetgp` / `hsqc` / `ghsqc` / `dept-hsqc` | ✅ | ✅ | ✅ | `true` |
| `hmbcgplpndqf` / `hmbc` / `ghmbc` | ✅ | ✅ | ✅ | `true` |
| `noesyphsw` / `noesy` | ✅ | ⬜ | ⬜ | `false`（⬜ のため） |
| `roesyphpr` / `roesy` | ⬜ | ⬜ | ⬜ | `false` |
| 上記以外 / 不明 | — | — | — | `false`（フェイルセーフ） |

> テーブルは `compatibility_matrix.md` の ✅ 行が増えるたびに同期更新する。

---

## .m プロトタイプ方針 (M6-2A)

> `.m` ファイルで UI を先に検証し、確定後にユーザーが `mlapp` を作成する。コールバックロジックは AI が移植する。

### 状態管理

`uifigure` の `UserData` に `nmrData` を格納する。タブ間で共有する唯一の状態。

```matlab
% 保存
fig.UserData.nmrData = nmrData;
% 取得
nmrData = fig.UserData.nmrData;
```

#### rawNmrData パターン (M6-2B 追加)

ロード直後に **生 FID の不変コピー** を `fig.UserData.rawNmrData` に保存する。
FID タブでパラメータを変更するたびに `rawNmrData` から再処理を開始し、処理済み `nmrData` を上書きする。
これにより「窓関数 → FFT → 位相補正」の多重適用（`alreadyFT` エラー）を防ぐ。

```matlab
% Load 成功後
fig.UserData.rawNmrData = nmrData;   % 生 FID のスナップショット
fig.UserData.nmrData    = nmrData;   % 以降は処理済みが上書きされる
```

- `rawNmrData` は LoadFile コールバックのみが書き換える（他コールバックは読み取り専用）
- mlapp 移植時は `app.rawNmrData` (properties) として宣言する

#### タブガード実装 (M6-2B 追加)

`uitab` は `uifigure` で `Enable` プロパティをサポートしない。タブの段階解放は `unlockedTabs` 状態構造体と `SelectionChangedFcn` で制御する。

```matlab
% 初期化（全タブ locked）
fig.UserData.unlockedTabs = struct('load',true,'fid',false,'spectrum',false,'baseline',false,'peaks',false);

% 解放
function setTabUnlocked(fig, tabName, tf)
    fig.UserData.unlockedTabs.(tabName) = tf;
end

% SelectionChangedFcn: locked タブへの遷移をブロック
function onTabChanged(src, evt, fig)
    key = tabTitleToKey(evt.NewValue.Title);
    if ~fig.UserData.unlockedTabs.(key)
        src.SelectedTab = evt.OldValue;   % 前のタブに戻す
    end
end
```

- mlapp 移植時も同じパターンを `app.nmrTabGroup.SelectionChangedFcn` に適用する

### ウィンドウサイズ

幅 1200 × 高さ 800 px 固定でプロトタイプを開始。改善イテレーションで調整。

### タブ依存フロー 詳細

| トリガー | 有効化されるタブ |
|---|---|
| 起動直後 | Load のみ有効 |
| Load 成功 | FID 有効化 |
| **「FFT only」または Auto FFT 実行** | Spectrum/Phase 有効化 |
| FFT 完了 | Baseline 有効化 |
| Baseline 完了 | Peaks/Export 有効化 |

> Apply Window は省略可能。「FFT only」ボタンで窓関数なしの FFT でも Spectrum/Phase タブを有効化できる。

### 2D データ読み込み時の挙動

`nmrData.raw.dim == 2` の場合:
- [FID] タブ: 有効。F2 方向第 1 スキャン (`raw.fid(1, :)`) を表示する（C-1: 2D FID 表示内容の確定）
- [Spectrum/Phase]: 有効化されるが ph0/ph1 スライダーは `Enable='off'`
  - **理由**: 2D 位相補正の手動スライダー（F1/F2 独立補正）は M6 スコープ外とする
  - 「Auto Phase」ボタンは `nmr.util.isVerified2D(nmrData) == true` の場合のみ `Enable='on'`
  - この制約は ADR-031 候補として将来記録する（C-3 スコープ明記）
- [Baseline]: `Enable='off'`（2D ベースラインは凍結機能）
- [Peaks/Export]: ピーク検出ボタンは `Enable='off'`、Export ボタンは有効

---

## mlapp コンポーネント命名表 (M6-2C 作業基準)

> **目的**: M6-2C でユーザーが App Designer IDE でレイアウトを作成する際に、M6-3〜9 で AI が書くコールバックと名前が一致することを保証する。
> App Designer の「Component Browser」でコンポーネントを配置した後、Name プロパティをこの表の「mlapp Property 名」に合わせること。

### コンポーネント一覧

| プロト `ctrls.*` / `UserData.*` | mlapp Property 名 | App Designer コンポーネント型 | 所属タブ |
|---|---|---|---|
| `pathField` | `PathField` | Edit Field (Text) | Load |
| `metaArea` | `MetaArea` | Text Area | Load |
| `winDrop` | `WinDrop` | Drop Down | FID |
| `lbSlider` | `LbSlider` | Slider | FID |
| `lbLabel` | `LbLabel` | Label | FID |
| `zfField` | `ZfField` | Numeric Edit Field | FID |
| `ph0Slider` | `Ph0Slider` | Slider | Spectrum/Phase |
| `ph1Slider` | `Ph1Slider` | Slider | Spectrum/Phase |
| `ph0Label` | `Ph0Label` | Label | Spectrum/Phase |
| `ph1Label` | `Ph1Label` | Label | Spectrum/Phase |
| `autoPhaseBtn` | `AutoPhaseBtn` | Button | Spectrum/Phase |
| `blDrop` | `BlDrop` | Drop Down | Baseline |
| `degField` | `DegField` | Numeric Edit Field | Baseline |
| `applyBlBtn` | `ApplyBlBtn` | Button | Baseline |
| `promField` | `PromField` | Numeric Edit Field | Peaks/Export |
| `pickBtn` | `PickBtn` | Button | Peaks/Export |
| `expPngBtn` | `ExpPngBtn` | Button | Peaks/Export |
| `expJsonBtn` | `ExpJsonBtn` | Button | Peaks/Export |
| `statusLabel` | `StatusLabel` | Label | 共通（Figure 直下） |
| `specAxes` | `UIAxes` | UI Axes | 共通（右パネル） |

### タブグループ・タブ

| プロト変数 | mlapp Property 名 | 型 |
|---|---|---|
| `tg` | `NmrTabGroup` | Tab Group |
| `tabLoad` | `LoadTab` | Tab |
| `tabFid` | `FidTab` | Tab |
| `tabSpec` | `SpectrumPhaseTab` | Tab |
| `tabBl` | `BaselineTab` | Tab |
| `tabPeaks` | `PeaksExportTab` | Tab |

### Properties ブロック（Code View に手動追加）

```matlab
properties (Access = private)
    nmrData      struct = struct()     % 現在の処理済み nmrData
    rawNmrData   struct = struct()     % 生 FID の不変コピー（LoadFile のみ書き換え可）
    phaseRef     struct = struct()     % FFT 直後スナップショット（位相スライダー用）
    unlockedTabs struct = struct('load',true,'fid',false,'spectrum',false,'baseline',false,'peaks',false)
end
```

> **読み替えルール**: 全コールバックで `fig.UserData.nmrData` → `app.nmrData`、`fig.UserData.rawNmrData` → `app.rawNmrData` に置換するだけで移植できる。

---

## ファイル構成

```
scripts/
  nmrAppProto.m           % .m プロトタイプ（UI 検証用）

src/+nmr/+util/
  isVerified2D.m          % 2D 検証済み判定 (プロト/mlapp 共用)

src/+nmr/+app/
  NmrAnalyzerApp.mlapp    % App Designer ファイル（ユーザーが IDE で作成）
  +callbacks/
    onLoadFile.m          % [Load] コールバック
    onApplyWindow.m       % [FID] コールバック
    onAutoPhase.m         % [Spectrum/Phase] コールバック
    onCorrectBaseline.m   % [Baseline] コールバック
    onPickPeaks.m         % [Peaks/Export] コールバック
    onExport.m            % [Peaks/Export] エクスポートコールバック
    handleError.m         % 共通エラーハンドラ（全コールバックから呼ぶ）
```

**プロト → mlapp 移植のルール**:
- コールバック本体のロジックは `.m` プロト内の関数と一対一対応させる
- `fig.UserData.nmrData` → `app.nmrData` (properties) に読み替えるだけにする
- プロト内の `Tab.Enable` 操作 → mlapp の `app.TabX.Enable` に対応

> **ADR 記録義務 (D-3)**: `src/+nmr/+app/` パッケージの新設は ADR-031 として記録すること（実装開始前に `docs/adr.md` に追記）。

---

## エラーハンドリング方針 (A-1)

### 共通エラーハンドラ

全コールバックは `try-catch` で包み、例外発生時は **`handleError`** に委譲する。

```matlab
% 各コールバックの基本構造（プロト・mlapp 共通）
try
    % --- 処理本体 ---
catch ME
    handleError(ME, fig);   % プロト: fig ハンドル / mlapp: app オブジェクト
end
```

**`handleError` の仕様** (`src/+nmr/+app/+callbacks/handleError.m`):

| 処理内容 | 詳細 |
|---|---|
| ステータス表示 | UILabel / UITextArea の文字色を赤にし、`ME.message` を表示する |
| ログ記録 | `nmr.util.log.err('%s: %s', ME.identifier, ME.message)` で記録 |
| 後続タブ無効化 | **Fatal エラー**の場合のみ、エラー発生タブより後の全タブを `Enable='off'` に戻す（C-1 参照） |
| `nmrData` 保護 | エラー発生前の `nmrData` を上書きしない（副作用ゼロ保証） |

### エラー severity 分類 (C-1)

エラーを 2 種類に分類し、タブロック挙動を使い分ける。

| 種別 | 定義 | 後続タブ | 例 |
|---|---|---|---|
| **Fatal** | パーサー失敗・FFT 未完了など、後続処理が成立しない状態 | `Enable='off'` にロック | `nmr:io:*`、`nmr:processing:doFFT:*` |
| **Warning** | 入力値の範囲外など、設定を修正すれば即座に再実行できる状態 | ロックしない（タブは維持） | `lb` の不正値・`degree` の範囲外 |

**`handleError` への追加引数**:

```matlab
% severity は 'fatal'（デフォルト）または 'warning'
handleError(ME, fig, 'Severity', 'warning');
```

- `ME.identifier` のプレフィックスで自動判定することも可能だが、M6 では呼び出し側が明示指定する（YAGNI）
- Warning 時でも `nmr.util.log.warn` によるログ記録は行う

> プロトでは `fig` ハンドルを渡し、mlapp 移植時は `app` オブジェクトに読み替える。
> `nmr.util.log` の使用は `CLAUDE.md` のログ規約 (`fprintf` 直書き禁止) に従う。

---

## 全コールバック共通規約 (A-4)

### 空状態ガードパターン

**全コールバックの冒頭**に以下のガードを必ず記述する。

```matlab
% --- Guard: nmrData が未ロードの場合は即リターン ---
nmrData = fig.UserData.nmrData;   % mlapp では app.nmrData
if isempty(fieldnames(nmrData))
    return;
end
```

### Apply 後の状態保存

各 Apply コールバックは処理後に `nmrData` を **必ず上書き保存**する。

```matlab
fig.UserData.nmrData = nmrData;   % mlapp では app.nmrData = nmrData;
```

> Apply は `nmrData` を上書きする一方向操作。Undo 機能は M6 スコープ外（次セクション参照）。

### 再描画時の XLim 保持 (A-5)

スライダー `ValueChangingFcn` のようにリアルタイム再描画を行うコールバックでは、  
ユーザーのズーム状態を保持するために**描画前後で `XLim` を保存・再適用**する。

```matlab
% --- 再描画系コールバックの共通パターン ---
xlimBefore = app.UIAxes.XLim;          % ズーム状態を保存
nmr.visualization.plotSpectrum1D(nmrData, 'Parent', app.UIAxes);
app.UIAxes.XLim = xlimBefore;           % ズーム状態を復元
```

**適用対象コールバック**: `onAutoPhase.m` の `ValueChangingFcn` ブロック。  
**非適用**: 「Apply」「Reload」等の全体再描画ボタンは XLim をリセットする（意図的な全体表示）。

### 再描画ヘルパー関数 (A-6)

各コールバックが描画関数を直接呼ぶと表示ロジックが分散し、将来の重複実装を招く。
プロトタイプ内に private ヘルパーを 1 本定義し、**全描画はここ経由**に統一する。

```matlab
function renderSpectrum(fig, nmrData)
% Private render helper — all spectrum redraws go through here.
% Handles 1D (plotSpectrum1D) and 2D (plotContour2D UIAxes mode) dispatch.
ax = fig.UserData.specAxes;
if nmrData.raw.dim == 1
    % PeakAnnotMinSpacing=0.15 ppm: 近接ラベルの重なり抑制
    % PeakAnnotMaxN=8: GUI 表示での上限（エクスポート時は plotSpectrum1D に任せる）
    hasPeaks = isfield(nmrData,'peaks') && isfield(nmrData.peaks,'ppm') && ~isempty(nmrData.peaks.ppm);
    nmr.visualization.plotSpectrum1D(nmrData, 'Parent', ax, ...
        'PeakAnnot', hasPeaks, ...
        'PeakAnnotMinSpacing', 0.15, ...
        'PeakAnnotMaxN', 8);
else
    % plotContour2D に UIAxes を渡すと投影パネルなしのフォールバックモードで動作 (ADR-031)
    nmr.visualization.plotContour2D(nmrData, 'Parent', ax);
end
end
```

- **対象範囲**: `onApplyWindow`, `onAutoPhase`, `onCorrectBaseline` の描画呼び出し
- XLim 保持 (A-5) は renderSpectrum の呼び出し元が責務を持つ（ヘルパー内では保持しない）
- mlapp 移植時は `renderSpectrum(app)` として app オブジェクトを受け取る形に読み替える
- **注意**: FID 描画 (`plotFid`) は Spectrum とは別軸のため対象外とする

---

## Undo・再処理のスコープ (B-3)

**M6 スコープ外とする**: Undo 機能（任意ステップへの巻き戻し）は実装しない。

再処理が必要な場合の操作フロー:
1. [Load] タブに戻り「Reload」ボタンで `loadAuto` を再実行する
2. FID タブから各段階を再適用する

> `proc.history` と `raw.fid` の保持により技術的な再処理は可能だが、UI での Undo は将来の拡張（M7 以降）とする。
> この制約を仕様から削除・変更する場合は ADR を先に改訂すること。

---

## 2D コンタープロット仕様 (C-2) — M6-8 対応

### 前提

`nmrData.raw.dim == 2` かつ FFT 完了 (`proc.isFT == true`) の場合にコンタープロットを表示する。

### 使用関数

`nmr.visualization.plotContour2D(nmrData, 'Parent', app.UIAxes)` を呼ぶ。
- `'Parent'` に UIAxes を渡すと **UIAxes フォールバックモード**で動作する (ADR-031): F1/F2 投影なし・コンタープロットのみ描画
- `Interactive` オプションは UIAxes モードでは自動的に `false` に上書きされる
- `plotContour2D` への UIAxes 対応は M6-8 タスクで同時実装する

### コンタープロット設定デフォルト値

| パラメータ | デフォルト | 理由 |
|---|---|---|
| contour レベル数 | 10 | 一般的な 2D NMR の初期表示として十分 |
| スケール | linear | 実装の単純さ優先。log スケールは後続イテレーションで対応 |
| 最大振幅の閾値 | `0.05 × max(abs(spec2D))` | ノイズレベル以上のみ表示 |

### [Spectrum/Phase] タブの 2D 時レイアウト

- ph0/ph1 スライダー: `Enable='off'`（2D 位相補正の手動スライダーは M6 スコープ外）
- 「Auto Phase」ボタン: `nmr.util.isVerified2D(nmrData) == true` の場合のみ `Enable='on'`
- UIAxes はコンタープロット用に aspect ratio を正方形に近づける（F1/F2 スウィープ幅比で自動調整）

---

## エクスポート仕様 (D-1)

### Export PNG

- **方式**: `exportgraphics(app.UIAxes, filepath, 'Resolution', 300)` を使用する
  - UIAxes の内容をそのままエクスポートする（独立 figure の再生成はしない）
  - ピーク注釈 (`plotSpectrum1D` の `PeakAnnot` 描画結果) も UIAxes に含まれるためそのままエクスポートされる
- **保存先**: `uiputfile` ダイアログでユーザーが選択する
  - `nmr.pipeline.makeRunDir()` は使わない（App モードで `result/` 強制保存は不適切）
  - **デフォルトファイル名**: `buildExportBaseName(nmrData, 'png')` で生成する
    - 形式: `YYYYMMDD_<parentDir>_<scanDir>_<vendor>_<nucleus>_<bfMHz>.png`
    - 例: `20260413_MTBLS2188_bruker_presat_1001_bruker_1H_800MHz.png`
    - `buildExportBaseName` はプロト内 inline local function として定義。mlapp 移植時は `src/+nmr/+util/buildExportBaseName.m` に格上げ可能

### Export JSON

- **方式**: `nmr.io.exportJson(nmrData, filepath)` を呼ぶ (ADR-031: `nmr.pipeline.exportJson` は誤記)
- **保存先**: `uiputfile` ダイアログでユーザーが指定

> Export 操作はエラーハンドリング方針（A-1）の対象。ファイル書き込み失敗時は `handleError` に委譲する。

---

## mlapp プロパティ宣言仕様 (D-2)

`.m` プロトから `NmrAnalyzerApp.mlapp` に移植する際、以下の `properties` ブロックを追加する。

```matlab
properties (Access = private)
    nmrData struct = struct()
    % nmrData が未ロードかどうかの判定: isempty(fieldnames(app.nmrData))
end
```

**理由**:
- 型宣言により App Designer エディタの補完が `app.nmrData.raw.fid` 等で有効になる
- `struct()` で初期化することで空状態ガード (`isempty(fieldnames(...))`) が機能する
- `Access = private` — UI コンポーネント外からの直接書き換えを防ぐ

---

## HiDPI / ウィンドウリサイズ方針 (D-4)

**プロトタイプ (M6-2A) のスコープ外とする。** 以下の制約を明記する。

| 項目 | プロト方針 |
|---|---|
| ウィンドウサイズ | 1200 × 800 px 固定でプロトを開始 |
| `AutoResizeChildren` | MATLAB R2025b のデフォルト (`'on'`) のままとし、調整は M6-2B のフィードバックで対応 |
| HiDPI (4K + DPI スケール) | 動作未保証。mlapp 移植後に `PixelsPerPoint` 依存部分を確認する |
| `Resize` コールバック | プロトでは実装しない |

### ウィンドウサイズ連動フォント (mlapp 実装タスク)

M6-2B でのフィードバックにより、UIAxes のスペクトルおよびピークラベルのフォントサイズをウィンドウサイズに連動させることが望ましいと判断した。
プロトタイプでは현在 `plotSpectrum1D` の `FontSize=9`（ピークラベル）/ `fSz=9` を固定値で使用している。

**mlapp 実装時（M6-5）での対応方針**:

```matlab
% SizeChangedFcn（または UIAxes の SizeChangedFcn）で再描画時にフォントを動的設定
function onFigureSizeChanged(app, ~)
    figW = app.UIFigure.Position(3);
    fSz  = max(7, min(12, round(figW / 120)));   % 幅600→5pt〜1400→11pt
    app.UIAxes.FontSize = fSz;
    % ピークラベルは plotSpectrum1D の FontSize オプションとして渡す
    % → plotSpectrum1D に 'FontSize' パラメータを追加（M6-5 時点で検討）
end
```

- `plotSpectrum1D` に `'FontSize'` オプションを追加するかどうかは M6-5 実装時に判断する
- ピーク数字の重なり防止は `PeakAnnotMinSpacing` パラメータ（現在 GUI=0.15 ppm）で別途制御する
- `SizeChangedFcn` を使う場合、頻繁な再描画を避けるためデバウンス（timerfcn による遅延）を検討する

> HiDPI 対応が必要な場合は M7 (Web Deployment) フェーズで `uifigure` の `Units='normalized'` レイアウトへの移行も含めて検討する。
