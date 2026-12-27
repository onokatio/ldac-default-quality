# shellcheck shell=sh
# LDAC Default Quality - installer
# Magisk / KernelSU / APatch のインストーラから source される。
# 利用可能: $MODPATH $API ui_print abort set_perm

PROP_LDAC=persist.bluetooth.a2dp_ldac.default_quality_mode
PROP_OFFLOAD_SUPPORTED=ro.bluetooth.a2dp_offload.supported
PROP_OFFLOAD_DISABLED=persist.bluetooth.a2dp_offload.disabled
CONF_DIR=/data/adb/ldac_990_default

ldacq() { sh "$MODPATH/ldacq.sh" "$@"; }

ui_print "- Android SDK: ${API:-?}"
if [ "${API:-0}" -lt 36 ]; then
  ui_print "! Android 16 (SDK 36) 未満です。"
  ui_print "! 標準のスタックはこのプロパティを読まない可能性が高いです。"
fi

# --- 1. Bluetoothスタックがプロパティを読むか確認 ---
found=""
for f in /apex/com.android.btservices/lib64/*.so \
         /apex/com.android.btservices/lib/*.so \
         /system/lib64/libbluetooth*.so \
         /system/lib/libbluetooth*.so; do
  [ -f "$f" ] || continue
  # busybox grep は NUL で行を打ち切るため、NUL を改行に変換してから探す
  if tr '\000' '\n' < "$f" 2>/dev/null | grep -qF "$PROP_LDAC"; then
    found="$f"
    break
  fi
done

mkdir -p "$CONF_DIR"
if [ -n "$found" ]; then
  echo 1 > "$CONF_DIR/stack_support"
  ui_print "- 対応を確認: $found"
else
  echo 0 > "$CONF_DIR/stack_support"
  ui_print "!"
  ui_print "! このROMのBluetoothスタックに"
  ui_print "!   $PROP_LDAC"
  ui_print "! を読む処理が見つかりませんでした。"
  ui_print "! (Android 15以前 / Samsung等の独自スタック)"
  ui_print "! インストールは続けますが、効果はない可能性が高いです。"
  ui_print "!"
fi

# --- 2. 既定値（初回のみ 0 = 990kbps。更新時は今の設定を引き継ぐ）---
if [ ! -f "$CONF_DIR/quality" ]; then
  echo 0 > "$CONF_DIR/quality"
fi
q="$(ldacq get)"
if ldacq apply; then
  ui_print "- 既定値: $(ldacq name "$q")"
else
  ui_print "- 既定値: $(ldacq name "$q")（再起動後に反映）"
fi

# --- 3. A2DP ハードウェアオフロード（警告のみ。変更しない）---
if [ "$(getprop "$PROP_OFFLOAD_SUPPORTED")" = "true" ]; then
  if [ "$(getprop "$PROP_OFFLOAD_DISABLED")" = "true" ]; then
    ui_print "- A2DPオフロードは既に無効です（ソフトウェアエンコード）"
  else
    ui_print ""
    ui_print "!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!"
    ui_print "! 警告: この端末はA2DPハードウェアオフロードが有効です。"
    ui_print "! オフロード中はこのプロパティが使われないため、"
    ui_print "! このままでは既定値が反映されません（ABRのまま）。"
    ui_print "!"
    ui_print "! 効かせるには、開発者オプションの"
    ui_print "! 「Bluetooth A2DP ハードウェア オフロードを無効にする」"
    ui_print "! を自分でオンにして再起動してください。"
    ui_print "! （電池消費は少し増えます。このモジュールは変更しません）"
    ui_print "!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!"
  fi
else
  ui_print "- A2DPオフロード非対応の端末です（ソフトウェアエンコード）"
fi

# v1.0 はオフロード設定を変更することがあった。その記録が残っていれば知らせる
# （記録は削除時に uninstall.sh が元に戻すために使う。ここでは何も変更しない）
if [ -f "$CONF_DIR/offload_disabled.orig" ]; then
  ui_print ""
  ui_print "- 注意: 旧バージョン(v1.0)がオフロード設定を変更した記録があります。"
  ui_print "  このモジュールを削除すると、その設定は元の値に戻ります。"
fi

ui_print ""
ui_print "- 完了。再起動してください。"
ui_print "- 既定値はモジュール一覧の「アクション」ボタン"
ui_print "  （KernelSU / APatch ではWebUIも可）で変更できます。"

set_perm "$MODPATH/ldacq.sh" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/action.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
