# nmrData 構造体仕様書

> 全パーサー (`nmr.io.loadVarian`, `nmr.io.loadBruker`, `nmr.io.loadJeol`) の出力は本仕様に準拠する。
> パーサーは `+nmr/+io/` パッケージ内に配置し、`nmr.io.loadVarian()` の形式で呼び出す。
> クイックリファレンスは `CLAUDE.md` の nmrData テーブルを参照。本ドキュメントが正規仕様。

---

## 1. フィールド定義

### 1.1 raw — 生データ

| フィールド | 型 | 必須 | 説明 |
|---|---|---|---|
| `nmrData.raw.fid` | complex double matrix | ✅ | 生 FID データ。常に行列形式 (N x M)。1D の場合 M=1。2D の場合 F2（直接検出次元）が列方向 (N)、F1（間接検出次元）が行方向 (M) |
| `nmrData.raw.dim` | int | ✅ | 次元数 (1 or 2) |
| `nmrData.raw.time` | double vector | ✅ | F2 方向の時間軸 (s)。`linspace(0, at, npts)` で算出 |
| `nmrData.raw.nblocks` | int | ○ | ブロック数（Varian アレイ実験時等） |
| `nmrData.raw.ntraces` | int | ○ | トレース数（2D 実験時） |

### 1.2 spec — スペクトルデータ（FFT 後）

| フィールド | 型 | 必須 | 説明 |
|---|---|---|---|
| `nmrData.spec.data` | complex double matrix | ○ | FFT 後スペクトルデータ。`raw.fid` と同じ次元規約 (N x M) |
| `nmrData.spec.ppm` | double vector | ○ | F2 方向 ppm 軸 |
| `nmrData.spec.hz` | double vector | ○ | F2 方向 Hz 軸 |
| `nmrData.spec.ppm_f1` | double vector | ○ | F1 方向 ppm 軸（2D のみ。`doFFT2D` が設定） |
| `nmrData.spec.hz_f1` | double vector | ○ | F1 方向 Hz 軸（2D のみ。`doFFT2D` が設定） |

> `raw.fid` は常に保持される。FFT 結果は `spec.data` に格納され、元 FID は上書きしない（分離方式）。
> `spec` フィールドはパーサー出力時点では空でもよく、処理パイプライン通過後に設定される。

### 1.3 params — 測定パラメータ

| フィールド | 型 | 必須 | 説明 | 例 |
|---|---|---|---|---|
| `nmrData.params.bf` | double | ✅ | 基本周波数 (MHz)。1H@400MHz なら `400.13` | `400.13` |
| `nmrData.params.sw_hz` | double | ✅ | スイープ幅 (Hz) | `8012.82` |
| `nmrData.params.npts` | int | ✅ | F2 方向データ点数（FID の複素数点数） | `32768` |
| `nmrData.params.nucleus` | char | ✅ | 観測核種 | `'1H'`, `'13C'` |
| `nmrData.params.ref_ppm` | double | ✅ | ゼロ点校正オフセット (ppm)。初期値: 0 | `0` |
| `nmrData.params.grpdly` | double | ○ | Bruker デジタルフィルタ遅延量（Bruker のみ） | `67.9846` |
| `nmrData.params.at` | double | ○ | 取り込み時間 (s) | `4.089` |
| `nmrData.params.solvent` | char | ○ | 溶媒名 | `'CDCl3'` |
| `nmrData.params.temp` | double | ○ | 測定温度 (K) | `298` |
| `nmrData.params.d1` | double | ○ | 繰り返し待ち時間 (s)。Bruker/Varian のみ。JEOL は格納しない (ADR-014) | `5.0` |
| `nmrData.params.pw` | double | ○ | 励起パルス幅 (µs)。Bruker/Varian のみ。JEOL は格納しない (ADR-014) | `10.0` |
| `nmrData.params.flip_angle` | double | ○ | フリップ角 (°)。Varian のみ (`pw/pw90×90`、pw90 取得時に限る) (ADR-014) | `90.0` |
#### params.*_f1 — F1 (間接検出次元) パラメータ（2D のみ）

2D データでは F1 パラメータを `nmrData.params` 内に `_f1` サフィックス付きフィールドとして格納する。
全パーサーが 2D 検出時に設定し、`doFFT2D` が参照・更新する。

| フィールド | 型 | 必須(2D) | 説明 | 例 |
|---|---|---|---|---|
| `nmrData.params.bf_f1` | double | ✅ | F1 基本周波数 (MHz) | `100.61` |
| `nmrData.params.sw_hz_f1` | double | ✅ | F1 スイープ幅 (Hz) | `5000` |
| `nmrData.params.npts_f1` | int | ✅ | F1 データ点数（インクリメント数） | `256` |
| `nmrData.params.nucleus_f1` | char | ✅ | F1 核種 | `'13C'` |
| `nmrData.params.ni_f1` | int | ✅ | F1 ユニーク t1 インクリメント数 | `128` |
| `nmrData.params.fnmode_f1` | char | ✅ | F1 検出モード | `'States'`, `'QF'`, `'TPPI'` |
| `nmrData.params.ref_ppm_f1` | double | ○ | F1 参照オフセット (ppm)。初期値: 0 | `0` |

### 1.4 proc — 処理状態

| フィールド | 型 | 必須 | 説明 |
|---|---|---|---|
| `nmrData.proc.isFT` | logical | ✅ | フーリエ変換済みフラグ（初期値: `false`） |
| `nmrData.proc.isPhased` | logical | ✅ | 位相補正済みフラグ（初期値: `false`） |
| `nmrData.proc.fid` | complex double matrix | ○ | 処理中間 FID。`applyWindow`, `zeroFill` 等が書き込み、`doFFT` が読み取る。`raw.fid` と同じ形式 |
| `nmrData.proc.ph0` | double | ○ | 0次位相補正量 (degrees)。初期値: 0 |
| `nmrData.proc.ph1` | double | ○ | 1次位相補正量 (degrees)。初期値: 0。pivot = 0.5（スペクトル中心）を基準とする (ADR-012) |
| `nmrData.proc.window` | char | ○ | 適用された窓関数 (`'em'`, `'gm'`, `'sine'` 等) |
| `nmrData.proc.window_params` | struct | ○ | 窓関数パラメータ（例: `.lb = 0.3`） |
| `nmrData.proc.zero_fill` | int | ○ | ゼロ充填後の点数 |
| `nmrData.proc.baseline` | char | ○ | ベースライン補正方法 |
| `nmrData.proc.grpdly_corrected` | logical | ○ | Bruker GRPDLY 補正済みフラグ（Bruker のみ。パーサー出力時に `true`） |
| `nmrData.proc.snr` | double | ○ | S/N 推定値（`estimateSNR` が設定。診断用途、振幅未正規化） |
| `nmrData.proc.snr_sigma` | double | ○ | ノイズ σ 推定値（`estimateSNR` が設定） |
| `nmrData.proc.snr_threshold` | double | ○ | 使用した SNR 閾値（核種自動判定: 1H=10, 13C=5, 他=3） |
| `nmrData.proc.snr_noise_region` | struct | ○ | SNR 推定に使ったノイズ領域 (ADR-013 B-3)。`.ppm_min`, `.ppm_max`, `.n_points` |
| `nmrData.proc.phase_quality` | struct | ○ | 位相補正品質メトリクス (ADR-013 B-1)。`autoPhase` が自動付与。`.negative_fraction`, `.negative_integral_ratio`, `.largest_negative_peak` |
| `nmrData.proc.baseline_quality` | struct | ○ | ベースライン補正品質メトリクス (ADR-013 B-2)。`correctBaseline` が記録。`.residual_mean`, `.residual_std`, `.offset_ratio` |
| `nmrData.proc.history` | struct array | ○ | 処理履歴。各エントリ: `.operation` (char), `.params` (struct), `.timestamp` (char) |

> パーサーは `proc.isFT = false`, `proc.isPhased = false` を初期値として設定する。
> `proc.history` は処理パイプライン通過時に追記される。パーサー出力時点では空でもよい。
> `proc.phase_quality` / `proc.baseline_quality` / `proc.snr_noise_region` は M4.7 Phase B で追加 (ADR-013)。

#### proc.history エントリ形式

```matlab
proc.history(k).operation  = 'correctPhase';               % 処理名
proc.history(k).params     = struct('ph0', 45.2, 'ph1', -12.3, 'pivot', 0.5);
proc.history(k).timestamp  = '2026-03-17 14:30:05';        % datestr 形式
```

代表的な `operation` 値: `'applyWindow'`, `'zeroFill'`, `'FFT'`, `'iFFT'`, `'correctPhase'`, `'autoPhase'`, `'correctBaseline'`, `'pickPeaks'`, `'setReference'`

### 1.5 info — メタ情報

| フィールド | 型 | 必須 | 説明 |
|---|---|---|---|
| `nmrData.info.vendor` | char | ✅ | `'JEOL'`, `'Bruker'`, `'Varian'` |
| `nmrData.info.source_path` | char | ✅ | 元データのフルパス |
| `nmrData.info.experiment` | char | ○ | 実験名（`'PROTON'`, `'s2pul'` 等） |
| `nmrData.info.date` | char | ○ | 測定日時 |
| `nmrData.info.sample` | char | ○ | サンプル名（利用可能な場合） |
| `nmrData.info.sample_id` | char | ○ | ユーザー定義のサンプル一意識別子。初期値: `''`。同一試料の 1H/13C/2D グループ化キー (ADR-023) |
| `nmrData.info.orig_header` | struct | ○ | 各ベンダーの生パラメータを保持する struct |

> `info.orig_header` はベンダー固有のパラメータ（procpar 全体、acqus 全体等）をそのまま格納する。
> デバッグやベンダー固有処理が必要な場合にアクセスする。

### 1.6 peaks — ピーク検出結果

`nmr.processing.pickPeaks` 実行後に設定される struct。

| フィールド | 型 | 説明 |
|---|---|---|
| `nmrData.peaks.ppm` | double vector (Kx1) | ピーク位置 (ppm) |
| `nmrData.peaks.hz` | double vector (Kx1) | ピーク位置 (Hz) |
| `nmrData.peaks.height` | double vector (Kx1) | ピーク高さ |
| `nmrData.peaks.width` | double vector (Kx1) | ピーク幅 (ppm 単位の FWHM) |

> 将来: multiplicity 判定・RDKit 連携スコアリングの入力として拡張予定。
> `peaks.id` フィールドは 2D ピーク検出実装時に追加を検討する（`correlations.peak_idx_f2` との参照用、ADR-023）。

### 1.7 quant — qNMR 定量サブ構造体（M4 Phase 3 以降）

`nmr.processing.integrate` / `nmr.processing.quantify` / `nmr.processing.validateQuant` 実行後に設定される。

#### quant.regions — 積分領域

`nmr.processing.integrate` によって設定される struct array。

| フィールド | 型 | 説明 |
|---|---|---|
| `.ppm_start` | double | 積分開始 ppm |
| `.ppm_end` | double | 積分終了 ppm |
| `.integral` | double | 台形則数値積分値（実部、正値） |
| `.nH` | int | 積分水素数（デフォルト: 1） |
| `.label` | char | 領域ラベル（例: `'TMS'`, `'region_1'`） |

#### quant.reference — 内部標準情報

`nmr.processing.quantify` によって設定される struct。

| フィールド | 型 | 説明 |
|---|---|---|
| `.name` | char | 内部標準名称（例: `'DMSO2'`, `'TSP'`） |
| `.region_idx` | int | `quant.regions` のインデックス（1 始まり） |
| `.nH` | int | 内部標準の積分水素数 |
| `.mw` | double | 分子量 (g/mol) |
| `.purity` | double | 内部標準純度 (0–1) |
| `.mass_mg` | double | 秤量質量 (mg) |

#### quant.results — 定量結果

`nmr.processing.quantify` によって設定される struct array（対象化合物数分）。

| フィールド | 型 | 説明 |
|---|---|---|
| `.name` | char | 化合物名称 |
| `.purity` | double | 算出純度 (0–1) |
| `.purity_pct` | double | 算出純度 (%, = purity × 100) |
| `.integral_ratio` | double | I_x / I_std |

**定量式 (ICH Q2 内部標準法)**:

$$P_x = \frac{I_x}{I_{std}} \times \frac{N_{std}}{N_x} \times \frac{M_x}{M_{std}} \times \frac{m_{std}}{m_x} \times P_{std}$$

$I$ = 積分値、$N$ = 水素数、$M$ = 分子量、$m$ = 秤量質量、$P$ = 純度。

#### quant.method — 定量手法

| 値 | 説明 |
|---|---|
| `'internal_standard'` | 内部標準法（M4 Phase 3 実装済み） |
| `'ERETIC'` | ERETIC 法（M5 以降） |
| `'PULCON'` | PULCON 法（M5 以降） |

#### quant.validation — バリデーション状態

`nmr.processing.validateQuant` によって設定される struct。

| フィールド | 型 | 説明 |
|---|---|---|
| `.status` | char | `'safe'` / `'warning'` / `'critical'` / `'unchecked'` |
| `.messages` | cellstr | 各チェック結果メッセージ |
| `.d1` | double | 使用した繰り返し待ち時間 (s)、不明時 NaN |
| `.t1max` | double | 使用した最長 T1 (s)、不明時 NaN |
| `.snr` | double | 使用した S/N 値、不明時 NaN |

**信号機インジケータ基準 (ICH Q2)**:

| ステータス | 条件 | 表示色 |
|---|---|---|
| `safe` | $d_1 \ge 7T_1$ かつ $S/N \ge 200$ | 緑 |
| `warning` | $5T_1 \le d_1 < 7T_1$ または $50 \le S/N < 200$ | 黄 |
| `critical` | $d_1 < 5T_1$ または $S/N < 50$ | 赤 |
| `unchecked` | d1 または T1 が不明 | 灰 |

> 総合ステータスは `critical > warning > unchecked > safe` の優先順位で決定される。

### 1.8 ml — ML 解析サブ構造体（M5 L3）

`nmr.ml.attachMl(nmrData, mlData)` で設定される。フィールドはすべてオプション。

| フィールド | 型 | 説明 |
|---|---|---|
| `nmrData.ml.label` | categorical (1×1) | グループラベル。`attachMl` で char/string も自動変換 |
| `nmrData.ml.features` | struct | 特徴量抽出結果 |
| `nmrData.ml.features.row` | double vector | このサンプルの特徴量ベクトル（`toTable`/`buildFeatureMatrix` の 1 行分） |
| `nmrData.ml.features.ppm` | double vector | 特徴量に対応する ppm 軸（降順） |
| `nmrData.ml.features.method` | char | `'interpolation'`（`toTable`）または `'binning'`（`buildFeatureMatrix`） |
| `nmrData.ml.features.options` | struct | 使用した前処理オプション（table `UserData` から転写） |
| `nmrData.ml.features.timestamp` | char | 特徴量抽出日時 |
| `nmrData.ml.pca_score` | double vector (1×nComp) | PCA スコア。`runPCA` のバッチ結果から該当行を転写 |
| `nmrData.ml.plsda_score` | double vector (1×nComp) | PLS-DA スコア。同上 |
| `nmrData.ml.pred_class` | categorical (1×1) | PLS-DA 予測クラス。`attachMl` で char/string も自動変換 |
| `nmrData.ml.timestamp` | char | `attachMl` 最終実行日時 (`'yyyy-mm-dd HH:MM:SS'`) |

> `toTable`/`buildFeatureMatrix`/`runPCA`/`runPLSDA` は nmrData を変更しない純粋関数（ADR-016〜018）。
> バッチ解析結果を個別サンプルの `nmrData` に記録する際は `attachMl` を使用する。
> 列ベクトルを渡した場合、`pca_score` / `plsda_score` は自動的に行ベクトル (1×nComp) に変換される。

### 1.9 relax — 緩和フィッティングサブ構造体（M5 L3）

`nmr.relax.attachRelax(nmrData, relaxResult)` で設定される struct array。
複数の実験タイプを累積追加可能（例: T1_IR と T2_CPMG を両方格納）。

| フィールド | 型 | 説明 |
|---|---|---|
| `nmrData.relax(k)` | struct | 緩和実験 k のフィット結果（`fitRelaxation` 出力と同一構造） |
| `nmrData.relax(k).experiment` | char | `'T1_IR'`, `'T1_SR'`, `'T2_CPMG'` |
| `nmrData.relax(k).delays` | double vector (N×1) | 遅延時間 (s) |
| `nmrData.relax(k).nRegions` | int | フィットした積分領域数 M |
| `nmrData.relax(k).nPoints` | int | データ点数 N |
| `nmrData.relax(k).model` | char | モデル式文字列 |
| `nmrData.relax(k).fitOptions` | struct | 使用したフィットオプション |
| `nmrData.relax(k).timestamp` | char | `fitRelaxation` 実行日時 |
| `nmrData.relax(k).fits(m)` | struct array | 各積分領域のフィット結果（`fitRelaxation` `.fits` フィールドと同一） |
| `nmrData.relax(k).fits(m).T_value` | double | フィットした T1 または T2 (s) |
| `nmrData.relax(k).fits(m).T_ci` | 1×2 double | 95% CI [下限 上限] |
| `nmrData.relax(k).fits(m).M0` | double | 漸近値 |
| `nmrData.relax(k).fits(m).M0_ci` | 1×2 double | 95% CI |
| `nmrData.relax(k).fits(m).c` | double | 係数（T1_IR のみ、他は NaN） |
| `nmrData.relax(k).fits(m).c_ci` | 1×2 double | 95% CI（T1_IR のみ、他は [NaN NaN]） |
| `nmrData.relax(k).fits(m).r_squared` | double | 決定係数 R² |
| `nmrData.relax(k).fits(m).rmse` | double | RMSE |
| `nmrData.relax(k).fits(m).converged` | logical | 収束フラグ |

> `fitRelaxation` は `nmrData` を受け取らない純粋関数（ADR-019）。
> `attachRelax` が必須フィールド (`experiment`, `delays`, `fits`) の存在を検証してから追加する。
> `nmrData.relax` が未設定の場合は `relax(1) = result` で新規作成、設定済みの場合は末尾に append する。

使用例:
```matlab
r1 = nmr.relax.fitRelaxation(delays, intensities, 'T1_IR');
nmrData = nmr.relax.attachRelax(nmrData, r1);

r2 = nmr.relax.fitRelaxation(te, ints, 'T2_CPMG');
nmrData = nmr.relax.attachRelax(nmrData, r2);
fprintf('T1 = %.3f s, T2 = %.3f s\n', ...
        nmrData.relax(1).fits(1).T_value, ...
        nmrData.relax(2).fits(1).T_value);
```

### 1.10 correlations — 2D 相関データ予約構造（ADR-023）

2D クロスピーク検出（将来実装）の出力先として予約する struct array。
**本セクションは構造定義のみであり、実装は別マイルストーンで行う。**

| フィールド | 型 | 説明 |
|---|---|---|
| `nmrData.correlations(k).peak_idx_f2` | int | F2 ピークインデックス（`peaks` 配列参照） |
| `nmrData.correlations(k).peak_idx_f1` | int | F1 ピークインデックス |
| `nmrData.correlations(k).ppm_f2` | double | F2 ppm 座標 |
| `nmrData.correlations(k).ppm_f1` | double | F1 ppm 座標 |
| `nmrData.correlations(k).intensity` | double | クロスピーク強度 |
| `nmrData.correlations(k).type` | char | 実験タイプ: `'COSY'`, `'HSQC'`, `'HMBC'`, `'NOESY'`, `'TOCSY'` |
| `nmrData.correlations(k).semantic_tag` | char | 意味ラベル: `'H-H_bond'`, `'H-C_1bond'`, `'H-C_longrange'`, `'H-H_spatial'` |
| `nmrData.correlations(k).confidence` | double | 信頼度 (0–1) |

> 実験タイプ → 意味タグのマッピング表および設計根拠は ADR-023 を参照。

### 1.11 assignments — 帰属データ予約（ADR-023）

**フィールド名のみ予約。構造定義は帰属機能の ADR 起票時に確定する。**

- `nmrData.assignments` を将来の帰属格納先として予約
- 想定最小構造: `peak_id`, `atom_label` (char), `source` (`'manual'` / `'external'`)
- 自動帰属は本プロジェクトのスコープ外（ADR-011 rev.2）

---

## 2. 2D データの行列規約

### 軸方向の定義

```
nmrData.raw.fid : (N x M) 行列
  N = F2 方向（直接検出次元）のデータ点数 = params.npts
  M = F1 方向（間接検出次元）のインクリメント数 = params.npts_f1

列 → F1 インクリメント (t1_1, t1_2, ..., t1_M)
行 → F2 時間軸データポイント
```

### 1D データの統一表現

1D データは (N x 1) 行列として格納する。これにより処理ロジック（窓関数、FFT 等）を 1D/2D で共通化できる。

```matlab
% 1D: raw.fid は (32768 x 1), raw.dim = 1
% 2D: raw.fid は (2048 x 256), raw.dim = 2
%
% 処理関数は列ごとに適用:
%   processedFid = applyWindow(nmrData.raw.fid, windowFunc);
%   → 各列に対して窓関数を適用
```

---

## 3. 軸計算の共通式

> 軸計算は `nmr.util.calcAxes(nmrData)` で一元管理する。この関数は冪等（何度呼んでも同じ結果）であり、
> `params` から毎回再計算する。`ref_ppm` 変更時はデータ配列 (`spec.data`) をシフトせず、軸ベクトルのみ更新する（非破壊管理）。

### ppm 軸（F2 方向）
```matlab
hz  = linspace(sw_hz/2, -sw_hz/2, npts);
ppm = hz / bf + ref_ppm;
```

### ppm 軸（F1 方向、2D のみ）
```matlab
hz_f1  = linspace(params.sw_hz_f1/2, -params.sw_hz_f1/2, params.npts_f1);
ppm_f1 = hz_f1 / params.bf_f1 + params.ref_ppm_f1;  % ref_ppm_f1 初期値 0
```

### 時間軸
```matlab
at   = npts / sw_hz;           % 取り込み時間
time = linspace(0, at, npts);
```

### 化学シフト参照の適用
```matlab
% TMS ピーク位置を特定後:
nmrData.params.ref_ppm = measured_ppm - 0;  % TMS = 0 ppm
nmrData = nmr.util.calcAxes(nmrData);       % 軸のみ再計算、spec.data は不変
```

---

## 4. ベンダー別パラメータ対応表

| nmrData フィールド | Varian (procpar) | Bruker (acqus) | JEOL (.jdf) |
|---|---|---|---|
| `params.bf` | `sfrq` | `##$BF1` | ヘッダータグ |
| `params.sw_hz` | `sw` (Hz) | `##$SW_h` (Hz) | ヘッダータグ |
| `params.npts` | `np / 2` | `##$TD / 2` | ヘッダータグ |
| `params.nucleus` | `tn` | `##$NUC1` | ヘッダータグ |
| `params.grpdly` | N/A | `##$GRPDLY` | N/A |
| `params.at` | `at` | `##$TD / (2 * ##$SW_h)` | 算出 |
| `params.ref_ppm` | `rfl`/`rfp` から算出 | `##$SR` から算出 | ヘッダータグ |
| `info.experiment` | `seqfil` | `##$PULPROG` | 実験名タグ |

> **注意**: Varian の `np` は real+imaginary の合計点数なので、複素数点数は `np/2`。  
> Bruker の `TD` も同様に `TD/2` が複素数点数。

---

## 5. Varian fid バイナリ仕様

### 5.1 全体構造

```
ファイルヘッダ (32 bytes)
├─ nblocks    (int32)  ブロック数
├─ ntraces    (int32)  トレース数/ブロック
├─ np         (int32)  データ点数（real+imag）
├─ ebytes     (int32)  要素バイト数 (4=float32/int32, 8=float64)
├─ tbytes     (int32)  トレースバイト数
├─ bbytes     (int32)  ブロックバイト数
├─ vers_id    (int16)  バージョン
├─ status     (int16)  ステータスビット ← 重要：データ型判定に使用
└─ nbheaders  (int32)  ブロックヘッダ数

[ブロック n] × nblocks 回繰り返し
  ├─ ブロックヘッダ (28 bytes)
  │   ├─ scale      (int16)
  │   ├─ status     (int16)
  │   ├─ index      (int16)
  │   ├─ mode       (int16)
  │   ├─ ctcount    (int32)
  │   ├─ lpval      (float32)
  │   ├─ rpval      (float32)
  │   ├─ lvl        (float32)
  │   └─ tlt        (float32)
  └─ データ部: np 個の値 (Big-endian / ieee-be)
      → real, imag, real, imag, ... のインターリーブ
```

### 5.2 ファイルヘッダ status ビットフィールド

`status` (int16) のビット構成でデータ型を判定する：

| ビット | マスク | 意味 |
|---|---|---|
| bit 0 | `0x01` | 0 = データなし, 1 = データあり |
| bit 1 | `0x02` | 0 = スペクトル, 1 = FID |
| bit 2 | `0x04` | 0 = 整数型, 1 = 浮動小数点型 |
| bit 3 | `0x08` | 0 = int16, 1 = int32（bit 2 が 0 のとき有効） |
| bit 4 | `0x10` | 0 = float32, 1 = float64（bit 2 が 1 のとき有効） → (ebytes で追加確認) |
| bit 6 | `0x40` | ハイパーコンプレックス（2D 等） |

**データ型判定ロジック:**
```matlab
if bitand(status, 0x04)    % bit 2: float
    if ebytes == 8
        dtype = 'float64';
    else
        dtype = 'float32';
    end
else                        % integer
    if bitand(status, 0x08)  % bit 3: 32-bit int
        dtype = 'int32';
    else
        dtype = 'int16';
    end
end
```

> **重要**: 古い Varian 装置は int16/int32 の整数データを出力する場合がある。
> 読み込み後に `double()` で浮動小数点に変換し、`scale` を適用すること。

---

## 6. Bruker デジタルフィルタ補正

Bruker 装置はデジタルフィルタによる群遅延 (GRPDLY) が FID に含まれる。
これを補正しないとスペクトルのベースラインがうねる。

**実装方式: 時間領域循環シフト** (ADR-002 採用)

```matlab
function [fidOut, corrected] = correctGrpdly(fidIn, grpdly)
    if grpdly <= 0
        fidOut = fidIn; corrected = false; return;
    end
    shift  = round(grpdly);
    fidOut = fidIn([shift+1:end, 1:shift]);   % 左循環シフト
    fidOut(end-shift+1:end) = 0;              % 巻き戻し部分をゼロ埋め
    corrected = true;
end
```

> **注**: 小数部位相補正 (`grpdly - round(grpdly)`) は M3.7 P04 で評価済み。整数シフトのみで十分と判定 (max residual error 0.044° << noise floor)。ADR-002 補足参照。
> 2D データでは `correctGrpdly2D` が各 F2 行に同じシフトを適用する。

---

## 7. 処理アルゴリズムのToolbox活用方針

以下の Toolbox 関数をフル活用する前提で設計する：

| 用途 | Toolbox | 関数 |
|---|---|---|
| 窓関数 | Signal Processing | `hamming`, `gausswin`, `kaiser` 等 |
| ピーク検出 | Signal Processing | `findpeaks` |
| ベースライン推定 | Signal Processing | `msbackadj`（検討） |
| カーブフィッティング | Curve Fitting | `fit` (Lorentzian/Gaussian モデル) |
| 平滑化 | Curve Fitting | `smooth` |

### Exponential Multiplication (EM) の実装例
```matlab
function fid = applyEM(fid, lb, sw_hz)
    npts = size(fid, 1);
    t = (0:npts-1)' / sw_hz;
    em = exp(-pi * lb * t);
    fid = fid .* em;  % 列ごとにブロードキャストされる (1D/2D 共通)
end
```

---

## 8. 検証基準

パーサーの出力が本仕様に準拠していることの検証：

1. **必須フィールド完備**: `raw.fid`, `raw.dim`, `raw.time`, `params.bf`, `params.sw_hz`, `params.npts`, `params.nucleus`, `params.ref_ppm`, `proc.isFT`, `proc.isPhased`, `info.vendor`, `info.source_path` が存在
2. **型チェック**: `raw.fid` が complex double、`params.bf` が正値 double
3. **次元チェック**: `raw.dim == 1` なら `size(raw.fid, 2) == 1`、`raw.dim == 2` なら `size(raw.fid, 2) > 1`
4. **ppm 範囲妥当性**: `sw_hz / bf` が核種に対して合理的な範囲（1H: ~20ppm, 13C: ~300ppm）
5. **データ点数一致**: `size(raw.fid, 1) == params.npts`
6. **処理状態初期値**: パーサー出力時点で `proc.isFT == false`, `proc.isPhased == false`
