#!/system/bin/sh
# LDAC Default Quality - モジュール削除時に実行

PROP_LDAC=persist.bluetooth.a2dp_ldac.default_quality_mode
PROP_OFFLOAD_DISABLED=persist.bluetooth.a2dp_offload.disabled
BACKUP_DIR=/data/adb/ldac_990_default

rp() {
  if command -v resetprop >/dev/null 2>&1; then
    resetprop "$@"
  elif [ -x /data/adb/ksu/bin/resetprop ]; then
    /data/adb/ksu/bin/resetprop "$@"
  elif [ -x /data/adb/ap/bin/resetprop ]; then
    /data/adb/ap/bin/resetprop "$@"
  elif command -v magisk >/dev/null 2>&1; then
    magisk resetprop "$@"
  else
    return 127
  fi
}

# v1.0 がインストール時に変更したオフロード設定を元に戻す（v1.1以降は変更しない）
if [ -f "$BACKUP_DIR/offload_disabled.orig" ]; then
  orig="$(cat "$BACKUP_DIR/offload_disabled.orig")"
  if [ "$orig" = "__unset__" ] || [ -z "$orig" ]; then
    rp -p -d "$PROP_OFFLOAD_DISABLED"
  else
    rp -p "$PROP_OFFLOAD_DISABLED" "$orig"
  fi
fi

# 手動で永続化された既定品質プロパティがあれば消す
rp -p -d "$PROP_LDAC"

rm -rf "$BACKUP_DIR"
