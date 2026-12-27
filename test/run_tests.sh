#!/bin/bash
# Mock-test harness for LDAC Default Quality. Runs each script under busybox ash
# with fake getprop/setprop/resetprop/getevent/dumpsys, on a copy of the module
# whose /apex and /data/adb paths are rewritten into a temp dir.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d)
MOD=$T/mod
cp -r "$ROOT/module" "$MOD"
sed -i -e "s#/apex/#$T/apex/#g" -e "s#/data/adb/#$T/data/adb/#g" "$MOD"/*.sh
export DA=$T/data/adb
CONF=$DA/ldac_990_default
FAKEBIN=$T/bin
mkdir -p "$FAKEBIN" "$DA"
export MEM=$T/mem.props PERSIST=$T/persist.props LOG=$T/calls.log KEYQ=$T/keys

# --- fakes -------------------------------------------------------------
cat > "$FAKEBIN/getprop" <<'EOF'
#!/bin/sh
grep -m1 "^$1=" "$MEM" 2>/dev/null | cut -d= -f2-
EOF
cat > "$FAKEBIN/setprop" <<'EOF'
#!/bin/sh
echo "setprop $*" >> "$LOG"
sed -i "/^$1=/d" "$MEM"; echo "$1=$2" >> "$MEM"
case "$1" in persist.*) sed -i "/^$1=/d" "$PERSIST"; echo "$1=$2" >> "$PERSIST";; esac
EOF
cat > "$FAKEBIN/resetprop" <<'EOF'
#!/bin/sh
echo "resetprop $*" >> "$LOG"
n=0; p=0; d=0
while [ $# -gt 0 ]; do case "$1" in -n) n=1;; -p) p=1;; -d) d=1;; *) break;; esac; shift; done
name=$1; val=${2-}
sed -i "/^$name=/d" "$MEM"
if [ $d = 1 ]; then
  [ $p = 1 ] && sed -i "/^$name=/d" "$PERSIST"
  exit 0
fi
echo "$name=$val" >> "$MEM"
case "$name" in persist.*)
  if [ $p = 1 ] || [ $n = 0 ]; then sed -i "/^$name=/d" "$PERSIST"; echo "$name=$val" >> "$PERSIST"; fi;;
esac
EOF
# getevent: pops one key from $KEYQ per call; when the queue is empty it blocks (-> timeout)
cat > "$FAKEBIN/getevent" <<'EOF'
#!/bin/sh
if [ -s "$KEYQ" ]; then
  k=$(head -n1 "$KEYQ"); sed -i 1d "$KEYQ"
  case "$k" in
    up)   echo "/dev/input/event0: EV_KEY       KEY_VOLUMEUP         DOWN";;
    down) echo "/dev/input/event0: EV_KEY       KEY_VOLUMEDOWN       DOWN";;
    upr)  echo "/dev/input/event0: EV_KEY       KEY_VOLUMEUP         UP";;
  esac
  exit 0
fi
exec sleep 30
EOF
cat > "$FAKEBIN/dumpsys" <<'EOF'
#!/bin/sh
cat <<'X'
A2DP Codecs State:
  Current Codec: LDAC
    LDAC quality mode : HIGH
    LDAC transmission bitrate (Kbps) : 909
X
EOF
chmod +x "$FAKEBIN"/*

BUSYBOX=$(command -v busybox); BB=$T/bb; mkdir -p "$BB"
for a in sh grep sed cut tr date timeout mkdir rm cat head echo sleep tee mv printf; do ln -sf "$BUSYBOX" "$BB/$a"; done
NODE_PATH_SAVED=$(command -v node)
export PATH=$FAKEBIN:$BB

APEXLIB=$T/apex/com.android.btservices/lib64
mkdir -p "$APEXLIB"
FAKESO=$APEXLIB/libbluetooth_jni.so
make_supported_so() { { head -c 4000000 /dev/zero; printf 'xx\0persist.bluetooth.a2dp_ldac.default_quality_mode\0yy'; head -c 2000000 /dev/urandom | tr -d '\n'; } > "$FAKESO"; }

pass=0; fail=0
check() { if eval "$2"; then echo "  PASS: $1"; pass=$((pass+1)); else echo "  FAIL: $1"; fail=$((fail+1)); fi; }
reset_state() { : > "$MEM"; : > "$PERSIST"; : > "$LOG"; : > "$KEYQ"; rm -rf "$CONF"; }
memv() { grep -m1 "^persist.bluetooth.a2dp_ldac.default_quality_mode=" "$MEM" | cut -d= -f2; }
confv() { cat "$CONF/quality" 2>/dev/null; }
run_install() {
  "$BUSYBOX" sh -c '
    ui_print() { echo "$1"; }
    abort() { echo "ABORT: $1"; exit 1; }
    set_perm() { :; }
    MODPATH='"$MOD"'
    API='"$1"'
    . "$MODPATH/customize.sh"
  '
}
action() { "$BUSYBOX" sh "$MOD/action.sh"; }
cli() { "$BUSYBOX" sh "$MOD/ldacq.sh" "$@"; }
no_offload_touch='! grep -q a2dp_offload "$LOG"'

echo "== T1: fresh install, Android16, offload enabled -> default 990, warn only =="
reset_state; make_supported_so
echo "ro.bluetooth.a2dp_offload.supported=true" >> "$MEM"
out=$(run_install 36)
echo "$out" | sed 's/^/    | /'
check "found lib" 'echo "$out" | grep -q "対応を確認"'
check "stack_support=1 cached" '[ "$(cat $CONF/stack_support)" = 1 ]'
check "config created = 0" '[ "$(confv)" = 0 ]'
check "prop mem = 0, not persisted" '[ "$(memv)" = 0 ] && ! grep -q a2dp_ldac "$PERSIST"'
check "shows default name" 'echo "$out" | grep -q "既定値: 990kbps (HQ)"'
check "offload warning" 'echo "$out" | grep -q "警告: この端末はA2DPハードウェアオフロードが有効です"'
check "offload untouched" "$no_offload_touch"

echo "== T2: update install keeps the user's choice =="
reset_state; mkdir -p "$CONF"; echo 2 > "$CONF/quality"
out=$(run_install 36)
check "config still 2" '[ "$(confv)" = 2 ]'
check "prop mem = 2" '[ "$(memv)" = 2 ]'
check "shows 330" 'echo "$out" | grep -q "既定値: 330kbps (MQ)"'

echo "== T3: unsupported stack / Android 15 / no offload =="
reset_state; printf 'nothing here' > "$FAKESO"
out=$(run_install 35)
check "sdk warning" 'echo "$out" | grep -q "Android 16 (SDK 36) 未満"'
check "not found warning" 'echo "$out" | grep -q "見つかりませんでした"'
check "stack_support=0 cached" '[ "$(cat $CONF/stack_support)" = 0 ]'
check "non-offload msg" 'echo "$out" | grep -q "オフロード非対応"'
make_supported_so

echo "== T4: v1.0 backup present -> note, install does not touch offload; uninstall restores =="
reset_state
echo "ro.bluetooth.a2dp_offload.supported=true" >> "$MEM"
echo "persist.bluetooth.a2dp_offload.disabled=true" | tee -a "$MEM" >> "$PERSIST"
mkdir -p "$CONF"; echo false > "$CONF/offload_disabled.orig"
out=$(run_install 36)
check "v1.0 note" 'echo "$out" | grep -q "旧バージョン(v1.0)"'
check "offload untouched" "$no_offload_touch"
echo "persist.bluetooth.a2dp_ldac.default_quality_mode=0" >> "$PERSIST"
"$BUSYBOX" sh "$MOD/uninstall.sh"
check "restored false" 'grep -qx "persist.bluetooth.a2dp_offload.disabled=false" "$PERSIST"'
check "persisted ldac removed" '! grep -q a2dp_ldac "$PERSIST"'
check "conf dir removed" '[ ! -d "$CONF" ]'

echo "== T5: uninstall without v1.0 backup leaves offload alone =="
reset_state
echo "persist.bluetooth.a2dp_offload.disabled=true" | tee -a "$MEM" >> "$PERSIST"
mkdir -p "$CONF"; echo 1 > "$CONF/quality"
"$BUSYBOX" sh "$MOD/uninstall.sh"
check "user offload setting kept" 'grep -qx "persist.bluetooth.a2dp_offload.disabled=true" "$PERSIST"'
check "conf dir removed" '[ ! -d "$CONF" ]'

echo "== T6: service.sh applies saved value (mem only) =="
reset_state
"$BUSYBOX" sh "$MOD/service.sh"
check "no config -> 0" '[ "$(memv)" = 0 ]'
mkdir -p "$CONF"; printf ' 3\n' > "$CONF/quality"; "$BUSYBOX" sh "$MOD/service.sh"
check "config 3 -> 3" '[ "$(memv)" = 3 ]'
echo 9 > "$CONF/quality"; "$BUSYBOX" sh "$MOD/service.sh"
check "invalid -> 0" '[ "$(memv)" = 0 ]'
check "never persisted" '! grep -q a2dp_ldac "$PERSIST"'
check "used -n only" '! grep -v "resetprop -n persist.bluetooth.a2dp_ldac.default_quality_mode" "$LOG" | grep -q .'

echo "== T7: ldacq CLI =="
reset_state
o=$(cli set 1); check "set 1 ok" '[ "$o" = "ok 1" ] && [ "$(confv)" = 1 ] && [ "$(memv)" = 1 ]'
cli set 7 2>/dev/null; rc=$?
check "set 7 rejected (rc=$rc), config unchanged" '[ $rc -eq 2 ] && [ "$(confv)" = 1 ] && [ "$(memv)" = 1 ]'
cli set "1; touch $T/pwned" 2>/dev/null
check "injection rejected" '[ ! -e $T/pwned ] && [ "$(confv)" = 1 ]'
check "get" '[ "$(cli get)" = 1 ]'
check "name 3" '[ "$(cli name 3)" = "ABR（ベストエフォート）" ]'
echo "ro.bluetooth.a2dp_offload.supported=true" >> "$MEM"; echo 1 > "$CONF/stack_support"
st=$(cli status)
check "status fields" 'echo "$st" | grep -qx "config=1" && echo "$st" | grep -qx "prop=1" && echo "$st" | grep -qx "offload_supported=true" && echo "$st" | grep -qx "stack_support=1"'
check "only LDAC prop ever written" '! grep -v "default_quality_mode" "$LOG" | grep -q .'

echo "== T8: action menu: from 990, up up -> 330, down = confirm =="
reset_state; mkdir -p "$CONF"; echo 0 > "$CONF/quality"
printf 'up\nupr\nup\nupr\ndown\n' > "$KEYQ"
out=$(action)
echo "$out" | sed 's/^/    | /'
check "config 2" '[ "$(confv)" = 2 ] && [ "$(memv)" = 2 ]'
check "confirm msg" 'echo "$out" | grep -q "既定値を 330kbps (MQ) にしました"'
check "no-connection note" 'echo "$out" | grep -q "接続中の機器には何もしません"'
check "offload untouched" "$no_offload_touch"

echo "== T9: action menu wraps ABR -> 990 =="
reset_state; mkdir -p "$CONF"; echo 3 > "$CONF/quality"
printf 'up\ndown\n' > "$KEYQ"
out=$(action)
check "config 0" '[ "$(confv)" = 0 ]'

echo "== T10: action menu: immediate down -> no change =="
reset_state; mkdir -p "$CONF"; echo 1 > "$CONF/quality"
printf 'down\n' > "$KEYQ"
out=$(action)
check "no change msg" 'echo "$out" | grep -q "変更はありません"'
check "no set call" '! grep -q resetprop "$LOG" && [ "$(confv)" = 1 ]'

echo "== T11: action menu: timeout -> no change; warnings shown =="
reset_state; mkdir -p "$CONF"; echo 1 > "$CONF/quality"; echo 0 > "$CONF/stack_support"
echo "ro.bluetooth.a2dp_offload.supported=true" >> "$MEM"
printf 'up\n' > "$KEYQ"
start=$(date +%s); out=$(action); dur=$(( $(date +%s) - start ))
check "timeout msg (${dur}s)" 'echo "$out" | grep -q "操作がなかったため" && [ $dur -ge 19 ] && [ $dur -le 24 ]'
check "config unchanged" '[ "$(confv)" = 1 ] && ! grep -q resetprop "$LOG"'
check "stack warning" 'echo "$out" | grep -q "効果がありません"'
check "offload warning" 'echo "$out" | grep -q "オフロードが有効なため"'
check "codec lines" 'echo "$out" | grep -q "LDAC transmission bitrate (Kbps) : 909"'

echo "== T12: resetprop missing -> setprop fallback =="
reset_state
mv "$FAKEBIN/resetprop" "$FAKEBIN/resetprop.off"
o=$(cli set 2)
check "set via setprop" '[ "$o" = "ok 2" ] && [ "$(memv)" = 2 ] && grep -q "setprop persist.bluetooth.a2dp_ldac.default_quality_mode 2" "$LOG"'
mv "$FAKEBIN/resetprop.off" "$FAKEBIN/resetprop"

echo "== T13: WebUI in jsdom, ksu.exec wired to the real ldacq.sh =="
reset_state; mkdir -p "$CONF"; echo 0 > "$CONF/quality"; echo 1 > "$CONF/stack_support"
echo "ro.bluetooth.a2dp_offload.supported=true" >> "$MEM"
"$BUSYBOX" sh "$MOD/service.sh"; : > "$LOG"
web=$(MODREAL=/data/adb/modules/ldac_990_default MODTEST="$MOD" BUSYBOX="$BUSYBOX" BBSH="$BB/sh" \
      NODE_PATH=$ROOT/test/node_modules "$NODE_PATH_SAVED" $ROOT/test/webui_test.js "$MOD/webroot/index.html" 2>&1)
echo "$web" | sed 's/^/    | /'
check "webui: initial render" 'echo "$web" | grep -qx "initial checked=0 offloadWarn=shown stack=対応 prop=0（990kbps）"'
check "webui: select 660 saved" 'echo "$web" | grep -q "^after-set snack=既定値を 660kbps にしました（次の接続から）" && [ "$(confv)" = 1 ] && [ "$(memv)" = 1 ]'
check "webui: invalid exec failure reverts" 'echo "$web" | grep -qx "after-fail checked=1"'
check "webui: codec button" 'echo "$web" | grep -q "^codec=Current Codec: LDAC"'
check "webui: no-ksu message" 'echo "$web" | grep -qx "noksu shown=true"'
check "webui: only LDAC prop written" '! grep -v "default_quality_mode" "$LOG" | grep -q .'

rm -rf "$T"
echo ""
echo "RESULT: $pass passed, $fail failed"
[ $fail -eq 0 ]
