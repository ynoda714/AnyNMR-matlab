# パーサーバグ調査記録

M4.5 再現検証で発見された 2-SKIP (ML100_001, J005) の根本原因調査結果。  
Python スクリプト (`tools/_check_varian_dtype.py`, `tools/_check_j005.py`, `tools/_check_j005_dtype.py`, `tools/_list_jeol_params.py`) で実施。

**対応状況**: BUG-01 / BUG-02 / CAL-01 は `PLAN.md` M4.6 で修正予定。

---

## BUG-01: Varian `readFidBinary` — ステータスビット割り当て誤り (ML100_001 NaN の真因)

### 現象
- ML100_001 (MTBLS100, Varian Inova 500 MHz, 1H presat) を読み込むと `raw.fid` に NaN 17763 個が発生し `validateNmrData` で例外。
- 同じ Varian パーサーで MTBLS387 (V005/V006, `shControl_01.fid`) は正常に float32 として動作する。

### 根本原因: `loadVarian.m` `readFidBinary` 内のビット割り当て誤り

Varian FID ファイルヘッダーの `status` フィールドのビット仕様 (Varian FID Format 公式仕様):

| ビット | マスク | 名称 | 意味 |
|--------|--------|------|------|
| 2 | `0x04` | `S_32`   | **32-bit データ** (0 = 16-bit, 1 = 32-bit) |
| 3 | `0x08` | `S_FLOAT` | **浮動小数点** (0 = 整数, 1 = float) |
| 4 | `0x10` | `S_COMPLEX` | 複素数 FID |

現行コード (`loadVarian.m` `readFidBinary`):

```matlab
if bitand(status, 4)           % bit 2: floating point  ← ❌ 誤り: bit2 は S_32 (32-bit)
    dtype = 'float32' / 'float64';
else
    if bitand(status, 8)       % bit 3: 32-bit          ← ❌ 誤り: bit3 は S_FLOAT
        dtype = 'int32';
```

**ビット 2 と 3 の意味が入れ替わっている。**

### 各データセットの `status` 値と影響

| データセット | status | bit2(S_32) | bit3(S_FLOAT) | 正解 dtype | 旧コード dtype | 結果 |
|---|---|---|---|---|---|---|
| MTBLS387 (V005) | `0x1FDC` | 1 (32-bit) | 1 (float) | float32 | float32 | ✅ 偶然一致 |
| MTBLS100 (ML100) | `0xEE24` | 1 (32-bit) | 0 (integer) | **int32** | **float32** | ❌ NaN 発生 |

MTBLS387 は bit2 = bit3 = 1 のため新旧どちらでも float32 になり見かけ上動作していた。  
MTBLS100 は `S_32=1, S_FLOAT=0` → **int32** が正解だが旧コードは float32 で読む → IEEE754 の 4 バイトを float として解釈 → NaN/denormalized 数が多発。

### 確認データ (Python で raw bytes 解析)

```
MTBLS100 S-10.fid — as int32  first 5: [-13495, -24597, 24131, -27872, 25422]
                    as float32 first 5: ['nan', 'nan', '3.38e-41', 'nan', ...]  ← NaN 多発
```

int32 値は NMR FID として妥当な範囲 (±32000 ADC counts 程度)。float32 で読んだ場合 NaN/denorm が頻出。

### 修正方針 → M4.6 BUG-01

`src/+nmr/+io/loadVarian.m` の `readFidBinary` 内ビット判定を以下に修正:

```matlab
% 修正後 (正しいビット割り当て)
if bitand(status, 8)           % bit 3 (0x08): S_FLOAT — 浮動小数点
    if header.ebytes == 8
        dtype = 'float64';
    else
        dtype = 'float32';
    end
else                            % 整数型
    if bitand(status, 4)       % bit 2 (0x04): S_32 — 32-bit 整数
        dtype = 'int32';
    else
        dtype = 'int16';
    end
end
```

**注意**: MTBLS387 等の既存 PASS データは bit2=bit3=1 のため影響なし (float32 のまま)。

### 影響範囲
- `loadVarian.m` の `readFidBinary` ローカル関数のみ
- Unit test: `TestLoadVarian.m` に int32 FID の smoke テスト追加が必要

---

## BUG-02: JEOL `readJdfFid2D` — 2D FID のデータ型を float32 固定で誤判定 (J005 NaN の真因)

### 現象
- J005 (Rutin HSQC, JEOL ECZ400S) を読み込むと `raw.fid` に NaN 1994 個が発生。
- J003 (Rutin COSY, 同装置) は正常に読み込める。

### 根本原因: `loadJeol.m` `readJdfFid2D` が float32 を固定仮定

現行コード:
```matlab
rawData = fread(fh, nTotal, 'float32');  % JEOL Delta 2D uses float32
```
コメントに「JEOL Delta 2D uses float32」とあるが、**HSQC (J005) は float64 で格納されている**。

### データ型の実測比較 (Python で raw bytes 解析)

| ファイル | 実験 | float32 offset | float32 NaN (row0) | float32 max | float64 offset | float64 NaN (row0) | float64 max |
|---|---|---|---|---|---|---|---|
| J003_COSY (20 MB) | nF2=2048, nF1=512 | 12,610,240 | **0** | 0.982 | 4,221,632 | 0 | 1.06e-10 (≈ゼロ) |
| J005_HSQC (32 MB) | nF2=2048, nF1=256 | 29,400,320 | **4 (+ 全行で 1994)** | 3.37e+38 | 25,206,016 | **0** | 0.0876 |

- J003: float32 → NaN=0、振幅正常 ✅ / float64 → 値ほぼゼロ ❌ → **float32 が正解**
- J005: float32 → NaN 多発、最大値 3e+38 ❌ / float64 → NaN=0、振幅正常 ✅ → **float64 が正解**

### ヘッダーバイトによる判別

ファイルオフセット 11 の `DataType` バイトは **J003=2, J005=2** で同値。  
このバイトだけでは float32/float64 を区別できない。

### 判別アルゴリズム (実装すべきロジック)

`readJdfFid2D` 内で以下の順序で判定:

1. float32 オフセット = `filesize - nF1 * nF2 * 2 * 4` を計算
2. 先頭行 (nF2 × 2 個の float32) を読み、NaN 数と最大絶対値を確認
3. **NaN > 0 または max > 1e20** → float32 不正 → float64 で再試行
4. float64 オフセット = `filesize - nF1 * nF2 * 2 * 8` が正 (> 0) であること確認
5. float64 で先頭行読み直し → NaN=0 かつ max が妥当 → float64 確定

### 修正方針 → M4.6 BUG-02

`src/+nmr/+io/loadJeol.m` の `readJdfFid2D` で:
- `fread(..., 'float32')` の後に品質チェックを追加
- NaN 検出時に float64 でリトライ
- `params.dtype_2d` フィールドに確定したデータ型を記録 (デバッグ用)

### 影響範囲
- `loadJeol.m` の `readJdfFid2D` ローカル関数のみ
- J003 は変更後も float32 で読まれるため既存動作に変更なし

---

## CAL-01: JEOL ppm 軸キャリブレーション — 構造的制限の詳細確認

> 旧 INFO-01 を M4.6 タスク (CAL-01) に格上げ。

### JDF パラメータブロック全件スキャン結果

`tools/_list_jeol_params.py` による全パラメータ一覧:

| パラメータ | 値 (J001 Rutin 1H) | 意味 |
|---|---|---|
| `X_OFFSET` | 399,782,198 Hz (= 399.782198 MHz) | キャリア周波数 = `params.bf` として使用中 |
| `X_SWEEP` | 8012.8 Hz | スペクトル幅 |
| `X_FREQ` | 10016 Hz | アナログフィルタ幅 (≈ 1.25 × X_SWEEP) |
| `IRR_OFFSET` | 100,525,303 Hz | 13C デカップラー周波数 |
| `IRR_FREQ` | 3.2716 Hz | デカップラーオフセット (ppm 系?) |

### SOLVENT パラメータの信頼性問題

`scanParamBlocks` (loadJeol.m L345–440) の SOLVENT ブロック読み取りで、64-byte アラインメント問題が発生:
- **パーサー出力**: `"SPIN OFF"` (スピンロック OFF の制御フラグ)
- **raw binary offset 6448**: `"DMSO-D6"` (実際の溶媒名)
- ブロック境界の読み位置がずれており、隣接パラメータの値を返している

→ **溶媒自動検出には SOLVENT パラメータを使えない。FFT 後のスペクトルピーク位置から推定する必要がある。**

### キャリア周波数と TMS 基準の関係

JDF には TMS 参照周波数を直接示すパラメータが存在しない。  
`X_OFFSET` = キャリア周波数 (Hz) が BF として使われるため:
- ppm 軸の 0 ppm 点 = キャリア周波数
- TMS の絶対 ppm は外部参照 (溶媒ピーク) で決定する必要がある

### 実測 ppm オフセット量

| データ | 核種 | キャリア周波数 | 実効 ppm オフセット | 備考 |
|---|---|---|---|---|
| J001 Rutin 1H (DMSO-d6) | 1H | 399.782198 MHz | **−3.92 ppm** | DMSO 残留溶媒ピーク (2.50) 付近がキャリア |
| J002 Rutin 13C (DMSO-d6) | 13C | 100.525303 MHz | **~−100 ppm** | 13C は ppm = [−SW/2, +SW/2] ≈ [−125, +125] |
| J005 Rutin HSQC | 1H/13C | X: 399.782 MHz, Y: 100.525 MHz | 同上 | 2D の F1/F2 両方にオフセットあり |

### 修正方針 → M4.6 CAL-01

`setReference` 呼び出し時、または `loadJeol.m` 出力後に:
1. 溶媒ピーク自動検出: DMSO-d6 (2.50 ppm) / CDCl3 (7.26 ppm) / D2O (4.79 ppm) 等
2. `nmrData.params.ref_ppm = (found_hz - expected_hz) / bf` で軸補正
3. 既存の `nmr.processing.setReference` で `ref_ppm` を設定

M4.5 の PASS 判定には影響なし (相対チェックに変更済み)。

---

## INFO-02: JEOL 2D JDF 地雷原リスト

M4.6 以降の実装で踏む可能性のある既知の問題。

| ID | 地雷名 | 現象・影響 | 優先度 | 対策方針 |
|---|---|---|---|---|
| J-01 | Digital Filter Group Delay | 1 次位相ひずみ・ベースラインうねり | 🔴 高 | `DECIMATION_REG` → 先頭カット |
| J-02 | Data Type Mismatch | `fread` で数値化け | 🔴 高 | BUG-02 で対処 |
| J-03 | Arrayed Data (Multi-FID) | T1/T2 測定で 1 本目しか読めない | 🟡 中 | `header.total_blocks` による 3D 行列化 |
| J-04 | 2D Axis Swap | F1/F2 格納順逆転 | 🟡 中 | `data_partition` フラグ解析 + `transpose()` |
| J-05 | Reference Shift (キャリア vs TMS) | ppm 軸に ~数 ppm オフセット | 🟡 中 | CAL-01 の溶媒ピーク自動検出で対処 |
| J-06 | ASCII Metadata Tail | FID 末尾に異常振幅 (10^290) | ✅ 解決済 | garbage detection + truncation 実装済 |

---

## INFO-03: 今後発生しうるリスク一覧 (2026-03-26 記録)

現時点で対処済みではないが、新データ追加時に踏む可能性のある既知のリスク。

| ID | 対象 | リスク名 | 症状 | 優先度 | 対策方針 |
|---|---|---|---|---|---|
| R-01 | Bruker 1D | 溶媒ピーク検出失敗による ref_ppm=0 残留 | 無溶媒ピーク・重水の D2O ピーク変位・SDS 等ブロードなサンプルで ppm 軸が絶対基準になれず数 ppm ズレる | 🟡 中 | `calibrateReference` に失敗した場合、O1 (1D acqus にも存在) を fallback として使う。1D の acqus パースでも `O1` 格納に対応検討 |
| R-02 | Bruker 2D | O1/O2 が 0.0 のデータ | 一部の古い機種や試験的 acqus ではキャリアをゼロに設定したまま取得する場合がある。`ref_ppm=0` になり CAL-02 の恩恵なし | 🟢 低 | `calibrateReference` の溶媒補正で通常は吸収される。0.0 時に WARN ログを出す改善で気付きやすくなる |
| R-03 | Bruker 2D | F1 溶媒ピーク検出失敗 | HSQC F1 (13C) の `calibrateReference` が異種核 (SW が広い・溶媒シグナルなし) で誤検出。F1 ppm 軸が数 ppm ズレる | 🟡 中 | O2 由来の ref_ppm_f1 が既に CAL-02 で設定済みなので 2 段目補正の誤りが目立ちにくいが、`calibrateReference` の核種チェックを将来的に強化する |
| R-04 | Varian | reffrq キャリアオフセットのみでゼロ点が合わない実験 | 一部の Varian 系列 (DEPT/HMBC) で reffrq と実スペクトル基準がズレる場合がある | 🟢 低 | 現在は `calibrateReference` の溶媒補正で吸収。大幅ズレ時は WARN が出るため検出可能 |
| R-05 | JEOL | 2D SW が狭いデータでの `i_checkHsqcRegions` 偽陰性 | 今回の J005 と同様、測定 SW が対象領域をカバーしない場合。現行コードはスキップ (PASS) するため未検出シグナルが報告されない | 🟢 低 | スキップ時に INFO ログ「F1/F2 軸がチェック領域外のため検証省略」を出す改善が有効 |
| R-06 | 全ベンダー | t1-noise ridge による `i_checkHsqcRegions` 誤 FAIL | 今回の XU2D_004 と同様。溶媒抑制不完全で水ピーク ridge が極端に大きい場合、CH 信号が 0.1% 閾値以下になる可能性 | 🟢 低 | 閾値を `0.001 * maxVal` に引き下げ済み (CAL-02 修正の一環)。さらに悪化する場合は絶対閾値 (`1e-3 * median`) との `min()` 取りで対応 |
| R-07 | Bruker 2D | `acqu2s` に BF2 ではなく BF1 を使うケース | 一部 HMQC/HSQC で F1 周波数が `acqu2s::BF1` でなく `acqus::BF2` 欄に書かれる装置設定がある | 🟢 低 | 現行 `loadBruker.m` は `acqu2s::BF1` 優先。BF2 フォールバックのパース追加で対応可能 |

---

## 調査履歴

| 日付 | 内容 |
|---|---|
| 2026-03-24 | 初回調査: BUG-01, BUG-02, INFO-01(→CAL-01), INFO-02 を文書化 |
| 2026-03-25 | 深掘り調査: SOLVENT パラメータ信頼性、ppm オフセット実測値、M4.6 タスク化 |
| 2026-03-26 | Bruker 2D O1/O2 未反映 (CAL-02) 修正。INFO-03 (将来リスク一覧) 追記 |
