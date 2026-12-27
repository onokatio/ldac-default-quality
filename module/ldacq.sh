#!/system/bin/sh
# LDAC Default Quality - 共通処理（service.sh / action.sh / WebUI から呼ばれる）
#
#   sh ldacq.sh get          保存されている既定値 (0-3) を表示
#   sh ldacq.sh set <0-3>    既定値を保存し、プロパティに反映する
#   sh ldacq.sh apply        保存されている既定値をプロパティに反映する（起動時）
#   sh ldacq.sh name <0-3>   値の表示名
#   sh ldacq.sh status       状態を key=value で表示（WebUI 用）
#   sh ldacq.sh codec        接続中のLDACエンコーダの状態（dumpsys）
#
# 値: 0 = 990kbps (HQ)  1 = 660kbps (SQ)  2 = 330kbps (MQ)  3 = ABR
#
# どのコマンドも接続中のBluetooth機器のコーデック設定には触れない。
# プロパティはLDACエンコーダが次に初期化されたとき（通常は次の接続時）に読まれる。

PROP_LDAC=persist.bluetooth.a2dp_ldac.default_quality_mode
CONF_DIR=/data/adb/ldac_990_default
CONF="$CONF_DIR/quality"
DEFAULT_Q=0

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

valid() {
  case "$1" in
    0|1|2|3) return 0 ;;
  esac
  return 1
}

get_q() {
  _q=""
  [ -f "$CONF" ] && _q="$(tr -d '[:space:]' < "$CONF")"
  valid "$_q" || _q=$DEFAULT_Q
  echo "$_q"
}

name_q() {
  case "$1" in
    0) echo "990kbps (HQ)" ;;
    1) echo "660kbps (SQ)" ;;
    2) echo "330kbps (MQ)" ;;
    3) echo "ABR（ベストエフォート）" ;;
    *) echo "不明" ;;
  esac
}

# -n: メモリ上だけに設定（永続ストレージには書かない）。
# resetprop がない場合のみ setprop（こちらは永続化される。削除時に uninstall.sh が消す）
apply_q() {
  rp -n "$PROP_LDAC" "$1" 2>/dev/null || setprop "$PROP_LDAC" "$1"
}

case "$1" in
  get)
    get_q
    ;;
  set)
    if ! valid "$2"; then
      echo "error: 0-3 を指定してください (0=990 1=660 2=330 3=ABR)" >&2
      exit 2
    fi
    if ! { mkdir -p "$CONF_DIR" && echo "$2" > "$CONF"; }; then
      echo "error: 設定を保存できませんでした" >&2
      exit 1
    fi
    apply_q "$2" || { echo "error: プロパティを設定できませんでした" >&2; exit 1; }
    echo "ok $2"
    ;;
  apply)
    apply_q "$(get_q)"
    ;;
  name)
    name_q "$2"
    ;;
  status)
    echo "config=$(get_q)"
    echo "prop=$(getprop "$PROP_LDAC")"
    echo "offload_supported=$(getprop ro.bluetooth.a2dp_offload.supported)"
    echo "offload_disabled=$(getprop persist.bluetooth.a2dp_offload.disabled)"
    echo "stack_support=$(cat "$CONF_DIR/stack_support" 2>/dev/null)"
    echo "sdk=$(getprop ro.build.version.sdk)"
    ;;
  codec)
    dumpsys bluetooth_manager 2>/dev/null \
      | grep -E 'Current Codec|LDAC quality mode|LDAC transmission bitrate|LDAC adaptive bit rate' \
      | sed 's/^[[:space:]]*//' | head -n 8
    ;;
  *)
    echo "usage: sh ldacq.sh {get|set <0-3>|apply|name <0-3>|status|codec}" >&2
    exit 2
    ;;
esac
