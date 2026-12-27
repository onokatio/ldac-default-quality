#!/system/bin/sh
# LDAC Default Quality - 起動ごとに実行（late_start service）
# 保存されている既定値（初期値 0 = 990kbps）をメモリ上のプロパティに反映する。
# モジュールを外して再起動すれば、自動的にAndroid標準（ABR）に戻る。
MODDIR=${0%/*}
sh "$MODDIR/ldacq.sh" apply
