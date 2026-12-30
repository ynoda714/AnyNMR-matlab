[← README](README.ja.md) | 🇬🇧 [English](../algorithm_guide.md)

# Algorithm Guide — AnyNMR

> 各関数のアルゴリズム根拠・数学的定義・テスト検証戦略。  
> 関数シグネチャ・オプション一覧 → [function_reference.ja.md](function_reference.ja.md)

**本ドキュメントの役割**: ソースコードの「なぜそう動くか」を記述する。
テスト関数がどのような合成データでどの閾値を使い何を検証しているかの科学的根拠もここに集約する。
「使い方」は `function_reference.ja.md` を参照のこと。

---

## 目次

1. [処理パイプライン概観](#1-処理パイプライン概観)
2. [nmr.io — データ読込・エクスポート](#2-nmrio--データ読込エクスポート)
3. [nmr.processing — スペクトル処理](#3-nmrprocessing--スペクトル処理)
4. [nmr.visualization — 可視化](#4-nmrvisualization--可視化)
5. [nmr.ml — 多変量解析](#5-nmrml--多変量解析)
6. [nmr.relax — 緩和解析](#6-nmrrelax--緩和解析)
7. [nmr.util — ユーティリティ](#7-nmrutil--ユーティリティ)
8. [nmr.pipeline — オーケストレーション](#8-nmrpipeline--オーケストレーション)
9. [付録: 許容差一覧・合成データテンプレート](#9-付録)

---

## 1. 処理パイプライン概観

```
            ┌────────────────────────────────────────────────┐
            │           nmr.io (入力正規化)                    │
  vendor    │  loadBruker / loadVarian / loadJeol             │
  data ────→│  loadJcampDx / loadNmrMl                        │───→ nmrData
            │  validateNmrData (必須フィールド検証)            │
            └────────────────────────────────────────────────┘
                                    │
                     ┌──────────────┼──────────────┐
                     ▼              ▼              ▼
              applyWindow       zeroFill     calibrateReference
              (窓関数)        (ゼロ充填)       (ppm校正)
                     │              │              │
                     └──────┬───────┘              │
                            ▼                      │
                     doFFT / doFFT2D               │
                     (フーリエ変換)                  │
                            │                      │
                     ┌──────┴──────┐               │
                     ▼             ▼               │
               autoPhase     correctPhase          │
              (自動位相)     (手動位相)              │
                     │             │               │
                     └──────┬──────┘               │
                            ▼                      │
                    correctBaseline  ◄─────────────┘
                    (ベースライン補正)
                            │
              ┌─────────────┼─────────────┐
              ▼             ▼             ▼
         pickPeaks    estimateSNR    integrate
         (ピーク検出)  (SNR推定)     (積分)
              │                          │
              ▼                          ▼
          fitPeaks                   quantify
         (ピークフィット)            (qNMR定量)
              │                          │
              ▼                          ▼
       estimateT2starFid          validateQuant
         (T2*推定)                (定量条件検証)
```

**設計原則**:
- 各関数は `nmrData` を受け取り `nmrData` を返す (パイプライン合成可能)
- `raw.fid` は全処理を通じて不変 (非破壊処理)
- `spec.data` は常に複素数保持。`real()` は描画/エクスポート時のみ
- `proc.history` に全操作を逐次記録 (operation, params, timestamp)

---

## 2. nmr.io — データ読込・エクスポート

### 2.1 loadBruker

**目的**: Bruker TopSpin 実験フォルダ (`acqus` + `fid`/`ser`) から `nmrData` を構築する。

**アルゴリズム**:
1. `acqus` テキストファイルを行単位パースし、`##$KEY= value` 形式からパラメータ抽出
2. `fid` (1D) または `ser` (2D) バイナリを読み込み。`BYTORDA` で byte order 判定
3. **デジタルフィルタ補正 (GRPDLY)**: Bruker DSP は FID 先頭に群遅延を挿入する。`round(GRPDLY)` 点だけ左シフトし、折り返した末尾をゼロにする:
   ```
   fid_corrected = circshift(fid_raw, -round(GRPDLY))
   fid_corrected(end-round(GRPDLY)+1:end) = 0
   ```
   丸めたシフト量が FID 長以上なら補正を省略する。`GRPDLY` が未定義、NaN、非正の場合は 0 とする。
4. 2D の場合: `acqu2s` から F1 パラメータ取得。`FnMODE` で変調方式を記録
5. **DOSY 勾配配列読込**: 2D 読込時に `difflist` があれば各行を数値として読む。空のリストでは `raw.grad` を設定しない:
   - 単位判定: `difflist` は G/cm 単位 → `× 0.01` で T/m 変換して `raw.grad` に設定
   - `acqus` の `P[30]`/`1e6` (s) → `params.dosy_delta` (small δ)
   - `acqus` の `D[20]` (s) → `params.dosy_Delta` (big Δ)
   - `raw.dim = 2` (pseudo-2D)。`raw.fid` は `[nF2 × nGrad]` complex matrix

**パーサー契約**: 出力 `raw.fid` は「FFT に直接投入可能なクリーン FID」。GRPDLY 補正はパーサー内で完結。

**テスト検証 (TestLoadBruker, TestLoadBrukerDOSY, TestReproduction)**:
- 構造テスト: 必須フィールド存在・型チェック
- 値テスト: 合成データに書き込んだ値と `params.bf`, `params.sw_hz`, `params.npts` が一致
- GRPDLY 補正テスト: 左シフト後の FID が、遅延のない基準の FID と一致 (AbsTol = $10^{-10}$)
- Reproduction テスト: 10 実データのフルパイプライン通過 (ピーク ppm 位置検証)
- **DOSY テスト (TestLoadBrukerDOSY)**:
  - `raw.grad` 設定・型 (double)・nGrad 一致・単調増加順序保持
  - `params.dosy_delta`/`params.dosy_Delta` 設定・`dosy_Delta > dosy_delta` 物理的制約
  - `params.bf > 0`・`info.experiment` 値確認 (e.g. `'ledbpgp2s'`)
  - 合成データ (`generateSyntheticBrukerDOSY`) で入力値と一致

### 2.2 loadVarian

**目的**: Varian/Agilent `.fid` フォルダ (`procpar` + `fid`) から `nmrData` を構築する。

**アルゴリズム**:
1. `procpar` テキストファイルをパース。Varian 独自の 3 行形式 (パラメータ名・値型・値)
2. `fid` バイナリ読込: ファイルヘッダ (32B) → ブロックヘッダ (28B) → データ。`status` ビットフラグで float32/int16/int32 を判定（浮動小数点フラグがあり `ebytes == 8` なら float64）
3. 2D の場合: ブロック数 = `nblocks` (= F1 点数) として各ブロックを列に配置
4. **2D F1 核種判定**: ¹⁵N ヘテロ核実験を正しく扱うため、以下の 2 段階で F1 核種・基本周波数を決定する:
   - まず `dn2`/`dfrq2` が存在し `dfrq2/sfrq` が ¹⁵N ジャイロ磁気比範囲 (0.096–0.107) に収まるか検査する (`is15N_f1` フラグ)。¹⁵N のジャイロ磁気比は ¹H の約 10.13% ($\gamma_{15N}/\gamma_{1H} \approx -2.712/26.752 \approx 0.1013$)。許容幅 ±5% で範囲を 0.096–0.107 とした。
   - `is15N_f1=true` なら `nucleus_f1 = normalizeNucleus(dn2)`, `bf_f1 = dfrq2` とする (¹H-¹⁵N HSQC の場合)。
   - `is15N_f1=false` なら従来通り `dn`/`dfrq` を参照 (¹H-¹³C HSQC 等のホモ/¹³C ヘテロ核実験)。
   - この分岐が必要な理由: Varian ¹H-¹⁵N HSQC では `dn=C13` (幅広デカップラー) が設定されており、`dn` のみを参照すると `nucleus_f1='13C'` と誤判定される。
5. `d1` と `pw` があれば `params` に設定。`pw` と正の `pw90` があれば `params.flip_angle = pw / pw90 * 90` とする
6. **DOSY 勾配配列読込**: `procpar.array` フィールドに `"gzlvl1"` が含まれる場合 (`isVarianDOSY` ヘルパー) DOSY として認識し、通常の 2D 分類と block-summing を無効化する。
   - `gzlvl1` DAC 値配列 × `DAC_to_G` (G/(cm·DAC)) × 0.01 (G/cm → T/m) → `raw.grad` (T/m)
   - `procpar.gt1` (s) → `params.dosy_delta` (小 δ)
   - `procpar.del` (s) → `params.dosy_Delta` (大 Δ)
   - `raw.dim = 2` (pseudo-2D)。`raw.nblocks` はファイルヘッダから取得し、`gzlvl1` の値の数と異なる場合は警告して値を使う
   - `validateNmrData`: `raw.grad` 存在時は F1 パラメータ要件をスキップ (`isDosyPseudo2D` 例外)

**テスト検証 (TestLoadVarian, TestLoadVarian2D, TestLoadVarianDOSY, TestReproduction)**:
- 構造テスト: 全必須フィールドの存在・型検証
- 値テスト: 合成データに書き込んだ bf, sw_hz, nucleus と一致
- ¹⁵N 検出テスト (`TestLoadVarian2D.test15NF1Detection`): 合成 Varian 2D with `dn2=N15`, `dfrq2=81.05`(`dfrq2/sfrq=0.1013`) → `nucleus_f1='15N'`, `bf_f1=81.05` を検証
- 誤検出なしテスト (`TestLoadVarian2D.test15NNotFalsePositive`): `dn=C13`, `dfrq=150.9`(`dfrq/sfrq=0.25`, ¹³C 範囲) → `is15N_f1=false` で `nucleus_f1='13C'` になることを検証
- Smoke テスト: Varian 1H/13C/19F 実データ + BMRB ¹⁵N-HSQC (TD005, 800MHz) でパイプライン通過・ピーク検出
- **DOSY テスト (TestLoadVarianDOSY)**:
  - `raw.grad` 設定 (T/m)・型 (double)・nGrad 一致・単調増加順序保持
  - `params.dosy_delta`/`params.dosy_Delta` 設定・`dosy_Delta > dosy_delta` 物理的制約
  - `params.bf == sfrq`・`params.nucleus == '1H'`・`params.sw_hz > 0` (DOSY アタッチによる非破壊性確認)
  - `info.source_path` 存在・`raw.nblocks == nGrad` 一貫性
  - 合成データ (`generateSyntheticVarianDOSY`) で nGrad 8/16/32 パラメータ化テスト
- **³¹P 核種テスト (TestLoadVarian)**:
  - `testP31NucleusNormalized`: procpar `tn=P31` → `params.nucleus='31P'` の正規化を確認 (regex token-swap `^([A-Za-z]+)(\d+)$`)
  - `testP31BfMatchesSfrq`: bf = sfrq (AbsTol=1e-6 MHz、¹H `testObservationFrequency` と同水準)
  - `testP31SwHz`: sw_hz = procpar sw (AbsTol=1e-6 Hz)
  - `testP31Npts`: npts = npComplex (整数一致)
  - `testP31Int32FidIsComplex`: nucleus='P31' + dtype='int32' でも complex double を返すこと
  - `testP31Int32FidNoNan`: int32 ³¹P FID に NaN/Inf がないこと (MTBLS123 回帰)
  - `testP31PpmAxisRange`: FFT 後 ppm 軸幅 = sw_hz/bf (RelTol=1e-4)。想定 ppm 範囲 ≈62 ppm (242.87 MHz で 15 kHz)

### 2.3 loadJeol

**目的**: JEOL Delta `.jdf` バイナリファイルから `nmrData` を構築する。

**アルゴリズム**:
1. マジックバイト `JEOL.NMR` (8B) を検証
2. エンディアン判定 (offset 8): 1 = little-endian, 0 = big-endian。固定ヘッダは big-endian で、パラメータ表とデータ領域はこのバイトに従う
3. パラメータ表 (位置は固定ヘッダにある) を名前で読む: 搬送波周波数 `X_FREQ`、核種 `X_DOMAIN`、スペクトル幅 `X_SWEEP`。`X_SWEEP` は標本化の幅で、`X_SWEEP_CLIPPED` はそれより狭い表示の幅 (デジタルフィルタ使用時は 1/1.25) であり標本化周波数ではない。表の無いファイルは名前付きブロックの走査で読む
4. 核種文字列の正規化: JEOL 独自表記 (`proton`, `carbon` 等) → 標準表記 (`1H`, `13C`) に変換
5. **デジタルフィルタの群遅延** (1D・2D・arrayed 共通): パラメータ表から $D = \sum_i (o_i - 1) / \prod_{j \ge i} f_j / 2$ 点を計算する (`orders` = n o₁ … oₙ、`factors` = f₁ … fₙ)。FID を `round(D)` 点だけ左へシフトし、末尾をゼロにする。`params.grpdly` には端数を含む D を入れる。
   - `digital_filter` が `TRUE` でない: D = 0
   - パラメータ表や項目が無い、または値が読めない: D = 0 とし、警告 `nmr:io:loadJeol:filterUnknown` を出す
   - 丸めで残る端数は、スペクトル幅の全体で 360°·|D − round(D)| の 1 次の位相の傾きになる (D = 19.66 で約 122°)。1 次位相補正 (`ph1`) で取り除く
   - `proc.first_point_corr_skip` は FID をシフトしたときだけ true (1D・2D・arrayed 共通)。このとき直接観測の次元では、シフト後の先頭点を半分にしない (3.3 節)
   - パルスプログラムの説明文や FID の形は使わない
6. ppm 軸: パラメータ表の `X_OFFSET` (ppm) をスペクトルの中心として `ref_ppm` とする。表に無ければパルスプログラムの説明文の `x_offset` を使う。どちらも無ければキャリア周波数基準の軸となり、溶媒残留ピークによる校正が必要な場合がある
7. **旧 Delta フォーマット自動判定**: `bf_hz < 1e7`、`bf2_hz > 1`、`npts == 0`、`sw2_hz > 0`、`x_points_u32 > 0` の組み合わせで旧 Delta を検出。`y_offset` (MHz) → bf, `y_freq` (kHz) → sw_hz (単位換算)。`x_points` バイト値 = インクリメント数 (0-base) → `x_points + 1 = nF1`。`last_block_off + 64` をデータ開始オフセットとして採用。ヘッダの軸が (complex, complex) の 2D はこの判定から外し、平面として読む。名前付き項目の走査は項目名と次の項目の値を組み合わせることがあり、変換した HSQC がこの条件を満たすため
8. **arrayed FID 読込**: 旧フォーマット検出時は `buildJeolArrayed` で nF1 × nF2 float64 ブロックを読み取り、`raw.fid = (nF2 × nF1)` 複素行列として返す。`raw.dim = 1`、`raw.nblocks = nF1`
9. **DOSY 判定とグラジエント設定**: arrayed 実験の場合、`attachJeolDosyParams` ローカル関数を呼び出す。
   - `FIELD_STRENGTH` ブロック (64-byte named parameter) を走査して実験タグ (`t1ir`, `dosy`, `pfg` 等) を取得
   - `DIFF_DELTA`/`DIFF_BIGDELTA`/`GRAD_AMP`/`Z_GRAD` 等の DOSY 関連ブロックを検出
   - **companion ファイル優先**: JDF と同ディレクトリの `gradient_table.gdt/.gtb/.txt`、`gradients.txt`、`grad_table.txt` を検索し、1 行 1 値テキストとして読み込む。G/cm → T/m 変換 (×0.01)
   - companion ファイルが見つからない場合は `GRAD_AMP` ブロック値から線形ランプを生成 (fallback)
   - companion もヘッダ情報もない場合は `raw.grad` を設定しない (T1/T2 等の非 DOSY arrayed は影響を受けない)
   - `DIFF_DELTA`/`DIFF_BIGDELTA` ブロックがあれば `params.dosy_delta`/`params.dosy_Delta` を設定

**旧 Delta フォーマット判定条件** (全て成立時):

| 条件 | 理由 |
|---|---|
| `bf_hz < 1e7` (< 10 MHz) | `y_offset` が MHz 単位の BF を格納 (例: 500.1324) |
| `bf2_hz > 1` | `y_offset` が有効値として格納されている |
| `npts == 0` | 新フォーマットの `DATA_POINTS` が存在しない |
| `sw2_hz > 0` | `y_freq` に kHz 単位の SW が格納されている |
| `x_points_u32 > 0` | 配列インクリメントのフィールドが存在し正の値 |

#### 2D JEOL JDF 読込 (`buildJeol2D`)

JEOL Delta の 2D JDF は旧 Delta フォーマット (arrayed dim=1) とは別に `is2D=true` で検出され、`buildJeol2D` で処理される。

**2D JDF レイアウト** (arrayed データも同じ):
- 固定ヘッダに、次元数、データ形式、軸の型、各次元の格納点数、有効な最終点 (`data_offset_stop`。0 から数えるので、0 は有効点が 1 点) がある
- データ領域は組ごとに nF2 × nF1 の行列を 1 つ持ち、正方形の区画 (submatrix) に分けて格納する。区画の辺は `Two_D` が 32、`Small_Two_D` が 4。区画内でも区画の並びでも F2 が先に進む
- 組の数: (complex, complex) は 4 組 (エコー実部、エコー虚部、アンチエコー実部、アンチエコー虚部)。(real_complex, real_complex) と (complex, real) は 2 組 (実部、虚部)。それ以外は `nmr:io:loadJeol:unsupportedLayout` (処理済みスペクトル、3D データ)
- 処理済みの 1D スペクトル: 第 1 軸の単位が ppm か Hz (ヘッダの 33 バイト目の単位コードが `1a` か `0d`。FID は秒の `1c`)。`nmr:io:loadJeol:unsupportedProcessed` を出して読み込みを止める。測定した FID を読み込むこと
- データ型: float32 または float64 (ヘッダから)
- 全部の組に必要なバイト数がヘッダのデータ長を超える場合は、`nmr:io:loadJeol:truncatedData2D` を出して読み込みを止める

| 項目 | 内容 |
|---|---|
| **4 組** (HSQC、HMQC) | エコー列とアンチエコー列を交互に並べ、`fnmode_f1 = 'Echo-AntiEcho'` とする。実データの HSQC / HMQC で確認。位相感受型の NOESY / TOCSY は実データが無く未確認 |
| **2 組** (COSY、HMBC、絶対値表示の HMQC) | N 型: `fnmode_f1 = 'QF-N'` とし、`doFFT2D` が F1 の周波数の符号を反転する |
| **虚部の符号 (2D)** | 虚部の符号反転は 1D と同じ。`conj(fidMatrix)` で補正する |
| **群遅延** | 1D と同じ (上の手順 5)。F2 方向に適用する。シフトしたデータは `doFFT2D` が F2 の先頭点を半分にしない。F1 は通常どおり半分にする |
| **ppm の中心** | パラメータ表の `X_OFFSET`、`Y_OFFSET` (ppm) を `ref_ppm`、`ref_ppm_f1` とする |
| **F1 基本周波数** | パラメータ表の `Y_FREQ`。無い場合、同核は F2 の BF を使い WARN、異核はエラー |

**テスト検証 (TestLoadJeol, TestLoadJeolArrayed, TestLoadJeol2D, TestReproduction)**:
- 構造テスト: 必須フィールド・ベンダー情報 (`info.vendor == 'JEOL'`)
- 値テスト: 合成 JDF ファイルで bf, sw_hz, npts を検証
- 核種正規化テスト: `proton` → `1H`, `CARBON` → `13C`, `FLUORINE` → `19F` 等
- ppm 軸キャリブレーション精度
- **群遅延の検査** (`TestLoadJeolAxis`): `2 54 73` と `8 2` で 19.66、シフト 20 点。フィルタ無効は 0。項目が無い・読めないときは 0 と警告。パルスプログラムの説明文や、後ろにある FID の最大値では値が変わらないこと。この規則は手元の FID と JEOL Delta の処理結果 2179 組で比較した。処理結果のファイルに記録された装置の 1 次位相を差し引くと、¹H・¹³C・¹⁹F・³¹P の遅延は中央値で 0.02 点以内で一致した
- **arrayed テスト** (`TestLoadJeolArrayed`): 実データ (`Bruker_Tir-1.jdf`, T1 IR 旧 Delta) で dim/fid形状/nblocks/bf/sw/nucleus/vendor/isFT/npts/raw.time形状/params.nblocks一致 を検証。DOSY テスト: T1 IR では `raw.grad` が未設定であること、companion ファイル存在時は `raw.grad` が設定されること、G/cm→T/m 変換 (×0.01)、グラジエント数不一致時の警告のみ (エラーなし)。実データ不在時は全件 `assumeTrue` でスキップ
- **JEOL 2D テスト** (`TestLoadJeol2D`):
  - 合成データテスト: dim=2 確認、FID サイズ・複素数確認、FID 物理妥当性 (RMS 閾値)、F2/F1 パラメータ値 (bf/sw_hz/npts/nucleus)、時間軸存在確認、fnmode_f1='QF-N' 確認、dtype_2d フィールド記録確認 (float32/float64 両方向)
- **位置の検査** (`TestLoadJeolAxis`): 区画格納の合成データ (2 組と 4 組) で、信号が指定した (F2, F1) の 25 Hz 以内に出ること。未対応の配置のエラー、群遅延 19.66、実データの COSY で強い信号が対角線上にあること、実データの arrayed が反転回復の強度変化になること、旧形式の条件を満たす (complex, complex) の平面が 2D のままであること ((real_complex, real_complex) は arrayed のまま)
  - 回帰テスト: float64 2D JDF で NaN 発生なし・dtype 記録確認; float32 でも dtype 記録確認
  - **共役効果テスト**: `nativeSign=true` で生成した合成 2D JDF (JEOL 機器の虚部反転規約を再現) をロードして `doFFT2D` を実行し、F1 ピークが +f1Sig Hz に現れることを確認。共役補正がない場合はピークが -f1Sig Hz に反転する
  - **Y_OFFSET 省略ホモ核フォールバックテスト**: Y_OFFSET ブロックを含まない合成 JDF で `bf_f1 == bf` および `nucleus_f1 == nucleus` を確認
  - 実データ smoke テスト: 実 JEOL COSY/HSQC (Rutin 400 MHz) で bf/bf_f1/nucleus/npts/npts_f1 を実測値と照合 (実データ不在時は assumeFail でスキップ)

### 2.4 loadJcampDx

**目的**: JCAMP-DX 5.01 テキストファイル (.jdx / .dx) から `nmrData` を構築する。

**アルゴリズム**:
1. LDR (Labelled Data Record: `##KEY= value`) を行単位で抽出
2. `DATA TYPE` で分岐: `NMR FID` → `raw.fid` / `NMR SPECTRUM` → `spec.data` + `proc.isFT=true`
3. `XYDATA` デコード:
   - **AFFN**: 空白/カンマ区切り数値の直接パース
   - **ASDF** (SQZ/DIF/DUP 圧縮): 実装された文字テーブルでデコード
     - SQZ: `@`=0, `A-I`=1-9 (正), `a-i`=1-9 (負)
     - DIF: `J-R`=1-9 (正差分), `j-r`=1-9 (負差分)
     - DUP: `S`=1, `T`=2, `U`=3, `V`=4, `W`=5, `X`=6, `Y`=7, `Z`=8, `s`=9。後ろに数字が続く場合は複数桁。直前の値または差分を含む合計回数
4. **NTUPLES**: `NTUPLES` LDR で開始し、`DATA TABLE` 内の変数記号でページを判定して複素データを再合成する。`DATA CLASS` は情報扱い
   - R ページ (`DATA TABLE` の記号 R) → 実部ベクトル
   - I ページ (`DATA TABLE` の記号 I) → 虚部ベクトル（省略可能）
   - `##FACTOR=` の変数別スケーリングを各ページに個別適用
   - 軸パラメータは `##FIRST=`, `##LAST=`, `##FACTOR=` の INDEPENDENT 変数カラムから導出
   - FID モード: `complex(reVec, imVec)` → `raw.fid`
   - SPECTRUM モード: `complex(reVec, imVec)` → `spec.data`
   - 降順 ppm 保証: X軸が昇順の場合は `flip` して降順にそろえる (SPECTRUM のみ)

**参考文献**: Davies, A. N. & Lampen, P. (1993). *Appl. Spectrosc.* 47, 1093-1099.

**テスト検証 (TestLoadJcampDx)**:
- 合成データテスト: AFFN FID/Spectrum, ASDF SQZ/DIF/DUP, XUNITS=HZ, 核種抽出, エラー系
  - NTuple FID: 基本読込・複素数検証・FACTOR スケーリング
  - NTuple SPECTRUM: 基本読込・複素 spec.data
- Smoke テスト: IUPAC 公式テストデータ 8 ファイル
  - TESTFID.DX — ISAS ¹³C NTuple FID (R+I 2 ページ, ASDF)
  - BRUKNTUP.DX — Bruker ¹³C NTuple SPECTRUM (R+I 2 ページ)
  - TESTNTUP.DX — ISAS ¹³C NTuple SPECTRUM (R+I 2 ページ)
- NMRShiftDB2 実データ: `.jcamp` ピークテーブル形式のスペクトル入力モード検証

### 2.5 loadNmrMl

**目的**: nmrML XML ファイルから `nmrData` を構築する。

**アルゴリズム**:
1. `xmlread` で DOM ツリー構築
2. `<fidData>` (FID) または `<spectrumData>` (スペクトル) 要素を検出
3. Base64 デコード → IEEE 754 バイナリ変換:
   - Complex128: 16 バイト/点 (double real + double imag)
   - Complex64: 8 バイト/点 (single real + single imag)
4. 核種は `acquisitionNucleus` の ChEBI 番号から決める (`CHEBI_36928` → `13C`。旧版の AnyNMR が書いた `NMR:100071x` も読む)。当てはまらなければ `name`。群遅延が補正されていない FID には警告 `nmr:io:loadNmrMl:groupDelayNotCorrected` を出す。nmrML では補正しない

**テスト検証 (TestLoadNmrMl)**:
- 合成データテスト: Complex128/64 FID, CV nucleus mapping, raw.time 検証, エラー系
- Smoke テスト: nmrML example の Varian または Bruker 生データを各パーサーで読み、別の合成 nmrML ファイルを `loadNmrMl` で読む

### 2.6 validateNmrData

**目的**: `nmrData` 構造体が[仕様](function_reference.ja.md#nmrdata-の構造)に適合することを検証する。

**アルゴリズム**: 階層的フィールド検証
1. `raw`、`params`、`proc`、`info` の必須フィールドを確認。スペクトル入力モードでは `spec.data` と `spec.ppm` も必須
2. FID の double、処理フラグの logical など一部の型を検査
3. ppm 軸があれば方向を確認し、スペクトル入力モードでは `numel(spec.data)` と `params.npts` を比較
4. `proc.isFT == true` の場合、`raw.fid = []` を許容 (スペクトル入力モード)
5. `info.vendor` の許容値リスト (`'Bruker'`, `'Varian'`, `'JEOL'`, `'JCAMP-DX'`, `'nmrML'`)
6. ベンダーリスト+型チェック+フィールド存在の組み合わせ検証
7. `assignments` 存在時: 必須フィールド検証 (char または string 型)
8. **DOSY pseudo-2D 例外**: `raw.dim == 2` かつ `raw.grad` が存在・非空 (`isDosyPseudo2D = true`) の場合、`bf_f1`/`sw_hz_f1`/`npts_f1`/`nucleus_f1`/`fnmode_f1`/`ref_ppm_f1` の F1 パラメータ要件をスキップする。DOSY は pseudo-2D であり、F1 軸は ppm ではなくグラジエント強度に対応するため。

**テスト検証 (TestValidateNmrData)**:
- 複数の核種の有効な Bruker データ、JCAMP-DX と nmrML ベンダーの受理
- スペクトル入力: 正常例、フィールド欠落、点数不一致
- 未知のベンダーと `orig_vendor` の型不正を拒否
- assignments: 有効な項目、フィールド欠落、型不正

### 2.7 exportJson

**目的**: `nmrData` のメタデータを JSON ファイルにエクスポートする。

**設計意図**: 大きなバイナリ配列 (`raw.fid`, `spec.data`, `info.orig_header`) はデフォルト除外し、人間可読なメタデータ中心の JSON を生成する。`'IncludeData'` オプションは実部を `spec.data` と `raw_fid_real`（`raw.fid` 由来）の配列として出力する。

**テスト検証 (TestExportJson)**:
- 正常出力: params/info/proc フィールドがJSON に含まれること
- IncludeData: 実部が `spec.data` と `raw_fid_real` の配列として出力されること
- correlations: 存在・不在・空 struct・複数エントリ・multiplicity 任意フィールド
- ファイル書込: テンポラリディレクトリへの実書込・再読込検証

### 2.8 exportJcampdx

**目的**: `nmrData` を JCAMP-DX 5.01 形式でエクスポートする。

**設計意図**: ベンダー非依存のオープンテキスト形式で NMR データを流通させる。FID (時間ドメイン) またはスペクトル (周波数ドメイン) のいずれかを出力。

**出力形式**:
- JCAMP-DX 5.01 準拠、AFFN (ASCII Free Format Numeric) エンコーディング
- FID モード: `##DATA TYPE= NMR FID`、実部/虚部インターリーブ出力。`NPOINTS = numel(raw.fid)`（複素点数）
- Spectrum モード: `##DATA TYPE= NMR SPECTRUM`、実部のみ。`NPOINTS = npts`
- `XFACTOR = 1.0`, `YFACTOR = 1.0` (スケーリングなし)
- UTF-8 テキスト出力

**テスト検証 (TestExportJcampdx)**:
- FID/Spectrum: ファイル生成、LDR フィールド (DATA TYPE/ORIGIN/OBSERVE FREQUENCY) 検証
- ラウンドトリップ: exportJcampdx → loadJcampDx でスペクトルの params (bf/nucleus/npts) 一致
- エラー: 2D データ拒否、不正ディレクトリ、非 struct 入力

### 2.9 exportNmrMl

**目的**: `nmrData` を nmrML 1.0 XML 形式でエクスポートする。

**設計意図**: MetaboLights などのリポジトリで使われる公開 XML 形式。AnyNMR が書き出すのはその一部 (下記)。Complex128 base64 エンコーディングで FID/スペクトルの完全なバイナリ表現を保持。

**出力形式**:
- nmrML 1.0 スキーマの一部を書く。XSD での検証はしていない
- FID モード: `<fidData>` 要素内に Complex128 (little-endian IEEE754) base64 エンコード
- Spectrum モード: `<spectrumList>` > `<spectrum1D>` > `<spectrumData>` に同形式で格納
- 核種 → ChEBI の項目: `1H` → `CHEBI_49637` (公式の nmrML の例と同じ)、`13C` → `CHEBI_36928`、`15N` → `CHEBI_36934`、`19F` → `CHEBI_36940`、`31P` → `CHEBI_37971`、`2H` → `CHEBI_29237`、`11B` → `CHEBI_52451`、`29Si` → `CHEBI_37974`。それ以外の核種は名前だけを書く
- スペクトルは先頭と末尾の ppm も保存するので、切り出した範囲がそのまま読み戻される
- `matlab.net.base64encode` で base64 変換

**テスト検証 (TestExportNmrMl)**:
- FID/Spectrum: ファイル生成、XML ヘッダ、fidData/spectrumData 要素存在、acquisition パラメータ、核種 accession
- ラウンドトリップ: exportNmrMl → loadNmrMl で params (bf/sw_hz/nucleus/npts) + データ (real/imag AbsTol 1e-10) 一致

### 2.10 loadAuto

**目的**: パス情報のみでベンダーを自動判定し、対応するパーサーに委譲する。アプリの標準の読み込み口。

**アルゴリズム**:
1. `nmr.util.detectVendor(dataPath)` を呼び出して vendor 文字列を取得
2. `switch lower(vendor)` で各パーサーに委譲:
   - `'bruker'`  → `nmr.io.loadBruker`
   - `'varian'`  → `nmr.io.loadVarian`
   - `'jeol'`    → `nmr.io.loadJeol`
   - `'jcamp-dx'` → `nmr.io.loadJcampDx`
   - `'nmrml'`  → `nmr.io.loadNmrMl`
3. 判定不能時 (`vendor == ''`) → `nmr:io:loadAuto:unknownVendor` エラー

**設計意図**: GUI は「どのベンダーか」を意識せず `loadAuto` だけを呼べばよい。ベンダー固有の Front-end ロジックを排除してコールバックをシンプルに保つ。全てのベンダー固有前処理は既存の `load<Vendor>` 内で完結するため (`detectVendor` が検出した情報は中間状態として保持しない)、この関数のコードパスはシンプルな分岐のみ。

**テスト検証 (TestLoadAuto)**:
- エラーケース: 空フォルダ (`detectedVendor == ''`) → `nmr:io:loadAuto:unknownVendor` 検出
- エラーケース: 存在しないパス → 同エラー
- エラーケース: 拡張子不明ファイル (`.xyz`) → 同エラー  
- ルーティング JCAMP-DX (`.jdx`): 合成 AFFN スペクトルで `info.vendor == 'JCAMP-DX'`, `proc.isFT == true` 確認
- ルーティング JCAMP-DX (`.dx`): 同上 (拡張子違いを確認)

---

## 3. nmr.processing — スペクトル処理

### 3.0 applyPreset

**目的**: 実験タイプ別の処理パイプラインを 1 行で一括適用するオーケストレーション関数。アルゴリズム自体は持たず、各処理関数に実験タイプ固有のパラメータを渡して順次呼び出す。

**パイプライン構成**:
- 1D: `applyWindow('em')` → `zeroFill` → `doFFT` → `autoPhase` → `correctBaseline` → `pickPeaks`
- 2D: `applyWindow('em')` → `zeroFill` → `doFFT2D` (位相・ベースライン・ピーク検出はスキップ)

**プリセット**: `standard_1H`, `water_suppressed_1H`, `standard_13C`, `high_res_1H`, `standard_19F`, `2D_homonuclear`, `2D_heteronuclear`。各プリセットのパラメータ詳細 → [preset_catalog.ja.md](preset_catalog.ja.md)

**自動スキップ**: `proc.isFT=true` なら pre-FFT ステップ（applyWindow/zeroFill/doFFT）を自動スキップ。`proc.isPhased=true` なら autoPhase を自動スキップ。`SkipPreFFT`/`SkipPhase` オプションで手動制御も可能。

**テスト検証 (TestApplyPreset)**:
- 1D プリセット: 標準 ¹H・水抑制 ¹H・¹³C・¹⁹F で `isFT`、標準 ¹H・水抑制 ¹H・¹³C で `isPhased` を確認。高分解能 ¹H では出力サイズを確認
- 2D プリセット: `isFT` を確認。位相補正はスキップされる
- 不明プリセット名 → `nmr:processing:applyPreset:unknownPreset` エラー
- `SkipPhase=true` と、FFT または位相補正済みデータでの自動スキップ動作

### 3.1 applyWindow

**目的**: FID にアポダイゼーション窓関数を適用し、スペクトルの線幅・分解能を制御する。

**アルゴリズム**:

| 窓関数 | 数式 | 効果 |
|---|---|---|
| Exponential (`em`) | $w(t) = \exp(-\pi \cdot \text{lb} \cdot t)$ | `lb > 0`: 線幅拡大 (SNR 改善)。`lb < 0`: 線幅縮小 (分解能重視) |
| Gaussian-Lorentzian (`gm`) | $w(t) = \exp(-\pi \cdot \text{lb} \cdot t) \cdot \exp(-(\pi \cdot \text{gf} \cdot t)^2)$ | Lorentzian→Gaussian 変換。2D 用途 |
| Sine bell (`sine`) | $w(n) = \sin\!\left(\frac{\pi n}{N-1}\right)$ | 始端・終端を 0 にする。2D NMR 標準 |
| Matched filter (`matched`) | $w(t) = \exp\!\left(-\frac{t}{\tau_{\text{eff}}}\right)$ where $\tau_{\text{eff}} = T_2^* / \text{lbScale}$ | FID 減衰に一致する最適フィルタ。SNR 最大化 (Claridge 2016, §4.2) |

**Matched filter の T2* 取得順序**:
1. 明示パラメータ `'t2star'`
2. `peaks.fit_t2star` の有限な正の値の中央値（既定）または平均（`stat='mean'`）
3. どちらも得られない場合は `nmr:processing:applyWindow:noT2star` エラー

**パラメータ選択の根拠**:
- `em`: `lb` の既定値は 0.5 Hz
- `gm`: `lb` の既定値は 0 Hz、`gf` は 5 Hz

**テスト検証 (TestProcessing)**:
- 合成データ: 単一ピーク Lorentzian FID (`bf=400, sw=4000, N=1024, T2=0.1s, f₀=200Hz`)
- 窓関数効果テスト: 正の `lb` で FID の初点が不変、末点が減衰
- Matched filter テスト: T2* 入力値に基づく最適線幅が適用されること
- 非破壊テスト: `raw.fid` が処理前後で不変
- 履歴テスト: `proc.history` に operation='applyWindow', params.type 記録

### 3.2 zeroFill

**目的**: FID の末尾にゼロを付加し、FFT 後のデジタル分解能を向上させる。

**アルゴリズム**:
$$N_{\text{out}} = 2^{\operatorname{nextpow2}(\operatorname{round}(N \cdot \text{factor}))}$$

正の `npts` 指定はこのサイズより優先される。指定サイズが N 以下ならゼロ充填せずに戻る。

ゼロ充填により周波数ドメインの点間隔が $\Delta f = \text{sw} / N_{\text{out}}$ に縮小し、
ピーク位置の推定精度が向上する。ただし真の分解能 ($1/\text{AQ}$) は変化しない。

**テスト検証 (TestProcessing)**:
- サイズテスト: 既定の出力は N より大きく、N=1024 で `factor=4` は 4096 点
- 明示サイズテスト: `'npts'` 指定で正確なサイズ
- 履歴テスト: operation='zeroFill' + params.factor_actual 記録

### 3.3 doFFT

**目的**: FID (時間ドメイン) からスペクトル (周波数ドメイン) への離散フーリエ変換。

**アルゴリズム**:

**順変換**:
1. First-point correction: $\text{fid}(1) \leftarrow \text{fid}(1) / 2$。`firstPointCorr=false` の場合、またはオプションが既定値で `proc.first_point_corr_skip` が真の場合は省略する。
   - DC ベースラインオフセット防止。NMR 標準慣行
   - JEOL の読み込みは、デジタルフィルタの遅延を除いたときにこのフラグを立てる。シフト後の先頭点は、半分にすべき t = 0 の点ではない。フィルタの遮断帯域 (標本化幅の |f| > 0.45) が空になる重みは、手元の 2D の FID 193 件の中央値で 0.99、arrayed 7 件で 0.83 で、どちらも 0.5 より 1 に近い
2. FFT + NMR 軸並べ替え:
   $$\text{spec} = \text{flip}(\text{fftshift}(\text{fft}(\text{fid})))$$
   結果: index 1 = 高 ppm (低磁場側)
3. 軸構築:
   $$\text{hz} = \text{linspace}(\text{sw}/2,\; -\text{sw}/2,\; N)$$
   $$\text{ppm} = \text{hz} / \text{bf} + \text{ref\_ppm}$$

**逆変換** (`'inverse', true`):
$$\text{fid} = \text{ifft}(\text{ifftshift}(\text{flip}(\text{spec})))$$

逆変換は初点を倍に戻さないため、順逆変換後も初点の半減は残る。

**テスト検証 (TestProcessing)**:
- 合成データ: 既知周波数 $f_0$ の単一ピーク FID → FFT 後のピーク ppm 位置が $f_0/\text{bf}$ と一致
- 許容差: AbsTol = 0.05 ppm
- 往復テスト: 初点補正を無効化し、FFT → iFFT 後の FID 実部を比較 (AbsTol = $10^{-9}$)
- First-point correction テスト: 補正有効時の出力サイズを確認
- isFT フラグ: `proc.isFT = true` 設定確認

### 3.4 doFFT2D

**目的**: 2D FID 行列に対する 2 次元フーリエ変換。FnMODE に応じた変調方式を処理する。

**アルゴリズム**:

**先頭点の補正**: 先頭点を F2 (F2 FFT の前) と F1 (組の結合後、F1 FFT の前) で半分にする。`firstPointCorr` が既定値で `proc.first_point_corr_skip` が真の場合、F2 は半分にしない。F1 はデジタルフィルタを通らないので半分にする。`firstPointCorr` を明示した場合は両方の次元に効く。履歴には `firstPointCorr` (F2) と `firstPointCorrF1` を記録する。

**Step 1 — F2 FFT** (取得次元):
$$\text{specF2} = \text{flip}(\text{fftshift}(\text{fft}(\text{fid}, [], 1), 1), 1)$$

**Step 2 — F1 結合** (FnMODE 依存):

| FnMODE | 変調方式 | 結合式 |
|---|---|---|
| States / States-TPPI | $\cos(\Omega_1 t_1)$ + $i\sin(\Omega_1 t_1)$ | $S = \text{cos列} + i \cdot \text{sin列}$ |
| Echo-AntiEcho (EA) | $e^{-i\Omega_1 t_1}$ + $e^{+i\Omega_1 t_1}$ | $S = E + \text{conj}(AE)$ |
| TPPI | $(-1)^n$ 位相交番 | 位相補正後にフル FFT |
| QF | 各 F1 インクリメントが複素 FID として収集済み | インターリーブ合成なしで直接複素 FFT |
| QF-N | 同上、N 型 ($e^{-i\Omega_1 t_1}$) | 周波数の符号を反転して F1 FFT |

> **QF についての注意**: QF は「magnitude モード」ではない。各 t1 インクリメントの FID が最初から複素数で収録されている場合に使用する。出力は複素スペクトルであり、可視化時に `abs()` を使うかどうかはユーザーの選択による。QF-N は F1 の符号が逆の形で、JEOL の COSY / HMBC に使う。

- **States**: 奇数列 (cos) + $i$ × 偶数列 (sin) → 超複素合成 → F1 FFT
- **Echo-AntiEcho**: Echo ($e^{-i\Omega t}$) + conj(AntiEcho) → 建設的加算 → F1 FFT。列数が奇数のとき (途中で打ち切った測定など) は、対にならない最後の 1 列を警告を出して使わない
- **States-TPPI**: States + $(-1)^n$ 位相交番 (TPPI シフト)

**Step 3 — F1 FFT**:
$$\text{spec2D} = \text{flip}(\text{fftshift}(\text{fft}(S, [], 2), 2), 2)$$

**F1 軸**:
$$\text{ppm\_f1} = \text{hz\_f1} / \text{bf\_f1} + \text{ref\_ppm\_f1}$$

**テスト検証 (TestDoFFT2D)**:
- 合成データ: States-encoded 2D FID (`nF2=128, nF1=32, swF1=500, swF2=1000`)
  - F2: $\exp(2\pi i f_2 t_{\text{F2}}) \cdot \exp(-t_{\text{F2}} \cdot \text{decay})$
  - F1: 奇数列 $\cos(2\pi f_1 t_1)$, 偶数列 $\sin(2\pi f_1 t_1)$
- ピーク位置テスト: F2, F1 両方向でピーク位置が入力周波数と一致
  - 許容差: $1.5 \times \text{bin\_size}$ (ビン間散布を許容)
- サイズ保存テスト: States/EA では列数半減 ($N_{\text{F1}} / 2$)、TPPI ではフル
- **全 FnMODE カバレッジ**: States, States-TPPI, EA, QF, TPPI
  - States: サイズ確認・F1 軸長確認・奇数 F1 エラー・ピーク位置
  - States-TPPI: サイズ確認・周波数弁別テスト (TPPI シフト後ピーク位置 + ミラー消去)
  - Echo-AntiEcho: サイズ確認・F1 軸長・奇数 F1 の末尾列の除外と警告・1 列のエラー・ピーク位置・ミラーピーク消去
  - QF: サイズ確認・isFT フラグ・軸存在確認・軸長確認・ピーク位置 (+ミラー対称性確認)
  - **TPPI: サイズ確認・TPPI キャリアシフト後ピーク位置** (testTppiPeakPosition: f1Sig=50 Hz, SW=500 Hz → 位相交番 $(-1)^n$ でスペクトルが +SW/2 シフトし、折り返し後 ±200 Hz に峰が現れることを検証)
  - 共通: firstPointCorr エラーなし・history エントリ・proc.fid 優先利用・applyWindow2D 連携
  - 先頭点のフラグ (全 FnMODE): `first_point_corr_skip` が真のスペクトルは、FID の先頭行を 2 倍にしたものと一致。明示した `firstPointCorr` はフラグに優先
  - Bruker 2D + doFFT2D 統合テスト (synthBruker States)
  - 軸ベクトル列方向テスト (ppm/hz/ppm_f1/hz_f1 が column vector)

### 3.5 autoPhase

**目的**: エントロピー最小化法による自動位相補正。

**アルゴリズム** (Chen et al., 2002):

位相補正:
$$S_{\text{phased}}(n) = S(n) \exp\!\left(i[\phi_0+\phi_1(n/N-0.5)]\pi/180\right),\quad n=0,\ldots,N-1$$

コスト関数:
$$C(\phi_0, \phi_1) = H(s) + \lambda \cdot P(s)$$

- **エントロピー項** (method='deriv'):
  $$H = -\sum_n p_n \ln p_n, \quad p_n = \frac{|ds_n|}{\sum |ds_n|}$$
  ここで $ds = \operatorname{diff}(\operatorname{Re}(s))$
- **エントロピー項** (method='abs'):
  $$p_n = \frac{|\text{Re}(s_n)|}{\sum |\text{Re}(s)|}$$
- **ネガティブペナルティ項**:
  $$P = \frac{1}{N}\sum_n [\min(\text{Re}(s_n), 0)]^2$$
  `proc.first_point_corr_skip` が真なら代わりに $|\sum_n \min(\operatorname{Re}(s_n),0)| / \sum_n |\operatorname{Re}(s_n)|$ を用いる（分母が `eps` 以下ならゼロ）。

**群遅延を除いた JEOL データ（ピーク位相の当てはめ）**: `proc.first_point_corr_skip` が真、`raw.dim` が 2 でない、核種が ¹⁹F でない、かつ `order`・`ph0_init`・`ph1_init`・`method`・`nStart`・`penalty` をどれも指定しない場合に適用する。これらのデータは大きな 1 次位相が必要で、そこではエントロピーの評価関数が誤った位相を選ぶ。下の探索の代わりに、ピークの位相へ直線を当てはめる。

- $A=|S|$ のピーク: 高さが $\max(8\,\mathrm{median}(A), 0.02\max A)$ 以上、8 点以上離れた上位 30 本（無ければ最大点）
- $q_k = (n_k-1)/N - 0.5$、$F(\phi_1) = \sum_k A_k \exp(i(\arg S_k + q_k\phi_1\pi/180))$。$\phi_1$ は 0°～1080° を 2° 刻み
- $|F| \ge 0.98\max|F|$ となる最小の $\phi_1$ から極大まで登り、$\phi_0 = -\arg F$ とする。`history.params.method` は `'peak'`

根拠: JEOL (JNM-ECZ) の 2179 件を、同じ測定の Delta の処理結果と比較した（指数窓 1 Hz、ゼロ詰め 2 倍）。実部の相関が 0.9 を超える件数は 1570 から 2036 に増えた（¹H 1277→1402 / 1411、¹³C 269→531 / 561、³¹P 6→85 / 186）。0.9 を超えていて下回るようになったのは 19 件で、うち 15 件が ¹³C。範囲と ¹⁹F の除外（21 件中、当てはめ 16・エントロピー探索 18）は同じデータで決めたので、独立した検証ではない。窓関数とゼロ詰めをしない場合は改善が小さい（545 件で 344 → 391）。

制限: ピークが 1 本だと $\phi_1$ は決まらない（0 付近になる）。ピークが少ないと、結果が窓関数とゼロ詰めに左右されることがある。負の $\phi_1$ が必要なデータには対応しない。非常に細い線（幅が 1 点程度）は位相の読み取りが粗くなる（ゼロ詰めや窓関数で軽減できる）。水消去のスペクトルは未評価。エントロピー探索を使うには、上のオプションのどれか（例: `'method','deriv'`）を指定する。

**系列（arrayed データ）**: `spec.data` が複数列の場合、第 1 列で求めた 1 組の $(\phi_0,\phi_1)$ を全列に適用する。反転回復では第 1 列が負なので、そのような系列は 180° 回して最後の列を正にする。`raw.dim` が 2 でなく、次の 2 つを満たす場合に適用する。$x_k$ は第 $k$ 列の FID、$K$ は最後の列、$w$ は全列の平均パワー包絡（9 点移動平均）から末尾 1/4 の中央値を引いて 0 で切った重み。

1. $\operatorname{Re}(\sum w\,\bar{x}_1 x_K) / \sqrt{\sum w|x_1|^2 \sum w|x_K|^2} < -0.3$
2. $p_k = \operatorname{Re}(\sum w\,\bar{x}_K x_k) / \sum w|x_K|^2$ が単調に増える（それまでの最大からの低下が 0.2 以下）

条件 2 で、符号は変わるが増減するパルス幅（章動）の系列を除く。反転と判定した場合、`phase_quality` は最後の列で計算し、判定は `history.params.series_inverted` に記録する。制限: 待ち時間が昇順であること（待ち時間はファイルから読まない）。零点を越えない系列は判定できない。90～270° だけを掃引したパルス幅の系列は反転回復と区別できない。

**最適化**: Nelder-Mead (`fminsearch`) + マルチスタート (複数初期値で局所最小回避)
- `nStart` ≥ 4 で大きな位相誤差 (> 90°) をカバー推奨
- 初期値: 指定がない場合、$\phi_0 = -\operatorname{angle}(fid(1))\cdot 180/\pi$。FID 初期化が無効、FID がない、または非ゼロの最大振幅に対して初点の振幅が 5% 未満の場合はゼロにする。

**参考文献**: Chen, L. et al. (2002). *J. Magn. Reson.* 158, 164-168.

**品質メトリクス `proc.phase_quality`**: autoPhase 完了後に `negative_integral_ratio` が計算される。

**nucleus 依存の警告閾値**:

| nucleus | `neg_integral_ratio` 警告閾値 | 根拠 |
|---|---|---|
| `'1H'` | 0.10 | 密スペクトル。ベースライン積分が小さく指標が信頼できる |
| `'13C'` 他 sparse | 0.60 | 短 d1 / 低フリップ角で低 SNR スペクトルが発生。ノイズの正負対称性により pos≈neg 積分となる物理的現象 (実測: 0.495)。位相補正自体は正確 |

nucleus の空白を除去して小文字化し、'1h' と比較する。複数列スペクトルで raw.grad が空でなければ、核種によらず閾値は 0.50。

**テスト検証 (TestProcessing)**:
- 合成データ: 単一ピーク Lorentzian FID に既知位相誤差 ($\phi_0 = 45°$) を注入
- 検証指標: `proc.phase_quality.negative_integral_ratio < 0.05`
- マルチスタートテスト: 位相誤差に対して `nStart=4` が警告なく実行される
- 多ピークテスト: abs と nStart=4 で負信号の二乗和が減少
- 大きな初期位相誤差テスト: 400° ずらしたデータでも警告なく完了
- `history.params` テスト: `method`, `nStart`, `penalty` の 3 フィールドが記録されることを確認
- 水抑制プリセット統合テスト: `method='abs', nStart=4, penalty=0.5` の組み合わせが `isPhased=true` かつ負成分低減を確認
- 13C 閾値テスト: nucleus='13C' + ノイズ優位合成データで `phase_quality` フィールドが存在し値が [0,1] 範囲内であることを確認
- 系列のテスト: 反転回復（T1 が 1 種類、T1 が異なる 2 ピーク）は最後の列が正になる。`raw.grad` のある同符号の系列、最後の列が雑音のみの系列、パルス幅の系列、2D は回さない
- ピーク当てはめのテスト（既知の位相誤差を与えた合成の線）: 700° の 1 次位相誤差を 15° 以内で復元する。`ph1` は負にならない。ピークが 1 本なら `ph1` は 0 付近。¹⁹F、フラグの無いデータ、探索オプションを指定した呼び出しはエントロピー探索。位相の設定が既定の `applyPreset` は当てはめを使う

### 3.6 autoPhaseF1

**目的**: 2D スペクトルの F1 方向自動位相補正。

**アルゴリズム**:
1. **F2 積分射影**: $\text{proj} = \sum_{\text{F2}} \text{spec}(:,k)$ → 1D ベクトル (SNR 改善; TopSpin / MestReNova 標準)
2. 射影に対してエントロピー最小化を適用。`autoPhase` と異なり、`first_point_corr_skip` が真でも F1 は常に二乗の負ペナルティを使う
3. 得られた $(\phi_0^{F1}, \phi_1^{F1})$ を `correctPhaseF1` で全 F2 行に一括適用

**Pivot**: 0.5 (F2 の規約を F1 に適用)

**テスト検証 (TestAutoPhaseF1)**:
- 合成データ: 2D スペクトル (`nF2=32, nF1=128`) に Lorentzian 中心 index 64, 半値幅 γ=3
- 位相誤差注入: $\exp(i(\phi_0 + \phi_1(k/N - \text{pivot})) \pi/180)$、範囲 30°–150°
- order=0 テスト: 150° 誤差 → 補正後に `negative_fraction_f1` 改善
- 決定論的テスト: 120° の逆補正で射影の負割合がゼロ。別の +45°/−45° 往復でスペクトル実部を復元 (AbsTol = $10^{-10}$)
- 累積テスト: `ph1_f1` の累積値が正しく加算されること
- raw.fid 不変テスト: 入力を変更しないこと

### 3.7 correctPhase

**目的**: 手動ゼロ次・一次位相補正。

**アルゴリズム**:
$$S_{\text{corrected}}(n) = S(n)\exp\!\left(i[\phi_0+\phi_1(n/N-\text{pivot})]\pi/180\right),\quad n=0,\ldots,N-1$$

- $\phi_0$, $\phi_1$ は角度 (degrees)
- pivot のデフォルト: 0.5 (スペクトル中央)
- `proc.ph0`, `proc.ph1` は累積値として記録

**テスト検証 (TestProcessing)**:
- 振幅保存と 90° 回転のテスト
- 累積テスト: 2 回適用で `proc.ph0` が加算値と一致
- 回転テストでは補正後の実部と元の虚部を比較

### 3.8 correctPhaseF1

**目的**: 2D スペクトルの F1 方向手動位相補正。

**アルゴリズム**:
$$S(:, k)_{\text{corrected}} = S(:, k)\exp\!\left(i[\phi_0^{F1}+\phi_1^{F1}(k/N-\text{pivot})]\pi/180\right),\quad k=0,\ldots,N-1$$

ブロードキャスト: `(nF2 × nF1) .* (1 × nF1)` で全 F2 行に一括適用。遅延初期化 (`isfield` チェック後に 0 設定)。

**テスト検証 (TestAutoPhaseF1)**:
- 線形ランプ検証: $\phi_1$ 適用後の各列の位相が線形に変化
- 累積テスト: `proc.ph1_f1` の加算

### 3.9 correctBaseline

**目的**: スペクトルのベースライン歪みを除去する。3 手法を統一インターフェースで提供。

#### 3.9.1 多項式法 (default)

**アルゴリズム**:
1. ベースライン候補点の自動検出: $|\text{Re}(s_n)| < \text{threshold} \times \max|\operatorname{Re}(s)|$ (デフォルト threshold = 0.05)
2. `polyfit(ppm_baseline, spec_baseline, degree)` で多項式係数を算出
3. ベースライン = `polyval(coeffs, ppm_all)` を全 ppm 点で評価
4. `spec_corrected = spec - baseline` (実部のみ減算、虚部保持)

- `degree` デフォルト = 2: 緩やかなベースライン歪みに十分。高次は過学習リスク
- `regions` 指定: ユーザー指定の ppm 範囲のみをフィッティングに使用 (ピーク回避)

#### 3.9.2 ALS (Asymmetric Least Squares)

**参考文献**: Eilers, P. H. C. & Boelens, H. F. M. (2005). *Baseline Estimation by Asymmetric Least Squares Smoothing*.

**アルゴリズム**: 最小化問題
$$\min_z \left[\sum_i w_i (y_i - z_i)^2 + \lambda \|D^2 z\|^2\right]$$

- $D^2$: 2 階差分行列 ($(N-2) \times N$)
- $w_i$: 非対称重み。$w_i = p$ if $y_i > z_i$, else $w_i = 1-p$
- 反復更新: $z \leftarrow (W + \lambda D^T D)^{-1} W y$、$W \leftarrow \text{diag}(w)$
- 収束条件: $\|z_{\text{new}} - z\| < 10^{-6} \times (\|z_{\text{new}}\| + \varepsilon)$

**パラメータ**:
- `lambda`: 平滑度制御。大 → 滑らか。デフォルト $10^6$
- `p_asym`: 非対称パラメータ (0, 1)。小 → 下包絡線追従。デフォルト 0.01
- `niter`: 反復回数。デフォルト 10

**スケール正規化 (v0.14 実装)**:

記載の目的関数では y と z を同じ倍率で変えると両項が倍率の二乗で変化する。`computeALS_` の実装は正規化領域で最適化する:

$$y_n = y \,/\, s, \quad s = \max|y|$$
$$z_n = \text{ALS}(y_n, \lambda, p, \text{niter})$$
$$z = z_n \cdot s$$

結果は元の振幅に戻す。$s=0$（全ゼロスペクトル）の場合は早期に $z=0$ を返す。

**汎用性の注意**:
- `p_asym=0.01` はすべての実部ピークが正方向の通常スペクトル向けに調整されている。**位相反転ピークを含むスペクトル** (DEPT、差スペクトル、編集済み HSQC など) では負方向ピークが「ベースライン候補」として誤分類されるため `'als'` は不適切。この場合は `'poly'` または `'snip'` を使用すること。
- データ点数が大きい場合 ($N > 32768$) は反復ごとに帯域行列求解 $O(N)$ が走る。通常は問題ないが、反復回数 `niter` を増やすと計算時間が線形増加する点に留意すること。

#### 3.9.3 SNIP (Statistics-sensitive Non-linear Iterative Peak-clipping)

**参考文献**: Ryan, C. G. et al. (1988). *Nucl. Instr. Meth. B* 34, 396-402.

**アルゴリズム**:
$$v_i^{(m)} = \min\!\left(v_i^{(m-1)},\; \frac{v_{i-m}^{(m-1)} + v_{i+m}^{(m-1)}}{2}\right), \quad m = 1, 2, \ldots, \text{niter}$$

- 境界: エッジ値でパディング (零パディングより安定)
- `niter`: 最大窓半幅 (点数)。ピーク FWHM を超える値が必要
- **スケール依存性**: min/中点比較のみなので正の振幅倍率に対してスケール不変

**汎用性の注意**: 密スペクトル (1H など、ピークが全領域に分布) では `niter` 不足で過剰クリッピングが生じうる。この場合は `'als'` または `'poly'+'regions'` を推奨。

#### 3.9.4 'auto' メソッド (v0.14+)

**目的**: 核種情報から最適な手法を自動選択し、ユーザーの明示的なパラメータ指定を省略可能にする。

**選択ロジック**:
```
nucleus = nmrData.params.nucleus  (存在しない場合は snip にフォールバック)
if lower(remove_spaces(nucleus)) == '1h'  →  method = 'als'
else                        →  method = 'snip'
```

**根拠**:
- ¹H スペクトル: 全スペクトル域に信号が分布するため、シグナルフリー領域の指定が不要な ALS が適切
- ¹³C・¹⁵N 等: 密度が疎でシグナルフリー領域が多く、SNIP の反復クリッピングが有効に機能
- nucleus フィールド欠如時の snip フォールバック: 未知核種では保守的な非破壊手法を選択

**制約**: 核種ルーティングは汎用的だが、'auto' が選んだ手法が不適切なデータには届かない場合がある。位相反転ピーク (DEPT 等) には `'als'` は不向きなので、`'auto'` で ¹H と判定される DEPT スペクトルでは `'poly'` を明示指定すること。

**テスト**:
- `testBaselAuto_1H_picksAls`: nucleus='1H' → history に method='als' を記録
- `testBaselAuto_13C_picksSnip`: nucleus='13C' → method='snip' を記録
- `testBaselAuto_noNucleus_picksSnip`: nucleus フィールド欠如 → 'snip' フォールバック
- `testBaselAuto_specSizeUnchanged`: 出力サイズが入力と一致 (出力契約)

**共通**: 補正後に `proc.baseline_quality` を計算。poly の候補点が degree + 1 未満なら補正と品質計算を行わず早期終了する:
- `residual_mean`: ベースライン領域残差の平均
- `residual_std`: 残差の標準偏差
- `offset_ratio`: 残差平均の絶対値を正の `proc.snr_sigma`、なければ正の残差標準偏差、いずれもなければ 1 で割った値

**nucleus 依存の `offset_ratio` 警告閾値**:

| nucleus | `offset_ratio` 警告閾値 | 根拠 |
|---|---|---|
| `'1H'` | 1.0 | ベースライン候補点が多く、ノイズ推定が信頼できる |
| `'13C'` 他 sparse | 3.0 | 疎スペクトルでは少数のベースライン点からのノイズ推定精度が低く、かつブロードな baseline 特性で residual が大きくなる物理的特性がある (実測: 2.13)。補正失敗ではない |

**テスト検証 (TestProcessing)**:
- 合成データ: 単一ピーク Lorentzian + 既知 2 次多項式ベースライン (ピーク振幅の 20%)
- ALS テスト: 補正後、ピーク外領域 ($|ppm - 0.5| > 3.5$) の RMS 減少
- ALS テスト:
  - 基本動作: サイズ不変・履歴記録・method='als'・lambda 記録・虚部不変・quality フィールド・広域ベースライン低減 (O(1) スケール)
  - スケール不変性: O(1) と O(1e9) の正規化後形状が AbsTol=0.05 以内で一致
  - 大振幅直接回帰: O(1e9) スペクトルで edge RMS が実際に低減されることを直接検証 (v0.14 スケール正規化修正の回帰テスト)
  - ゼロスペクトル: 全ゼロ入力でエラーなく全ゼロを返す (`scale==0` 分岐)
  - 収束テスト: 平坦信号での niter=1/20 同一性、収束条件の正確性
- SNIP テスト: 同上 (method='snip', niter 記録)
- 'auto' テスト: 上記参照
- エラー/後方互換: unknownMethod エラー、explicit method='poly' で同一結果

### 3.10 pickPeaks

**目的**: 1D NMR スペクトルからピークを検出する。

**アルゴリズム**: Signal Processing Toolbox `findpeaks` の NMR ラッパー
- **prominence threshold**: $\text{minProm} \times \text{maxVal}$
  - $\text{maxVal}$: デフォルトはスペクトル全体の最大値 $\max(\text{Re}(s))$
  - prominence = ピークのローカルベースラインからの突出量。ノイズ誤検出を抑制
- **excludeRegions**: `maxVal` 計算時に除外する ppm 領域 (Nx2 行列)
  - 水抑制実験 (noesypr1d / presat / zgpr) では残留水ピーク (~4.7 ppm) が `maxVal` を支配し、
    代謝物ピークの prominence が閾値を下回って棄却される問題を回避する
  - 除外領域内の点はマスクして `maxVal` 算出から除く。実際のピーク検出 (`findpeaks`) は
    スペクトル全体に対して行われるため、水ピーク自体の検出には影響しない
  - フォールバック: 除外後に正の信号がゼロになった場合はグローバル最大値を使用
- **minHeight**: 絶対高さ閾値 (オプション)
- **maxWidth**: ピーク幅上限 ($\text{maxWidth} / \Delta\text{ppm}$ サンプル)

**推奨設定 (水抑制実験)**:
```matlab
nmr.processing.pickPeaks(nmrData, 'excludeRegions', [4.2 5.2])
% minProm はデフォルト 0.02 を維持、水ピーク領域を除外して代謝物ピークを適切に検出
% (プリセット water_suppressed_1H は minProm も 0.001 に下げる)
```

**出力**: `peaks.ppm`, `peaks.hz`, `peaks.height`, `peaks.width` (FWHM in ppm)

**テスト検証 (TestProcessing)**:
- 合成データ: 既知位置・既知 FWHM のピーク → 検出位置が AbsTol = 0.05 ppm 以内
- minProm テスト: 閾値変更でノイズピーク除外
- 空スペクトルテスト: ピーク 0 件でもエラーなし
- excludeRegions テスト: 10:1 の二峰性スペクトルで `excludeRegions=[3.5 4.5]` 指定時のみ小ピーク検出を確認
- excludeRegions=[] テスト: 空 excludeRegions がデフォルト動作と一致することを確認
- multiRow テスト: Nx2 行列指定でエラーなしを確認

### 3.11 fitPeaks

**目的**: 検出済みピークに Lorentzian / pseudo-Voigt プロファイルを当てはめ、線幅・T2*・面積を定量する。

**モデル定義**:

**Lorentzian**:
$$L(x) = A \cdot \frac{(\gamma/2)^2}{(x - x_0)^2 + (\gamma/2)^2}$$

**Pseudo-Voigt**:
$$\text{PV}(x) = A \left[\eta \cdot L_{\text{norm}}(x) + (1 - \eta) \cdot G_{\text{norm}}(x)\right]$$
$\eta \in [0, 1]$: Lorentzian 分率

**フィッティング窓**:
- デフォルト halfWin: $\max(5 \times \text{peak.width},\; 0.05)$ ppm
- **重なりグループ化**: 窓が重複するピークを同時フィット。失敗時は個別フィットにフォールバック
- データを `sort` 昇順にしてから `fit` へ（ppm 軸は降順のため）
- 必要点数は max(4, 波形係数数 + ベースライン係数数 + 1)。不足時は窓を拡張し、それでも不足なら `pickPeaks` の推定値を使う。

**T2* 推定**:
$$T_2^* = \frac{1}{\pi \cdot \text{FWHM}_{\text{Hz}}}$$
(Friebolin (2011), §4.3.1)

**解析的面積**:
- Lorentzian: $A_{\text{int}} = A \cdot \pi \cdot \gamma / 2$
- Voigt: $A_{\text{int}} = A \cdot \gamma/2 \cdot (\eta \pi + (1-\eta)\sqrt{\pi/\ln 2})$

**テスト検証 (TestFitPeaks)**:
- 合成データ: 単一ピーク (`T2=0.05s, bf=400, FWHM_ppm≈0.016`)
- Lorentzian 精度: center AbsTol 0.02 ppm, FWHM RelTol 10%, T2* RelTol 10%, $R^2 > 0.99$, area 解析式検証
- 2 ピーク: $K=2$ 同時フィット成功、residuals cell size
- Voigt: center, $\eta \in [0,1]$, Lorentzian 入力で $\eta > 0.5$, $R^2 > 0.99$
- 重なりグループ化: overlap grouping, auto vs individual $R^2$ 比較, overlap におけるcenter/height/FWHM/面積比精度, linear baseline 下での頑健性, fallback テスト
- 閾値根拠: AbsTol 0.02 ppm ≈ 2 FFT ビン、RelTol 10% は離散化誤差の標準的許容範囲

### 3.12 estimateSNR

**目的**: 1D NMR スペクトルの Signal-to-Noise Ratio を推定する。

**アルゴリズム**:
$$\text{SNR} = \frac{\max(\text{height})}{\sigma_{\text{noise}}}$$

**ノイズ領域選択**:
1. 自動: スペクトル両端の `noiseFrac` (デフォルト 5%) を候補
2. 溶媒残留ピーク除外: DMSO-d6, CDCl₃ 等の既知 ppm 範囲を自動除外
3. **MAD ベース外れ値除去**:
   $$\sigma_{\text{MAD}} = \frac{\text{median}(|x - \text{median}(x)|)}{0.6745}$$
   $|x - \text{med}| > 3\sigma_{\text{MAD}}$ の点を除去

**核種別閾値**: 1H: SNR ≥ 10, 13C: SNR ≥ 5, その他: SNR ≥ 3

**テスト検証 (TestEstimateSNR, TestProcessing)**:
- 合成データ: 既知 SNR のガウスピーク + ガウスノイズ (`rng(42)` 固定シード)
- SNR 精度: 期待値の 50〜150% (ノイズ領域の有限サンプル統計で制限)
- ノイズ領域記録テスト: `proc.snr_noise_region` に ppm_min/ppm_max/n_points
- `proc.snr` 設定テスト

### 3.13 estimateSNR2D

**目的**: 2D NMR スペクトルの Signal-to-Noise Ratio を推定する。

**アルゴリズム**:
$$\text{SNR} = \frac{\max(\text{real}(\text{spec.data}))}{\sigma_{\text{noise}}}$$

**ノイズ領域選択 (コーナー方式)**:
- `spec.data` は `[nF2, nF1]` の複素行列 (行 = F2, 列 = F1)
- F2 方向: スペクトル両端 `noiseFrac`（デフォルト 5%）の行インデックスをノイズ候補
- F1 方向: スペクトル両端 `noiseFrac` の列インデックスをノイズ候補
- ノイズ要素 = 上記 F2 行 ∩ F1 列の 4 隅コーナーの実数値
- 明示的指定: `noiseRegion` (F2 ppm 範囲), `noiseRegion_f1` (F1 ppm 範囲) で上書き

**MAD ベース外れ値除去** (estimateSNR と同一手法):
$$\sigma_{\text{MAD}} = \frac{\text{median}(|x - \text{median}(x)|)}{0.6745}, \quad |x - \text{med}| > 3\sigma_{\text{MAD}} \text{ を除外}$$

**核種別閾値**: F2 核種を参照。1H: SNR ≥ 10, 13C: SNR ≥ 5, その他: SNR ≥ 3

**出力フィールド**:
- `proc.snr`, `proc.snr_sigma`, `proc.snr_threshold` — 1D と同じ
- `proc.snr_noise_region.ppm_min_f1`, `ppm_max_f1` — F1 ppm 範囲（2D 拡張）

**テスト検証 (TestEstimateSNR2D)**:
- 合成データ: `[nF2, nF1]` のランダムノイズ (Gaussian, 固定シード) + 中央ガウスピーク
- SNR 精度テスト: ピーク振幅 A, ノイズ σ の既知比 A/σ = 100 に対して ±50% 以内
- スケール比テスト: ピーク 2 倍 → SNR 約 2 倍 (比 1.2〜2.8 の範囲)
- `snr_noise_region` の全 5 フィールド検証
- ppm 範囲の軸内一致検証
- エラーケース: not2D, notFT, bad noiseRegion, bad noiseRegion_f1
- 閾値 ±50% 根拠: コーナー要素の有限サンプル統計 + MAD 外れ値除去の確率的変動

### 3.14 estimateT2starFid

当てはめに使うのは FID 全体の絶対値。手順 2 の復調は絶対値を変えないため、`peakPpm` は結果に影響しない。複数の成分があるときは、1 本のピークの T2* ではなく、成分の減衰が混ざった値になる。

**目的**: FID 時間ドメインから直接 T2* を推定する。スペクトル FWHM のバイアスを回避。

**アルゴリズム**:
1. 支配的ピーク周波数 $f_0$ を FFT 振幅から検出
2. 脱変調: $\text{fid\_demod} = \text{fid} \cdot \exp(-i 2\pi f_0 t)$
3. エンベロープ: $|\text{fid\_demod}| \approx A \exp(-t/T_2^*)$
4. ノイズフロア: FID 末尾 `noiseFrac` から推定
5. フィッティング領域: 先頭から `snrThreshold` を初めて下回る点まで（その点を含む）。該当点がない場合、またはそのインデックスが 16 未満の場合は全点を使う
6. エンベロープからノイズフロアを引き、正の下限を設けてから対数を時間に対して線形回帰する。$T_2^* = -1/\text{slope}$

**利点**: シミング・渦電流・ベースラインアーティファクトによる FWHM バイアスを回避

**テスト検証 (TestEstimateT2starFid)**:
- 合成データ: 既知 T2* (20–500 ms) の単一ピーク FID
- 精度: 20 ms の単一ピークは真値の 70〜130%、マルチピークの支配ピークと長い T2* は真値の 50〜200%
- 閾値根拠: 対数フィットの有限区間による系統誤差 + ノイズ寄与

### 3.15 integrate

**目的**: 指定 ppm 範囲の数値積分 (qNMR 定量の前段)。

**アルゴリズム**:

| 手法 | 誤差次数 | 数式 |
|---|---|---|
| Trapezoidal | $O(h^2)$ | $I = \sum_i \frac{y_i + y_{i+1}}{2} \Delta x_i$ |
| Simpson 1/3 | $O(h^4)$ | $I = \frac{h}{3}[y_0 + 4y_1 + 2y_2 + 4y_3 + \cdots + y_{2n}]$ |

- **デフォルトは台形則** (`method='trapz'`)。`method='simpson'` で Simpson 則を選択できる
- **ベースライン補正** (オプション): 積分領域端点を結ぶ直線を減算
- **感度解析** (オプション): 積分範囲を ±0.01 ppm 変動させ、相対変動率を算出
- **nH**: 各領域の水素数を保存する。積分値は `nH` で割らない

**テスト検証 (TestIntegrate)**:
- Simpson vs Trapz: 滑らかなピークで差が 1% 未満
- 順序独立テスト: 領域指定順序を入れ替えて結果一致 (AbsTol = $10^{-20}$)
- struct 入力テスト: 3H 領域の nH=3 が保存されること
- 空領域テスト: 範囲外指定でエラーなし

### 3.16 quantify

**目的**: 内標準法による qNMR 定量計算。

**定量式** (内部標準法):
$$P_x = \frac{I_x}{I_{\text{std}}} \cdot \frac{N_{\text{std}}}{N_x} \cdot \frac{M_x}{M_{\text{std}}} \cdot \frac{m_{\text{std}}}{m_x} \cdot P_{\text{std}}$$

- $I$: 積分値、$N$: プロトン数、$M$: 分子量、$m$: 秤量値、$P$: 純度

**不確かさ伝播** (GUM 2008, 対数微分法):
$$u_{c,\text{rel}} = \sqrt{u_{\text{rel}}(I_x)^2 + u_{\text{rel}}(I_{\text{std}})^2 + u_{\text{rel}}(m_x)^2 + u_{\text{rel}}(m_{\text{std}})^2 + u_{\text{rel}}(M_x)^2 + u_{\text{rel}}(M_{\text{std}})^2 + u_{\text{rel}}(P_{\text{std}})^2}$$

$$U = k \cdot u_c, \quad k = 2 \text{ (95% CI)}$$

**デフォルト不確かさ源**:
- 秤量: $u_m = 0.1$ mg (分析天秤の分解能)
- 参照純度: $u_P = P_{\text{std}} \times 0.001$ (0.1% 相対)
- 積分: $u_{I,\text{rel}} = 1/\text{SNR}$ または 0.02 (2%)

**参考文献**: JCGM 100:2008 (GUM)

**テスト検証 (TestQuantify)**:
- 合成データ: 既知積分比の 2 領域 → 定量結果が理論値と一致
- 不確かさテスト: GUM 伝播式の出力検証
- 事前条件テスト: integrate 未実行でエラー

### 3.17 validateQuant

**目的**: qNMR 測定条件の妥当性を定量基準で判定する。

**判定基準** (本ツールの目安。規制上の要件ではない):

| 項目 | Safe | Warning | Critical |
|---|---|---|---|
| $d_1 / T_{1,\max}$ | ≥ 7 | 5–7 | < 5 |
| S/N | ≥ 200 | 50–200 | < 50 |
| RSD | < 1% | 1–5% | ≥ 5% |
| Temperature | 200–360 K | 範囲外 | — |

- $d_1$: 繰り返し待ち時間。$d_1 / T_1 \geq 7$ で飽和による定量誤差 < 0.1% (Ernst et al. 1987)
- S/N ≥ 200 (50 未満は critical): 本ツールの目安。参考として、¹H で精度 1% 未満には S/N 250:1 が提案されている (Diehl et al. 2007)
- RSD < 1% (5% 以上は critical): 繰り返し性についての本ツールの目安

**テスト検証 (TestQuantify)**:
- 各閾値境界値テスト: safe/warning/critical の遷移点
- 不明パラメータテスト: d1 や T1 が NaN の場合に 'unchecked' 判定

### 3.18 setReference

**目的**: ppm 軸の化学シフト基準を設定する (非破壊軸管理)。

**アルゴリズム**:
$$\text{ref\_ppm}_{\text{new}} = \text{ref\_ppm}_{\text{old}} + (\text{refPpm} - \text{peakPpm})$$

`peakPpm` が指定された場合、現在の ppm 値 `peakPpm` を目標値 `refPpm` に移動。
軸ベクトルの再計算のみ (`calcAxes` 呼び出し)、データ配列はシフトしない。

**テスト検証 (TestProcessing)**:
- 既知ピークの移動テスト: TMS ピークを 0.0 ppm に設定 → ピーク位置が 0.0 ± AbsTol
- 非破壊テスト: `raw.fid`, `spec.data` 不変

### 3.19 calibrateReference

**目的**: 溶媒残留ピークを自動検出し ppm 校正を行う。

**アルゴリズム**:
1. 溶媒参照テーブルから期待 ppm を取得:
   - DMSO-d6: 2.50 ppm (1H), 39.52 ppm (13C)
   - CDCl₃: 7.26 ppm (1H), 77.16 ppm (13C)
   - D₂O: 4.79 ppm (1H) 等
2. 検索窓: ±`defaultWindow(nucleus)` (1H: ±1.5 ppm, 13C: ±4.0 ppm)
3. 窓内最大ピークの現在 ppm → `setReference` で目標 ppm に校正
4. 2D の `axis='F1'` / `'both'`: F1 の検索には F1 軸への射影を使う。JEOL の 2D データの F1 校正は実データで検証していないので、F2 軸と見比べて確認する

**テスト検証 (TestCalibrateReference)**:
- 合成データ: DMSO-d6 と CDCl₃ の残留ピークがテーブルの値に校正される
- 未知溶媒テスト: 警告を出して返る

### 3.20 interactivePhase

**目的**: uifigure ベースの対話型位相補正 UI。

**設計意図**: uifigure/uislider API を使用。ph0/ph1 スライダーをリアルタイム操作し、Apply/Cancel でコミット/破棄。

**テスト検証 (TestVisualization)**: 対話 UI のテストはない。FT 前のデータを渡したときのエラーのみ確認する。

### 3.21 optimizeMatchedLbScale

**目的**: matched filter の `lbScale` パラメータを目的関数スコアで自動最適化する。

**アルゴリズム**: グリッドサーチ
- 候補 `lbScale` ごとに: applyWindow(matched) → 必要なら zeroFill → doFFT → 必要なら autoPhase（既定 false）→ estimateSNR と線幅推定
- `firstPointCorr` は呼び出し元が指定したときだけ `doFFT` に渡す。指定しない場合、探索は最終の FFT と同じ先頭点の規則（3.3 節）に従うので、`proc.first_point_corr_skip` のデータは先頭点を半分にしない
- 目的関数: SNR または線幅ペナルティ付き SNR（既定）を最大化

**テスト検証 (TestProcessing)**:
- 合成データ: 返る `lbScale` は候補のいずれかで、最良スコアは走査したスコアの最大値と一致
- 出力構造テスト: result フィールド存在
- 先頭点のフラグ: `proc.first_point_corr_skip` があり `firstPointCorr` を省略すると、SNR の値は `firstPointCorr=false` と一致し `true` と異なる。フラグが無ければ `true` と一致する

### 3.22 detectCorrelations

**目的**: 2D NMR スペクトルからクロスピークを自動検出し `correlations` 構造体に格納する。

**アルゴリズム**: 純 MATLAB 2D 局所最大値検出 (Image Processing Toolbox 不要)

```
localMax2D(spec, halfWin):
  for each shift in [-halfWin..+halfWin] × [-halfWin..+halfWin]:
    if spec(i,j) >= spec(i+di, j+dj) for all shifts:
      mark (i,j) as local maximum
  exclude the halfWin-wide boundary
```

- `MinHeight` 閾値: 実部の最大値に `MinHeight` を掛けた値未満の候補を除去。`UseAbs` 指定時は複素絶対値の最大値を使う
- 強度正規化: $[0, 1]$ に正規化
- 出力: `ppm_f2`, `ppm_f1`, `intensity`, `type`, `semantic_tag`, `confidence`
- `semantic_tag` マッピング: COSY→`H-H_bond`, HSQC→`H-C_1bond`, HMBC→`H-C_longrange`, NOESY→`H-H_spatial`

**テスト検証 (TestDetectCorrelations)**:
- 合成データ: 2D スペクトルに既知位置・振幅のピーク配置
- MinHeight テスト: 閾値変更で検出数変化
- UseAbs テスト: 負ピーク検出の有無
- タイプ判定テスト: `info.experiment` から COSY/HSQC/HMBC/NOESY を推定し、`Type` の明示指定で TOCSY を検証
- 必須フィールド検証
- `intensity ∈ [0, 1]` 範囲テスト
- 全ゼロスペクトルでの履歴追記テスト (バグ回帰)

### 3.23 classifyDeptMultiplicity

**目的**: DEPT-45/90/135 三点測定からCH/CH₂/CH₃を分類する。

**アルゴリズム** (sin^n 則):

DEPT パルスシーケンスでの信号強度は結合水素数 $n$ に依存:
$$I(\theta) \propto \sin\theta \cdot \cos^{n-1}\theta$$

| DEPT | θ | CH ($n=1$) | CH₂ ($n=2$) | CH₃ ($n=3$) |
|---|---|---|---|---|
| DEPT-45 | 45° | $+$ | $+$ | $+$ |
| DEPT-90 | 90° | $\max$ | $0$ | $0$ |
| DEPT-135 | 135° | $+$ | $-$ | $+$ |

**分類規則**:
- **CH**: $d_{90} \geq \text{MinHeight}$ (DEPT-90 で信号あり)
- **CH₂**: $d_{90} < \text{MinHeight}$ かつ $d_{135} \leq -\text{MinHeight}$ (DEPT-135 で負)
- **CH₃**: $d_{90} < \text{MinHeight}$ かつ $d_{135} \geq \text{MinHeight}$ (DEPT-135 で正)
- **unknown**: 上記いずれにも非該当
- **quat** (四級炭素): DEPT に信号なし → 本関数では検出不能

**制限**: DEPT-90 の判定を先に適用する。CH₂ や CH₃ のピークが DEPT-90 に `MinHeight` 以上漏れると (パルス角や J 結合の設定のずれなど)、DEPT-135 で負でも CH と分類する。CH と分類されたピークは DEPT-135 の符号を確認すること。実データで確認したのは CH と CH₃ のみ (1 試料) で、CH₂ は未検証。

**前処理**: DEPT-90 と DEPT-135 を DEPT-45 の ppm 軸へ線形補間する。DEPT-45 の各局所最大位置で補間後の DEPT-90 と DEPT-135 の値を読み、`PpmTol` は DEPT-45 の強度を求める近傍幅に使う。

**テスト検証 (TestClassifyDeptMultiplicity)**:
- 合成データ: sin^n 則に基づく理論的強度比で DEPT-45/90/135 を生成
  - CH: amp × [sin45°, sin90°, sin135°] = [0.707, 1.0, 0.707]
  - CH₂: amp × [sin45°cos45°, 0, sin135°cos135°] = [0.5, 0, -0.5]
  - CH₃: amp × [sin45°cos²45°, 0, sin135°cos²135°] = [0.354, 0, 0.354]
- 単一ピーク分類テスト: CH/CH₂/CH₃ の正確な分類
- 混合スペクトルテスト: 複数ピークの同時分類
- MinHeight テスト: 閾値変更で検出数変化
- 事前条件エラー: 次元不一致・非 FT・空スペクトル等

### 3.24 editHsqcWithDept

**目的**: DEPT 分類結果を HSQC `correlations` の各エントリに `multiplicity` フィールドとして付与する。

**アルゴリズム**:
1. `nmrData.correlations` の各エントリを走査
2. **`type` フィルタ**: `isfield(entry,'type') && type ~= 'HSQC'` の場合 → `continue`（該当エントリは一切変更しない）
3. HSQC エントリの `ppm_f1` (¹³C ppm) を取得
4. `deptResult` 配列の各 `.ppm` と距離比較: $\Delta = |\text{ppmF1}_k - \text{deptPpm}_j|$
5. $\min_j(\Delta) \leq \text{PpmTol}$ → `correlations(k).multiplicity = deptResult(j).multiplicity`
6. 一致なし → `correlations(k).multiplicity = ''`
7. `proc.history` にマッチ件数 (nMatched/nCorr) を記録

**設計意図**:
- DEPT は `classifyDeptMultiplicity` の独立した出力として生成済み
- HSQC の F1 軸は ¹³C (ppm_f1 が炭素 ppm)
- `multiplicity` は任意フィールド のため `validateNmrData` はチェックしない
- 四級炭素は HSQC に現れないため DEPT-HSQC マッチングに支障なし

**テスト検証 (TestEditHsqcWithDept)**:
- 単一マッチ: CH/CH₂/CH₃/unknown 各1件
- 複数ピーク: 3件全マッチ / 部分マッチ / 全不一致
- `PpmTol` 境界: 閾値内一致 (0.09 < 0.10) / 閾値超え (0.15 > 0.10) / 緩和 (0.25)
- 最近傍選択: 2つの DEPT ピーク両方が許容範囲内 → より近い方を選択
- 空 `deptResult ([])`: 全 correlations に `''` が設定
- 履歴記録: `nMatched`/`nCorr` の検証
- **非 HSQC 保存**: COSY 等 `type != 'HSQC'` のエントリは `multiplicity` を一切変更しないことを検証 (`testNonHsqcCorrelationsUntouched`)

### 3.25 addAssignment

**目的**: `nmrData.assignments` にエントリを追記する。

**設計意図**: 手動帰属の入力ヘルパー。`peak_id` / `atom_label` 必須、`Source` / `Notes` は名前付き引数。struct 配列への累積追記。

**テスト検証 (TestAddAssignment)**:
- 必須フィールドテスト: 出力に `peak_id`, `atom_label`, `source`, `notes`
- デフォルト値テスト: Source='manual', Notes=''
- 累積テスト: 2 回呼び出しで numel(assignments) == 2
- エラーテスト: 空文字列/非 char 引数
- validateNmrData 統合テスト: 出力が検証をPASS

### 3.26 transformFid

**目的**: 次元に応じたフーリエ変換。`raw.dim == 2` なら `doFFT2D` (3.4)、それ以外は `doFFT` (3.3)。

**テスト検証 (TestProcessFid)**: 1D と 2D のサンプルで、`spec` が次元ごとの関数の結果と一致。

### 3.27 processFid

**目的**: アプリの FID 処理: `applyWindow` (3.1) → `zeroFill` (3.2) → `transformFid`。未処理のデータを渡す。

**テスト検証 (TestProcessFid)**: `spec` と `proc.history` の操作の並びが、1 段ずつ呼んだ場合と一致（1D と 2D のサンプル）。

### 3.28 defaultLineBroadening

**定義**: `lb` (Hz) = 2.0 (13C)、1.0 (19F)、5.0 (31P)、0.5 (1H とその他の核種)。大文字小文字と前後の空白は無視する。

**根拠**: アプリの既定値をそのまま移したもの。指数窓の経験的な初期値で、特定の文献に基づく値ではない。感度が低い、または線幅が広い核種ほど大きくしている。プリセット処理は別の値を持つ (`applyPreset`, 3.0)。

**テスト検証 (TestProcessFid)**: 上の各核種、空白付きの小文字、空の名前。

### 3.29 setPhase

**定義**: `correctPhase(phaseRef, ph0 - phaseRef.proc.ph0, ph1 - phaseRef.proc.ph1)` (3.7)。結果の `proc.ph0` / `proc.ph1` が `ph0` / `ph1`（度）になる。

**根拠**: `correctPhase` は加算だが、アプリのスライダーは絶対値を与えるため。

**テスト検証 (TestProcessFid)**: 角度が 1e-9 度以内で一致し、データが差分指定の呼び出しと一致。

---

## 4. nmr.visualization — 可視化

### 4.1 plotSpectrum1D

**目的**: 1D NMR スペクトルの描画。ピーク注釈付き。

**設計意図**:
- ppm 軸反転 (高→低: NMR 慣行)
- ピーク注釈フィルタ: `PeakAnnotMaxN` (最大表示数), `PeakAnnotMinSpacing` (最小間隔 ppm) で読みやすさ確保
- `'Parent'` オプションで既存 axes に描画可能 (App Designer 対応)
- `'Visible', 'off'` でヘッドレス保存

**テスト検証 (TestVisualization)**:
- 出力型テスト: axes ハンドル取得
- Visible off テスト: ヘッドレス環境で例外なし
- ピーク注釈テスト: peaks 存在時に注釈オブジェクト配置

### 4.2 plotFid

**目的**: FID 時間ドメイン信号の描画。

**設計意図**: `'Part'` オプション (`'real'`/`'imag'`/`'both'`/`'abs'`) で表示部分選択。時間軸 (秒) 表示。

**テスト検証 (TestVisualization)**:
- 出力型テスト: axes ハンドル取得
- Part オプションテスト: 各モードで例外なし

### 4.3 plotContour2D

**目的**: 2D NMR スペクトルの等高線図 + 投影表示。App Designer (UIAxes) にも直接描画可能。

**設計意図**:
- 等高線レベル: `Base * Factor^k` (対数スケール)。自動基準は有限非ゼロ絶対値の中央値 / 0.6745 × 8 (下限 eps)
- F2/F1 投影: 上辺 (axF2) と左辺 (axF1) に 1D 最大値射影を表示
- カラースキーム: `'standard'` (青/赤) / `'cbf'` (Okabe-Ito) / `'publication'` (黒/灰)
- **UIAxes フォールバックモード**:
  `isa(opt.Parent, 'matlab.ui.control.UIAxes')` が true のとき自動起動。
  `cla(axC)` → contour 直描画。F1/F2 投影・Interactive 機能は省略。
  ppm 軸ラベル・タイトルは通常モードと同一ロジック。
  `ancestor(axC, 'figure')` で hFig を取得して 2 番目の出力に返す。

**テスト検証 (TestPlotContour2D)**:
- 2D 合成データ描画テスト: 例外なし・axC 返却
- 投影表示テスト: figure に投影 axes が存在
- UIAxes モードは `isa(..., 'matlab.ui.control.UIAxes')` が uifigure 環境外では false になるため、既存テストはすべて通常モードを通る

### 4.4 overlaySpectra

**目的**: 複数の 1D スペクトルを重ね描きする。

**設計意図**: `nmrDataArray` (nmrData 構造体の cell 配列) を受け取り、色分けして重畳。サンプル間比較に使用。

**テスト検証 (TestVisualization)**:
- 複数スペクトル描画テスト: 2+ サンプルで例外なし

### 4.5 plotQNMR

**目的**: qNMR 積分検証図の描画。

**設計意図**: スペクトル上に積分領域をハイライトし、参照/対象の積分面積を表示。`quant.regions` 必須。

**テスト検証 (TestVisualization)**:
- 事前条件テスト: quant.regions 未設定でエラー
- 正常描画テスト: 積分済み nmrData で figure 返却

### 4.6 exportFigure

**目的**: figure/axes をファイルにエクスポートする (PNG/PDF/CSV)。

**設計意図**:
- `'Format'` オプション: `'png'`, `'pdf'`, `'csv'`。既定では拡張子から推定し、それ以外は PNG
- `'DPI'` オプション: デフォルト 300 (出版品質)
- PNG と PDF には `exportgraphics` を使用

**テスト検証 (TestVisualization)**:
- PNG 出力テスト: 一時ファイル書込・サイズ > 0
- PDF 出力テスト: 同上

### 4.7 plotDOSY

**目的**: DOSY フィッティング結果から 2D DOSY マップを描画する。

**アルゴリズム**:
各 ppm 点 $j$ について、$D_j$ の位置に Gaussian ストライプを描画する:
$$\text{img}[i, j] = I_{0,j} \cdot \text{signalMask}_j \cdot \exp\!\left(-\frac{(\log_{10} D_i - \log_{10} D_j)^2}{2\sigma^2}\right)$$
ここで $i$ は $\log_{10} D$ 軸インデックス、$\sigma$ = `SigmaLogD` (default `0.05` decade)。マスクされた点のうち D が有限正、I0 が正の点のみを使用する。マップの正の画素の 98 パーセンタイルで割り、1 でクリップする。最終イメージは `imagesc` で描画し、X 軸 (`ppm`) を降順 (`XDir='reverse'`) にする NMR 慣習に従う。

**入力**: `nmrData.dosy` (fitDOSY 出力を `attachDosy` で格納したもの)、`nmrData.spec.ppm`

**Name-Value オプション**:
| オプション | デフォルト | 説明 |
|---|---|---|
| `DRange` | 自動 | 正の D の範囲 `[lo, hi]` (m²/s)。内部で $\log_{10} D$ に変換 |
| `nLogD` | 256 | $\log_{10} D$ 軸分割数 |
| `SigmaLogD` | 0.05 | Gaussian 幅 (decade) |
| `Parent` | — | 既存 Axes ハンドル |
| `Visible` | `'on'` | Figure 表示制御 |
| `Title` | 自動 | プロットタイトル |
| `Colormap` | `'hot'` | カラーマップ名 |

**戻り値**: `[fig, ax]`

**設計意図**: 可視化のみ担う純粋な描画関数。`attachDosy` で設定済みの `nmrData.dosy` を読み取るだけで、データ変更は行わない。

**テスト検証 (TestPlotDOSY)**:
- 戻り値型: fig (Figure)、ax (Axes 2 出力)
- `XDir == 'reverse'` (NMR 慣習)
- XLabel に `'ppm'` を含む (実際: `'\delta (ppm)'`)、YLabel に `'D'` を含む (実際: `'D (m^2 s^{-1})'`)
- XLim が ppm 範囲の両端からそれぞれ 0.5 ppm 以内に達する
- カスタムタイトル反映
- `Parent` 指定で既存 Axes に描画
- `DRange` カスタム範囲の適用
- `nLogD` オプション: 異なる nLogD でイメージ高さが変化
- エラーハンドリング 6 種: 非 struct、`dosy` フィールド欠如、`nmrData.dosy.D` サブフィールド欠如、全 D 値 NaN、`spec.ppm` 欠如、サイズ不一致

---

## 5. nmr.ml — 多変量解析

### 5.1 toTable

**目的**: nmrData 配列を ML 対応 MATLAB table に変換する。

**アルゴリズム**:
1. 共通 ppm グリッド生成: 既定では全サンプルの ppm 範囲の交差区間、または指定した `PpmRange`
2. 線形補間: 各スペクトルを共通グリッドに `interp1` で再サンプリング (高分解能保持)
3. table 構築: 行 = サンプル、特徴列 = ppm グリッド点 (`f0001`, `f0002`, ...)。既定では `Vendor`、`Nucleus`、`Source` のメタデータ列も追加 (`IncludeMeta=false` で省略)

**`buildFeatureMatrix` との違い**: `toTable` は高分解能保持 (Classification Learner 向け)、`buildFeatureMatrix` は低次元ビニング (PCA/PLS-DA 向け)

**テスト検証 (TestToTable)**:
- table 構造テスト: 行数 = サンプル数、列名パターン
- ppm 範囲テスト: 共通範囲内に収まること

### 5.2 buildFeatureMatrix

**目的**: 均一ビニング + PQN 正規化で低次元特徴行列を構築する。

**アルゴリズム**:

**ビニング**:
$$n_{\text{bins}} = \max(1, \text{round}(\text{ppm\_range} / \text{BinWidth}))$$
- デフォルト BinWidth = 0.005 ppm。実際の幅 = ppm 範囲 / ビン数
- BinMethod: `'sum'` (デフォルト), `'mean'`, `'max'`

**PQN 正規化** (Dieterle et al., 2006):
1. 参照スペクトル: 全サンプルの列方向メディアン
2. 各サンプル $k$: 参照がその最大値の 5% を超えるビンで $q_{kj} = X_{kj} / \text{ref}_j$ を求め、有限正の商を使用
3. 正規化係数: $f_k = \text{median}(q_{k,:})$
4. $X_{\text{PQN}}(k,:) = X(k,:) / f_k$。単一サンプルまたは有効な商がない行は変更しない

**利点**: 希釈因子に対して頑健 (TSA より外れ値耐性が高い)

**代替正規化**: `'tsa'` (総面積), `'max'` (最大値), `'none'`

**参考文献**: Dieterle, F. et al. (2006). *Anal. Chem.* 78, 4281-4290.

**テスト検証 (TestBuildFeatureMatrix, TestRunPCA)**:
- ビン数テスト: (ppm_hi - ppm_lo) / BinWidth = 期待ビン数
- PQN テスト: 強度を変えた 2 試料の有意ビンにおける有限正の比の平均を、条件付きで 1 と比較 (AbsTol = 0.2)
- 排除領域テスト: ExcludeRegions 指定でカラム値が 0

### 5.3 runPCA

**目的**: NMR 特徴テーブルに主成分分析を適用する。

**アルゴリズム**:

**スケーリング**:
| オプション | 前処理 | 用途 |
|---|---|---|
| `'center'` (default) | $X_c = X - \bar{X}$ | 平均中心化のみ。大きなピーク支配的 |
| `'auto'` | $X_s = (X - \bar{X}) / \sigma$ | 単位分散スケーリング。全変数等重み |
| `'none'` | なし | 前処理済みデータ用 |

**分散説明率**:
$$\text{explained}_k = \frac{\lambda_k}{\sum \lambda} \times 100\%$$

- SVD ベース (数値安定性)。`'Algorithm', 'eig'` で共分散行列固有値分解も選択可

**テスト検証 (TestRunPCA)**:
- 合成データ: 2 グループ (N=8, nFeat=100) で PC1 による分離
- 説明率テスト: 合計 > 0、合計 ≤ 100 + $10^{-9}$
- 固有値順序テスト: 許容差内で非増加 (diff ≤ $10^{-10}$)
- グループ分離テスト: PC1 スコアの符号がグループ間で反転

### 5.4 runPLSDA

**目的**: PLS 判別分析 (NMR メタボロミクスの標準手法)。

**アルゴリズム**:

**ダミー変数展開**: ラベル → one-hot 行列 $Y$ ($N \times C$)

**PLS 回帰**: `plsregress(X_scaled, Y, nComp)`
$$X = T P^T + E, \quad Y = U Q^T + F$$

**VIP スコア** (Variable Importance in Projection):
$$\text{VIP}_j = \sqrt{p \cdot \frac{\sum_h \hat{w}_{jh}^2 S_h}{\sum_h S_h}}, \quad S_h=\sum_i YS_{ih}^2, \quad \hat{w}_{jh}=w_{jh}/\lVert W_{:h}\rVert_2$$
$YS$ は Y スコアで、$W$ の各列を正規化する。
$\text{VIP} > 1.0$: 判別寄与変数の経験的閾値 (Wold, 1993)

**交差検証** (層化 k-fold):
- 各 fold でクラス比率保持
- 混同行列: 真ラベル (行) × 予測 (列)
- Accuracy = $\text{tr}(\text{conf}) / N$

**参考文献**: Barker, M. & Rayens, W. (2003). *J. Chemometrics* 17, 166-173.

**テスト検証 (TestRunPLSDA)**:
- 合成データ: 2–3 クラス (N=8–9, nFeat=100)
- VIP テスト: すべて VIP ≥ 0。判別ビンの平均 VIP は背景ビンより大きい
- 説明率テスト: 各成分 > 0
- 交差検証テスト: 正解率は [0, 1] の範囲。よく分離したデータでは 0.75 以上

### 5.5 attachMl

**目的**: ML 解析結果を `nmrData.ml` に格納する。

**設計意図**: `toTable` / `buildFeatureMatrix` / `runPCA` / `runPLSDA` は純関数として設計。結果を `nmrData` に格納するのは明示的な `attachMl` 呼び出しのみ (副作用の分離)。対応フィールド (`label`, `features`, `pca_score`, `plsda_score`, `pred_class`) を上書きマージし、他の入力フィールドは無視する。`ml.timestamp` を常に更新。

**テスト検証 (TestAttachMl)**:
- フィールド設定テスト: `nmrData.ml` に指定フィールドが存在
- タイムスタンプテスト: 2 回呼び出しでタイムスタンプ更新
- マージテスト: 既存フィールドが保持されること

---

## 6. nmr.relax — 緩和解析

### 6.1 fitRelaxation

**目的**: T1/T2 緩和フィッティング (Curve Fitting Toolbox 使用)。

**モデル方程式**:

| 実験タイプ | モデル | パラメータ |
|---|---|---|
| T1\_IR (反転回復) | $M(\tau) = M_0 (1 - c \cdot e^{-\tau/T_1})$ | $M_0$, $T_1$, $c$ (理想: $c=2$) |
| T1\_SR (飽和回復) | $M(\tau) = M_0 (1 - e^{-\tau/T_1})$ | $M_0$, $T_1$ |
| T2\_CPMG | $M(t) = M_0 \cdot e^{-t/T_2}$ | $M_0$, $T_2$ |
| T2\_biexp (二指数) | $M(t) = A_1 e^{-t/T_{2a}} + A_2 e^{-t/T_{2b}}$ | $A_1$, $A_2$, $T_{2a}$, $T_{2b}$ |

**フィッティング実装**:
- `fittype` + `fit` (Curve Fitting Toolbox) による非線形最小二乗
- 開始点自動推定: 各モデルに適した $M_0$, $T$ 初期値
- 95% 信頼区間: `confint()` による
- ロバスト重み: LAR / Bisquare 選択可
- 多領域: $M \times N$ 行列 → 各行で独立フィット

**モデル選択 (AIC/BIC)**:
- $\text{AIC} = N \ln(\text{RSS}/N) + 2K$
- $\text{BIC} = N \ln(\text{RSS}/N) + K \ln(N)$
- $K$: 自由パラメータ数 (T1\_IR=3, T2\_CPMG=2, T2\_biexp=4)
- 全実験タイプでフィット成功かつ RSS > 0 の場合に AIC/BIC を計算し、それ以外は NaN。mono vs biexp の比較に使用
- パラメータあたりのペナルティは $N > e^2$ で BIC が大きく、$N = e^2$ で等しく、$N < e^2$ で BIC が小さい

**T2\_biexp 初期値推定戦略**:
1. 対数線形回帰で $T_{2,\text{mono}}$ を推定
2. $T_{2a} = T_{2,\text{mono}} / 3$, $T_{2b} = T_{2,\text{mono}} \times 3$
3. $A_1 = A_2 = M_0 / 2$ (等分割からスタート)
4. 出力時に $T_{2a} \leq T_{2b}$ を強制 (swap + 振幅入替)

**参考文献**: Levitt, M. H. (2008). *Spin Dynamics*, Ch. 11.

**テスト検証 (TestFitRelaxation)**:
- **合成データ生成**:
  - T1\_IR: $M_0=100$, $T_1=1.2$ s, $c=2$, delays = [0.01, 0.05, 0.1, 0.2, 0.5, 1, 2, 5] s
  - T1\_SR: $M_0=50$, $T_1=2.0$ s
  - T2\_CPMG: $M_0=200$, $T_2=0.3$ s
  - T2\_biexp: $A_1=60$, $A_2=40$, $T_{2a}=0.1$ s, $T_{2b}=1.5$ s, delays = 0.01〜10 s の 10 点
- **ノイズなし精度**: RelTol = 0.01 (1%), $R^2 > 0.999$ (mono), RelTol = 0.05 (5%) (biexp)
- **ノイズあり精度** (固定シード): RelTol = 0.05 (5%) (mono)、2% ノイズで RelTol = 0.15 (15%) (biexp)
- **信頼区間テスト**: CI が真値を含むこと
- **多領域テスト**: 2 領域独立フィット
- **入力エラーテスト**: サイズの不一致と未知の実験名
- **T2\_biexp 固有テスト**: $T_{2a} < T_{2b}$ 順序保証、fractions 合計=1、新フィールド存在
- **AIC/BIC テスト**: 全実験タイプで aic/bic/nParams フィールド存在、nParams 値検証、モデル選択正当性 (mono データ → mono BIC 小、biexp データ → biexp BIC 小)
- **後方互換性**: mono モデルで T2b/A2/fractions = NaN
- **閾値根拠**: 対数間隔 6-8 点の非線形フィットの典型的統計誤差。biexp は 4 パラメータのため 15% に緩和

### 6.2 attachRelax

**目的**: `fitRelaxation` 結果を `nmrData.relax` に格納する。

**設計意図**: `fitRelaxation` は純関数。結果の `nmrData` への格納は明示的な `attachRelax` のみ。異なる実験タイプ (T1\_IR + T2\_CPMG 等) を struct 配列として累積可能。

**テスト検証 (TestAttachRelax)**:
- 格納テスト: `nmrData.relax` フィールド存在
- 累積テスト: 2 つの結果を順次格納 → numel == 2

### 6.3 plotRelaxation

**目的**: 緩和フィッティング結果の描画。

**設計意図**: 測定データ (点) とフィッティング曲線 (線) を描画。単一成分のフィットが成功した場合、タイトルに $T$ 値と 95% CI を表示。T2\_biexp では成分分解 (component a: dashed green, component b: dashed orange, sum: solid red) を表示。タイトルに $T_{2a}$/$T_{2b}$ と各成分の割合 (%) を表示。

**テスト検証 (TestFitRelaxation)**:
- 出力型テスト: figure ハンドル
- 描画内容テスト: axes 内にデータポイント + 曲線
- T2\_biexp: 4 本以上の線 (observed + component a + component b + sum)

---

### 6.4 computeDosyB

**目的**: `nmrData` の DOSY パラメータから Stejskal-Tanner b-ファクターを計算する。

**アルゴリズム**:
$$b(k) = (\gamma \delta g_k)^2 \left(\Delta - \frac{\delta}{3}\right)$$

| 変数 | 取得元 | 単位 |
|---|---|---|
| $\gamma$ | `params.nucleus` → `nmr.util.nucleusTable.get()` の `gamma_rel × 2.6752218744e8` | rad/s/T |
| $\delta$ | `params.dosy_delta` | s |
| $\Delta$ | `params.dosy_Delta` | s |
| $g_k$ | `raw.grad(k)` | T/m |

核種が `nucleusTable` に未登録の場合は ¹H の $\gamma$ にフォールバックして警告を発する。

**数値的精度**: b の典型値は $10^8$〜$10^{11}$ s/m² 程度。`fitDOSY` 内部では $b_s = b \times 10^{-10}$ でスケーリングして数値安定性を確保する ($D_s = D \times 10^{10}$ で $D_s \approx O(1)$)。

**テスト検証 (TestComputeDosyB)**:
- 必須フィールド欠如 (raw.grad, dosy_delta, dosy_Delta) のエラー検出
- 出力形状: `[nGrad × 1]`、テストした正の昇順勾配では単調非減少
- 数値正確性: 既知パラメータ ($\gamma=2.6752e8$, $\delta=0.002$, $\Delta=0.1$, $g=[0.3]$) で理論値と一致
- $\delta$ スケーリング比: $\delta_2 = 2\delta$ のとき $b_2/b = 4(\Delta - 2\delta/3)/(\Delta - \delta/3)$ の正確性
- `inputParser` の `CaseSensitive = true` によって `dosy_delta` / `dosy_Delta` が別引数として扱われること

---

### 6.5 fitDOSY

**目的**: Stejskal-Tanner 単一指数モデルで ppm 点ごとに拡散係数 D を推定する。

**アルゴリズム**:
各 ppm 点 $i$ について:
$$I_i(b) = I_{0,i} \cdot e^{-b D_i}$$

をノンリニア最小二乗法 (Curve Fitting Toolbox `fit()`) でフィット。b スケーリング ($b_s = b \times 10^{-10}$) を適用して `fit()` 引数の数値範囲を $O(1)$ に正規化する。

**SNR フィルタリング**:
- `peakAmp = abs(specMatrix(i,1))` を計算
- `peakAmp == 0` → 無条件スキップ (signal absent)
- `noiseLevel > 0 && SNR < MinSNR` → スキップ (low SNR)  
- スキップ点は `D(i) = NaN`, `converged(i) = false`, `signalMask(i) = false`

**出力 (`result` struct)**:

| フィールド | 型 | 内容 |
|---|---|---|
| `.D` | `[nPts × 1]` double | 拡散係数 (m²/s); スキップ点は NaN |
| `.D_ci` | `[nPts × 2]` double | 95% 信頼区間; スキップ点は NaN |
| `.I0` | `[nPts × 1]` double | b=0 外挿強度 |
| `.r_squared` | `[nPts × 1]` double | 決定係数 R² |
| `.converged` | `[nPts × 1]` logical | `fit` と `confint` が例外なく完了 |
| `.signalMask` | `[nPts × 1]` logical | SNR ≥ MinSNR かつ signal ≠ 0 |
| `.method` | char | `'mono_exp'` |
| `.bValues` | `[nGrad × 1]` double | 入力 b-ファクター |

**Curve Fitting Toolbox 必須**: ライセンスなし時に `nmr:relax:fitDOSY:noToolbox` エラー。

**テスト検証 (TestFitDOSY)**:
- 入力検証 (b < 0、列数不一致、複素数 specMatrix)
- 出力フィールド構造テスト (全フィールド存在・サイズ・型・値格納)
- ノイズなし精度: 真の D が 5% 以内で回復 (SNR = ∞)
- ノイズあり精度: 1% ノイズで 10% 以内。別の 0.5% ノイズのテストで 95% CI に真値を含むことを確認
- SNR フィルタ: ゼロスペクトルで signalMask 全 false、MinSNR=0 で非ゼロ点フィット
- 複数ピーク: D=1e-9 と 5e-10 の分離 (generateSyntheticDosyData 使用)
- オプション: MinSNR/MaxIter を fitOptions に格納確認

---

### 6.6 attachDosy

**目的**: `fitDOSY` の結果を `nmrData.dosy` に格納する。

**設計意図**: `fitDOSY` 自体は純関数 (nmrData を変更しない)。`attachDosy` のみが nmrData への書き込みを担う。`proc.history` に operation/params/timestamp を追記する。

**テスト検証 (TestAttachDosy)**:
- 入力検証: nmrData 非 struct、result に `.D` フィールドなし、result 非 struct
- `nmrData.dosy` フィールド設定と値一致 (D, bValues, method)
- `proc.history` への追記 (operation = `'attachDosy'`)、timestamp・params.method 確認
- `proc.history.params.nFitted` が `sum(signalMask)` と一致
- `proc.history.params.nConverged` が `sum(converged)` と一致
- 既存 history への追記 (上書きでないこと)
- 元 nmrData (入力) の不変性 (関数はコピーを返す)

---

## 7. nmr.util — ユーティリティ

### 7.1 calcAxes

**目的**: params から ppm/Hz 軸を (再) 計算する。冪等。

**アルゴリズム**:
$$\text{hz} = \text{linspace}(\text{sw}/2, -\text{sw}/2, N)$$
$$\text{ppm} = \text{hz} / \text{bf} + \text{ref\_ppm}$$

`ref_ppm` 変更後の軸再計算、`setReference` から内部的に呼ばれる。冪等性保証 (何度呼んでも同じ結果)。

**テスト検証 (TestCalcAxes)**:
- 冪等テスト: 2 回呼び出しで結果同一
- ref_ppm 変更後テスト: 軸が正しくシフト

### 7.2 detectVendor

**目的**: ファイル/フォルダ構造からベンダーを自動判定する。

**判定ロジック**:
| 条件 | 判定 |
|---|---|
| フォルダに `procpar` と `fid` が存在（拡張子は任意） | Varian |
| フォルダに `acqus` が存在（Varian 判定の後） | Bruker |
| `.jdf` ファイル | JEOL |
| `.jdx` / `.dx` / `.jcamp` ファイル | JCAMP-DX |
| `.nmrML` 拡張子 | nmrML |
| 上記なし | `''` (不明) |

**テスト検証 (TestDetectVendor)**:
- 各ベンダーの判定テスト
- 拡張子テスト: `.jdx`, `.dx`, `.jcamp`, `.nmrML`
- 不明パステスト: 空文字返却

### 7.3 isVerified2D

**目的**: 2D 実験タイプを固定リストと照合する App GUI 用ユーティリティ。App Designer GUI の gray-out 制御に使用する。

**シグネチャ**: `tf = nmr.util.isVerified2D(nmrData)`

**判定ロジック**:

1. `nmrData.raw.dim ~= 2` → `false`（1D データは常に対象外）
2. `nmrData.info.experiment` フィールド未定義または空 → `false`（フェイルセーフ原則）
3. `info.experiment` を `lower()` + `strtrim()` で正規化し、以下の固定リストと照合

| パターン（正規化後） | 該当実験 | 判定 |
|---|---|---|
| `cosy`, `cosyqf`, `gcosy` | COSY ファミリー | `true` |
| `hsqc`, `hsqcetgp`, `ghsqc`, `dept-hsqc` | HSQC ファミリー | `true` |
| `hmbc`, `hmbcgplpndqf`, `ghmbc` | HMBC ファミリー | `true` |
| `noesy`, `noesyphsw`, `roesy`, `roesyphpr`, その他 | 未検証・不明 | `false` |

**解釈**: 固定リストへの一致は全ベンダーでの検証を意味しない。ベンダー別の状況は `compatibility_matrix.md` を参照する。

**設計意図**: 
- 単体テスト可能な独立関数として `src/+nmr/+util/` に配置し、アプリから呼び出す
- インライン条件式を関数に抽出することで App コールバックのロジックを薄く保つ
- フェイルセーフ原則（未知の場合は保守的に `false`）により、データ不備時に未検証機能が有効になるリスクを排除する

**テスト検証 (TestIsVerified2D)**:
- 1D データは常に `false`
- フィールド欠落時の `false` (dim 欠落 / info 欠落 / experiment 欠落 / 空文字)
- COSY ファミリー全パターン (`cosy`, `cosyqf`, `gcosy`) → `true`、`dqfcosy` → `false`
- HSQC ファミリー全パターン (`hsqc`, `hsqcetgp`, `ghsqc`, `dept-hsqc`) → `true`
- HMBC ファミリー全パターン (`hmbc`, `hmbcgplpndqf`, `ghmbc`) → `true`
- 大文字小文字の正規化 (`COSY` / `HSQCETGP` / `HMBC` → `true`)
- 前後空白の正規化 (`'  cosy  '` → `true`)
- 未検証タイプ (`noesy`, `noesyphsw`, `roesy`, `roesyphpr`, `tocsy`, `dosy`, `unknown_exp`) → `false`
- MATLAB `string` 型入力対応
- 非構造体入力（防御）→ `false`

### 7.4 log

**目的**: パイプライン全体の統一ログ出力 (静的クラス)。

**設計意図**: `fprintf` 直書き禁止の規約を実現。タイムスタンプ付きメッセージ。`sprintf` 書式対応。

| メソッド | 出力例 |
|---|---|
| `log.info(msg, ...)` | `[14:30:05][INFO] Processing completed` |
| `log.warn(msg, ...)` | `[14:30:05][WARN] Missing value` |
| `log.err(msg, ...)` | `[14:30:05][ERROR] API call failed` |
| `log.debug(msg, ...)` | `[14:30:05][DEBUG] acqus parsed` (`NMR_LOG_VERBOSE=1` 時のみ) |
| `log.print(msg, ...)` | タイムスタンプなし (テーブル/サマリー用) |
| `log.progress(i,n,label)` | `[####------] 36% ( 4/11) items` |

**テスト検証**: `TestPrintMeta` は `log.print` を使う `printMeta` の出力を検証する。

### 7.5 printMeta

**目的**: nmrData メタデータの一覧コンソール出力。

**設計意図**: `nmrglue.print_header()` 相当。loadXxx 直後にベンダー・核種・周波数・溶媒・点数・次元・処理状態を一望する用途。

**テスト検証 (TestPrintMeta)**:
- 出力テスト: 例外なしで実行完了
- 必須情報テスト: vendor, nucleus, bf が出力に含まれること

### 7.6 nucleusTable

**目的**: 核種定数テーブル (静的クラス)。

**提供情報 (IUPAC 2001)**:
- ¹H に対する相対磁気回転比 (bf 推定用)
- ppm 範囲 (サニティチェック用)

| メソッド | 用途 |
|---|---|
| `get(nuc)` | 核種情報 struct 取得 |
| `inferBf(nuc, bf1H)` | 1H 周波数から他核種 bf 推定 |
| `isKnown(nuc)` | テーブル登録確認 |

**テスト検証 (TestNucleusTable)**:
- 登録核種テスト: 1H, 13C, 19F, 31P 等が isKnown
- bf 推定テスト: `inferBf('13C', 600)` が 140〜160 MHz
- ppm 範囲テスト: ¹H の妥当な幅と過大な幅

---

## 8. nmr.pipeline — オーケストレーション

### 8.1 makeRunDir

**目的**: タイムスタンプ付き実行ディレクトリを作成する。

**アルゴリズム**:
```
runDir = result/runs/<YYYYMMDD_HHMMSS>[_<Prefix>]/
```

`'BaseDir'` オプションで `result/batch/` 等に変更可能。`mkdir` 直書き禁止の規約を実現。

**テスト検証 (TestMakeRunDir)**:
- ディレクトリ作成テスト: 返却パスが実在
- Prefix テスト: サフィックスが付加
- BaseDir テスト: 代替ベースディレクトリ

### 8.2 runReproduction

**目的**: 再現検証マトリクス (Bruker/Varian/JEOL × 1H/13C/2D) のフルパイプライン自動検証。

**アルゴリズム**:
1. 関数内で定義された 10 データセットを使用し、欠損または不適切なデータをスキップする。
2. 1D は load → 窓関数 → ゼロ埋め → FFT → 位相 → ベースライン → SNR → ピーク検出。2D は load → 窓関数 → 2D FFT。JEOL のキャリア相対データは校正する場合もある。
3. 1D は SNR 下限、ppm 範囲、ピーク数、条件付き Rutin アンカーを検証し、2D は信号、軸範囲、COSY 対角または HSQC 領域を検証する。

**テスト検証 (TestReproduction)**:
- レポート構造、状態、headless 出力を検証する。個別の実データテストは対象データが欠損または不適切な場合にスキップする。

---

## 9. 付録

### 9.1 許容差一覧

| ドメイン | 項目 | 許容差 | 根拠 |
|---|---|---|---|
| FFT | Peak center (ppm) | AbsTol 0.05 | テストでは約 5 FFT ビン |
| FFT | 往復 (FFT→iFFT) の実部 | AbsTol $10^{-9}$ | 浮動小数点丸め |
| Phase | 決定論的逆位相 | AbsTol $10^{-10}$ | 浮動小数点丸め |
| Phase | negative\_fraction | < 0.05 | 品質基準 |
| Baseline | ベースライン RMS 減少 | 補正前 > 補正後 | 定性的改善 |
| Peak fit | Center (ppm) | AbsTol 0.02 | FFT ビン制約 |
| Peak fit | FWHM | RelTol 10% | 離散化誤差 |
| Peak fit | T2* | RelTol 10% | FWHM 伝播 |
| Peak fit | R² | > 0.99 | クリーンデータ |
| Peak fit | 重なりピーク | RelTol 15–20% | ピーク結合の影響 |
| Integration | Simpson vs Trapz | < 1% 差 | 滑らかなピーク |
| Integration | 放物線の解析値 | Simpson 誤差 ≤ trapz 誤差 + $10^{-10}$ | 1/12 との比較 |
| SNR | 合成ピークの推定 | ±50% | ノイズの有限サンプル統計 |
| T2* (FID) | クリーン合成 | ±20% | 対数フィット系統誤差 |
| T2* (FID) | マルチピーク | 支配ピークの T2* の 0.5 倍より大きく 2 倍未満 | 支配ピーク近似 |
| Relaxation | T-value (ノイズなし) | RelTol 1% | 非線形フィット |
| Relaxation | T-value (1% ノイズ) | RelTol 5% | 統計誤差 |
| Relaxation | R² | > 0.999 | ノイズなし |
| PCA | 固有値順序 | diff ≤ $10^{-10}$ | 許容差付き降順 |
| PCA | 説明率合計 | ≤ 100 + $10^{-9}$ | 浮動小数点 |
| 2D FFT | ピーク位置 | 1.5 × bin\_size | ビン間散布 |
| qNMR | d1/T1 safe | ≥ 7 | 飽和 < 0.1% (Ernst) |
| qNMR | S/N safe | ≥ 200 | 本ツールの目安 |

### 9.2 合成データテンプレート

**1D 単一ピーク FID** (TestHelpers.makeSyntheticSpectrum):
```matlab
bf = 400;  sw = 4000;  N = 1024;
dt = 1 / sw;  t = (0:N-1)' * dt;
f0 = 200;  T2 = 0.1;  amp = 1.0;
fid = amp * exp(2i * pi * f0 * t) .* exp(-t / T2);
```

**1D マルチピーク FID** (TestFitPeaks):
```matlab
freqs = [100, 112];  T2s = [0.03, 0.03];  amps = [1.0, 0.8];
fid = zeros(size(t));
for k = 1:numel(freqs)
    fid = fid + amps(k) * exp(2i*pi*freqs(k)*t) .* exp(-t/T2s(k));
end
```

**2D States-encoded FID** (TestDoFFT2D):
```matlab
nF2 = 128;  nF1 = 32;  swF1 = 500;  swF2 = 1000;
% F2: exp(2πi·f2·tF2) · exp(-tF2·decay)
% F1: odd cols = cos(2π·f1·t1), even cols = sin(2π·f1·t1)
```

**緩和データ** (TestFitRelaxation):
```matlab
% T1_IR: M0*(1 - c*exp(-tau/T1)), c=2, delays=[0.01 0.05 0.1 0.2 0.5 1 2 5]s
% T2_CPMG: M0*exp(-t/T2), delays=[0.01..1]s
% ノイズ: sigma = 0.01*M0, rng(42) 固定シード
```

**ノイズモデル**:
```matlab
rng(42);  % 再現性のための固定シード
noise = sigma * (randn(N, 1) + 1i * randn(N, 1));
```

### 9.3 参考文献

| 略称 | 完全引用 |
|---|---|
| Chen 2002 | Chen, L. et al. *J. Magn. Reson.* **158**, 164-168 (2002). Entropy-based phase correction. |
| Eilers 2005 | Eilers, P. H. C. & Boelens, H. F. M. *Baseline Estimation by Asymmetric Least Squares Smoothing* (2005). |
| Ryan 1988 | Ryan, C. G. et al. *Nucl. Instr. Meth. B* **34**, 396-402 (1988). SNIP algorithm. |
| Dieterle 2006 | Dieterle, F. et al. *Anal. Chem.* **78**, 4281-4290 (2006). PQN normalization. |
| Barker 2003 | Barker, M. & Rayens, W. *J. Chemometrics* **17**, 166-173 (2003). PLS-DA classification. |
| Wold 1993 | Wold, S. *Chemometr. Intell. Lab. Syst.* **20**, 195-201 (1993). VIP scores. |
| Friebolin 2011 | Friebolin, H. *Basic One- and Two-Dimensional NMR Spectroscopy*, 5th ed. (2011). |
| Claridge 2016 | Claridge, T. D. W. *High-Resolution NMR Techniques in Organic Chemistry*, 3rd ed. (2016). |
| Ernst 1987 | Ernst, R. R. et al. *Principles of Nuclear Magnetic Resonance in One and Two Dimensions* (1987). |
| Levitt 2008 | Levitt, M. H. *Spin Dynamics*, 2nd ed. (2008). |
| Diehl 2007 | Diehl, B. W. K., Malz, F. & Holzgrabe, U. *Spectroscopy Europe* **19**(5) (2007). Quantitative NMR spectroscopy in the quality evaluation of active pharmaceutical ingredients and excipients. |
| GUM 2008 | JCGM 100:2008 *Evaluation of measurement data — Guide to the expression of uncertainty in measurement*. |
| Davies 1993 | Davies, A. N. & Lampen, P. *Appl. Spectrosc.* **47**, 1093-1099 (1993). JCAMP-DX NMR extension. |
| IUPAC 2001 | Harris, R. K. et al. *Pure Appl. Chem.* **73**, 1795-1818 (2001). NMR nomenclature. |
