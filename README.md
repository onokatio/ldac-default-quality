# LDAC Default Quality

Android の LDAC 接続で、開発者オプションで再生品質を選んでいないときに使われる**既定のビットレート**を、990 / 660 / 330 kbps / ABR から選べるようにする Magisk / KernelSU / APatch モジュールです。初期値は 990kbps です。

<img src="docs/webui.png" width="360" alt="KernelSU WebUI の画面">

## 仕組み

LDAC の品質は `BluetoothCodecConfig` の `codecSpecific1` で決まります。開発者オプションで選ぶと 1000〜1003 が入り、Bluetooth スタックは 10 で割った余りを品質インデックス（0=990, 1=660, 2=330, 3=ABR）として使います。何も選んでいないときの値は 0 で、この場合は既定値が使われます。

Android 16 以降の AOSP Bluetooth スタックは、この既定値をシステムプロパティ `persist.bluetooth.a2dp_ldac.default_quality_mode` から読みます（未設定なら ABR）。Android 15 までは ABR がコードに直接書かれていました。

- [`a2dp_vendor_ldac_encoder.cc`（android-16.0.0_r1）](https://android.googlesource.com/platform/packages/modules/Bluetooth/+/refs/tags/android-16.0.0_r1/system/stack/a2dp/a2dp_vendor_ldac_encoder.cc)
- [`a2dp_vendor_ldac_constants.h`](https://android.googlesource.com/platform/packages/modules/Bluetooth/+/refs/heads/main/system/stack/include/a2dp_vendor_ldac_constants.h)

このモジュールは、選んだ値を `/data/adb/ldac_990_default/quality` に保存し、起動のたびにこのプロパティへ反映します。プロパティは `resetprop -n` でメモリ上だけに置き、ストレージには保存しません。接続中の機器のコーデック設定には何もしません。

## 動作条件

- Android 16 以降で、AOSP 系の Bluetooth スタックを使っていること
- Samsung など独自スタックの機種や、Android 15 以前では効きません。インストール時に Bluetooth ライブラリを調べて判定し、警告を出します。
- **A2DP ハードウェアオフロード中はこのプロパティが読まれません。** Pixel などオフロードが有効な端末では警告を出すだけで、設定は変更しません。効かせたい場合は、開発者オプションの「Bluetooth A2DP ハードウェア オフロードを無効にする」を自分でオンにして再起動してください（電池消費は少し増えます）。

## インストール

[Releases](https://github.com/onokatio/ldac-default-quality/releases) から zip をダウンロードし、Magisk / KernelSU / APatch のモジュール画面からインストールして再起動します。以降の更新はマネージャーの更新チェックで通知されます。

## 既定値の変え方

| 方法 | 対応 | 操作 |
|---|---|---|
| アクションボタン | Magisk / KernelSU / APatch | 音量＋で候補を切り替え、音量－で決定。20 秒操作がなければ変更なし |
| WebUI | KernelSU / APatch | 一覧から選ぶとすぐ保存 |
| コマンド | すべて | `su -c sh /data/adb/modules/ldac_990_default/ldacq.sh set <0-3>` |

新しい既定値は、LDAC エンコーダが次に初期化されたとき（通常は次に LDAC で接続したとき）から使われます。開発者オプションで品質を手動で選んだ接続では、そちらが優先されます。

## 確認方法

LDAC で再生中に、アクションボタンの末尾か WebUI の「接続中のLDACエンコーダを確認」を見ます。`dumpsys bluetooth_manager` の `LDAC quality mode` と `LDAC transmission bitrate (Kbps)` が表示されます。開発者オプションの表示は「ベストエフォート」のまま変わりません。

## アンインストール

モジュールを削除して再起動すると、既定値は ABR に戻り、保存していた設定も消えます。v1.0 でオフロードを無効にしていた場合に限り、削除時に元の値へ書き戻します。

## 開発

```sh
./build.sh                 # dist/LDAC-Default-Quality-<version>.zip を作成
cd test && npm ci && npm test
```

テストは偽の `getprop` / `resetprop` / `getevent` / `dumpsys` を使い、各スクリプトを busybox ash で動かします（`/apex` と `/data/adb` は一時ディレクトリに置き換え）。WebUI は jsdom 上で、実際の `ldacq.sh` を呼んで確認します。`busybox`、`node`、`shellcheck` が必要です。実機でのテストはしていません。
