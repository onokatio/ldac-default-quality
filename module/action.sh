#!/system/bin/sh
# LDAC Default Quality - アクションボタン（Magisk / KernelSU / APatch）
# 音量キーで既定値を選ぶ。接続中の機器の設定には触れない。

MODDIR=${0%/*}
ldacq() { sh "$MODDIR/ldacq.sh" "$@"; }

# 戻り値 0=音量+, 1=音量-, 2=タイムアウト
vol_key() {
  _end=$(( $(date +%s) + $1 ))
  while [ "$(date +%s)" -lt "$_end" ]; do
    # { } 2>/dev/null で、タイムアウト時に busybox が出す "Terminated" も捨てる
    _ev=$({ timeout 1 getevent -lqc 1; } 2>/dev/null)
    case "$_ev" in
      *KEY_VOLUMEUP*DOWN*) return 0 ;;
      *KEY_VOLUMEDOWN*DOWN*) return 1 ;;
    esac
  done
  return 2
}

cur="$(ldacq get)"
echo "=== LDAC Default Quality ==="
echo ""
echo "現在の既定値: $(ldacq name "$cur")"
echo ""

if command -v getevent >/dev/null 2>&1 && command -v timeout >/dev/null 2>&1; then
  echo "既定値を選んでください"
  echo "  音量＋ : 次の候補"
  echo "  音量－ : 決定"
  echo "  20秒操作がなければ、変更せずに終了します"
  echo ""
  sel="$cur"
  echo "  ▶ $(ldacq name "$sel")"
  while :; do
    vol_key 20
    k=$?
    if [ "$k" -eq 0 ]; then
      sel=$(( (sel + 1) % 4 ))
      echo "  ▶ $(ldacq name "$sel")"
    elif [ "$k" -eq 1 ]; then
      echo ""
      if [ "$sel" = "$cur" ]; then
        echo "変更はありません。"
      elif ldacq set "$sel" >/dev/null; then
        echo "既定値を $(ldacq name "$sel") にしました。"
      else
        echo "! 変更に失敗しました。"
      fi
      break
    else
      echo ""
      echo "操作がなかったため、変更していません。"
      break
    fi
  done
else
  echo "音量キーを読めない環境です。次のコマンドでも変更できます:"
  echo "  su -c sh $MODDIR/ldacq.sh set <0-3>"
  echo "  （0=990 1=660 2=330 3=ABR）"
fi

echo ""
echo "接続中の機器には何もしません。"
echo "新しい既定値は、次にLDACで接続したときから使われます。"

# --- 注意事項 ---
st="$(ldacq status)"
sup="$(echo "$st" | sed -n 's/^offload_supported=//p')"
dis="$(echo "$st" | sed -n 's/^offload_disabled=//p')"
stack="$(echo "$st" | sed -n 's/^stack_support=//p')"

if [ "$stack" = "0" ]; then
  echo ""
  echo "! このROMのBluetoothスタックは既定値プロパティを読まないため、効果がありません。"
fi
if [ "$sup" = "true" ] && [ "$dis" != "true" ]; then
  echo ""
  echo "! A2DPハードウェアオフロードが有効なため、既定値は使われません。"
  echo "! 開発者オプションの「Bluetooth A2DP ハードウェア オフロードを無効にする」"
  echo "! をオンにして再起動すると有効になります（このモジュールは変更しません）。"
fi

echo ""
echo "--- 接続中のLDACエンコーダ（参考） ---"
out="$(ldacq codec)"
if [ -n "$out" ]; then
  echo "$out"
else
  echo "取得できませんでした（LDACで再生中に確認できます）。"
fi
echo "※ 開発者オプションで品質を選んだ接続では、そちらが優先されます。"
